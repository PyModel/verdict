import CryptoKit
import Darwin
import Foundation
import VerdictDomain

public struct BatchFiles: Sendable {
    private struct Header: Codable, Equatable {
        let version: Int
        let inputHash: String
        let questionsHash: String
        let rows: Int
        let model: String
        let alias: String
        let runtimeHash: String
    }

    public struct PreviousRun: Sendable {
        public let model: String
        public let predictions: [BatchPrediction?]
        fileprivate let prefix: Data?
    }

    public let dataset: BatchDataset
    private let questions: [DecisionQuestion]
    private let header: Header
    private static let maxOutput = 64 * 1_024 * 1_024
    private static let maxRecord = 64 * 1_024

    public init(input: URL, questions: [DecisionQuestion], config: ServerConfig) throws {
        guard !questions.isEmpty else { throw BatchError("Complete at least one question.") }
        self.questions = questions
        let bytes = try Self.read(input, limit: BatchDataset.maxBytes)
        let dataset = try BatchDataset(data: bytes, fileExtension: input.pathExtension)
        self.dataset = dataset
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let schema = questions.map { [$0.key, $0.title] + $0.options.flatMap { [$0.key, $0.title] } }
        var fingerprint = try encoder.encode(schema)
        fingerprint += try encoder.encode(DecisionRequest(state: [:], questions: questions))
        let file = URL(fileURLWithPath: config.modelPath).resolvingSymlinksInPath()
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        guard let size = attributes[.size] as? NSNumber, let date = attributes[.modificationDate] as? Date,
              let device = attributes[.systemNumber] as? NSNumber, let inode = attributes[.systemFileNumber] as? NSNumber else {
            throw BatchError("Could not identify the model file.")
        }
        let identity = [
            file.path, size.stringValue, String(date.timeIntervalSince1970), device.stringValue, inode.stringValue,
            config.modelAlias, config.kvCacheType.rawValue, String(config.parallelSlots),
            String(config.contextSize), String(config.batchSize),
        ]
        let model = [config.modelAlias, config.modelVariant].compactMap { $0 }.joined(separator: " · ")
        header = Header(version: 1, inputHash: Self.digest(bytes), questionsHash: Self.digest(fingerprint),
                        rows: dataset.rows.count, model: model, alias: config.modelAlias, runtimeHash: Self.digest(try encoder.encode(identity)))
    }

    public func previous(_ url: URL, resuming: Bool) throws -> PreviousRun {
        let bytes = try Self.read(url, limit: Self.maxOutput)
        guard let end = bytes.lastIndex(of: 10), let first = bytes.firstIndex(of: 10), first <= Self.maxRecord,
              let other = try? JSONDecoder().decode(Header.self, from: bytes.prefix(first)),
              other.version == header.version, other.rows == header.rows,
              other.inputHash == header.inputHash, other.questionsHash == header.questionsHash else {
            throw BatchError("Select results from the same input file and questions.")
        }
        if resuming && other != header {
            throw BatchError("To resume, use the original model file and runtime settings.")
        }
        let prefix = bytes.prefix(through: end)
        var predictions: [BatchPrediction?] = []
        var start = first + 1
        while start <= end {
            try Task.checkCancellation()
            guard let next = prefix[start...].firstIndex(of: 10), next - start <= Self.maxRecord,
                  predictions.count < header.rows,
                  let record = try JSONSerialization.jsonObject(with: prefix[start..<next]) as? [String: Any],
                  record["row"] as? Int == predictions.count + 1 else {
                throw BatchError("The previous results have an invalid or missing record.")
            }
            if let result = record["result"] as? [String: Any], record["error"] == nil {
                let response = try DecisionResponse.validated(JSONSerialization.data(withJSONObject: result),
                                                              for: questions, requestTime: .zero)
                guard response.model == other.alias else { throw BatchError("The previous run mixes models.") }
                guard let first = response.answers.first else { throw BatchError("Expected an answer.") }
                predictions.append(try BatchPrediction(first))
            } else if record["error"] is String, record["result"] == nil {
                predictions.append(nil)
            } else {
                throw BatchError("Each result needs an answer or an error.")
            }
            start = next + 1
        }
        if !resuming && (predictions.count != header.rows || prefix.count != bytes.count) {
            throw BatchError("Choose a completed batch for comparison.")
        }
        return PreviousRun(model: other.model, predictions: predictions, prefix: resuming ? prefix : nil)
    }

    public func createOutput(at url: URL, resuming previous: PreviousRun?) throws -> FileHandle {
        var prefix = try JSONEncoder().encode(header)
        prefix.append(10)
        if let previous {
            guard let saved = previous.prefix,
                  let line = saved.firstIndex(of: 10),
                  try JSONDecoder().decode(Header.self, from: saved.prefix(line)) == header else {
                throw BatchError("Choose matching results to resume.")
            }
            prefix = saved
        }
        guard url.isFileURL else { throw BatchError("Choose a local file for results.") }
        let descriptor = open(url.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard descriptor != -1 else {
            if errno == EEXIST { throw BatchError("Choose a new filename to keep the existing file.") }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        do {
            try handle.write(contentsOf: prefix)
            try handle.synchronize()
            return handle
        } catch {
            try? handle.close()
            throw error
        }
    }

    public static func append(row: Int, result: Result<DecisionResponse, BatchError>, to output: FileHandle) throws {
        var record: [String: Any] = ["row": row]
        switch result {
        case .success(let response):
            record["result"] = try savedResult(response)
        case .failure(let error):
            record["error"] = error.localizedDescription
        }
        var bytes = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
        if bytes.count > maxRecord {
            throw BatchError("The result exceeds 64 KB. Use shorter answer labels.")
        }
        bytes.append(10)
        guard try output.offset() + UInt64(bytes.count) <= UInt64(maxOutput) else {
            throw BatchError("The results exceed 64 MB. Split the input into smaller files.")
        }
        try output.write(contentsOf: bytes)
        try output.synchronize()
    }

    private static func savedResult(_ response: DecisionResponse) throws -> [String: Any] {
        guard let model = response.model else { throw BatchError("Missing model name.") }
        var answers: [String: [String: Any]] = [:]
        for answer in response.answers {
            var payload: [String: Any] = ["type": answer.question.kind.rawValue]
            switch answer.outcome {
            case .noul(let probability, _):
                payload["noul"] = probability
            case .choice(let selected, _, _):
                payload["choice"] = selected.key
            case .score(let value, _):
                payload["score"] = value
            }
            if answer.question.kind != .noul {
                var probabilities: [String: Double] = [:]
                for row in answer.rows { probabilities[row.key] = row.probability }
                payload["probabilities"] = probabilities
            }
            answers[answer.question.key] = payload
        }
        var result: [String: Any] = ["model": model, "answers": answers]
        if let tokens = response.inputTokens { result["usage"] = ["input_tokens": tokens] }
        return result
    }

    private static func read(_ url: URL, limit: Int) throws -> Data {
        guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw BatchError("Choose a regular file.")
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var bytes = Data()
        while let chunk = try handle.read(upToCount: 65_536), !chunk.isEmpty {
            try Task.checkCancellation()
            guard chunk.count <= limit - bytes.count else {
                throw BatchError("Choose a file up to \(limit / 1_048_576) MB.")
            }
            bytes.append(chunk)
        }
        return bytes
    }

    private static func digest(_ data: Data) -> String {
        Data(SHA256.hash(data: data)).base64EncodedString()
    }
}
