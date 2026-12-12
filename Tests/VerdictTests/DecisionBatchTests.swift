import AppKit
import SwiftUI
import VerdictApplication
import Testing
import VerdictDomain
import VerdictInfrastructure
@testable import Verdict

struct DecisionBatchInputTests {
    @Test func quotedCSVAndUTF8JSONL() throws {
        let csv = "\u{feff}label,text\r\ntrue,\"Charged \"\"twice\"\",\r\ntoday\"\r\nwrong-width\r\n,テスト"
        let rows = try BatchDataset(data: Data(csv.utf8), fileExtension: "CSV").rows
        #expect(rows.count == 3)
        #expect(rows[0]?.label == "true")
        #expect(rows[0]?.text == "Charged \"twice\",\r\ntoday")
        #expect(rows[1] == nil)
        #expect(rows[2]?.text == "テスト")
        let lines = """
        {"text":"first","label":"yes"}
        {}
        bad json
        {"text":"last"}
        """
        let records = try BatchDataset(data: Data(lines.utf8), fileExtension: "jsonl").rows
        #expect(records.count == 4)
        #expect(records[0]?.label == "yes")
        #expect(records[1] == nil)
        #expect(records[2] == nil)
        #expect(records[3]?.text == "last")
        let typed = "{\"text\":\"ok\",\"label\":false}\r\n\r\n{\"text\":\"ok\",\"label\":2}"
        let labels = try BatchDataset(data: Data(typed.utf8), fileExtension: "jsonl").rows
        #expect(labels.map { $0?.label } == ["false", "2"])
    }

    @Test func boundsAndMalformedHeaders() throws {
        for csv in ["", "text\n", "name\nhi", "text,text\nx,y", "text\n\"oops", "text\na\"b", "text\n\"foo\"c"] {
            #expect(throws: BatchError.self) { try BatchDataset(data: Data(csv.utf8), fileExtension: "csv") }
        }
        let rows = String(repeating: "{}\n", count: 10_001)
        #expect(throws: BatchError.self) { try BatchDataset(data: Data(rows.utf8), fileExtension: "jsonl") }
        #expect(throws: BatchError.self) {
            try BatchDataset(data: Data(repeating: 0, count: BatchDataset.maxBytes + 1), fileExtension: "csv")
        }
        #expect(throws: BatchError.self) { try BatchDataset(data: Data([0xff]), fileExtension: "jsonl") }
    }

    @Test func calibrationAndLabelMatching() throws {
        let question = DecisionQuestion.relation
        let prediction = try BatchPrediction(.init(question: question,
            outcome: .choice(selected: question.options[2], probability: 0.8, distribution: [])))
        var summary = BatchSummary()
        for label in ["Supports", "contradicts", "new", ""] {
            summary.record(prediction: prediction, reference: nil, label: label, question: question)
        }
        #expect(summary.unknownLabels == 1)
        #expect(summary.evaluation.labeled == 2)
        #expect(summary.evaluation.accuracy == 0.5)
        let error = try #require(summary.evaluation.calibrationError)
        #expect(abs(error - 0.3) < 1e-9)
        let score = DecisionQuestion(key: "q", kind: .score, title: "How?", instructions: "How?", options: [])
        let high = try BatchPrediction(.init(question: score, outcome: .score(value: 0.7, distribution: [
            .init(key: "0", title: "Low", probability: 0.3), .init(key: "1", title: "High", probability: 0.7),
        ])))
        #expect(high.label == "1")
        #expect(high.confidence == 0.7)
    }
}

@MainActor
struct DecisionBatchRunTests {
    private actor Gateway: DecisionsGateway {
        let model: String
        let scores: [String: Double]
        var requests: [DecisionRequest] = []

        init(model: String = "A", scores: [String: Double] = [:]) {
            self.model = model
            self.scores = scores
        }

        func send(_ request: DecisionRequest) async throws -> DecisionResponse {
            requests.append(request)
            guard case .text(let text) = request.state["content"] else { throw DecisionsError.invalidResponse("Missing text") }
            if text == "long" { throw DecisionsError.inputTooLong(tokens: 120, limit: 64) }
            if text == "outage" { throw DecisionsError.timedOut }
            let score = scores[text] ?? 0.9
            let json = """
            {"model":"\(model)","answers":{"defect":{"type":"noul","noul":\(score)}}}
            """
            return try DecisionResponse.validated(Data(json.utf8), for: request.questions, requestTime: .zero)
        }
    }

    private final class Fixture {
        let root: URL
        let input: URL
        let questions = [DecisionQuestion(key: "defect", kind: .noul, title: "Defect?", instructions: "Defect?", options: [])]
        var config: ServerConfig

        init(_ csv: String) throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            input = root.appendingPathComponent("cases.csv")
            let model = root.appendingPathComponent("A.gguf")
            config = ServerConfig(modelPath: model.path, mmprojPath: nil, modelAlias: "A")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            try Data(csv.utf8).write(to: input)
            try Data().write(to: model)
        }

        func run(_ gateway: Gateway, resume: URL? = nil, baseline: URL? = nil) -> DecisionBatchRun {
            DecisionBatchRun(input: input, output: root.appendingPathComponent(UUID().uuidString + ".jsonl"),
                             resume: resume, baseline: baseline, config: config, gateway: gateway, questions: questions)
        }

        func files() throws -> BatchFiles {
            try BatchFiles(input: input, questions: questions, config: config)
        }

        deinit { try? FileManager.default.removeItem(at: root) }
    }

    @Test func perRecordFailuresAndPairedComparison() async throws {
        let fixture = try Fixture("text,label\nfirst,true\nsecond,false\nlong,true\nmalformed\n,")
        let original = Gateway()
        let baseline = fixture.run(original)
        try await baseline.run(isCurrent: { true }) { _ in }
        let sent = await original.requests
        #expect(sent.count == 3)
        #expect(sent.first?.state == ["content": .text("first")])
        fixture.config.modelAlias = "B"
        let candidate = Gateway(model: "B", scores: ["first": 0.1, "second": 0.1])
        let comparison = fixture.run(candidate, baseline: baseline.output)
        var result: DecisionBatchRun.Progress?
        try await comparison.run(isCurrent: { true }) { result = $0 }
        let summary = try #require(result?.summary)
        #expect(result?.baselineModel == "A")
        #expect(summary.completed == 5)
        #expect(summary.failed == 3)
        #expect(summary.compared == 2)
        #expect(summary.changed == 2)
        #expect(summary.improvements == 1)
        #expect(summary.regressionRows == [1])
        #expect(summary.paired.accuracy == 0.5)
        let output = try String(contentsOf: comparison.output, encoding: .utf8)
        let permissions = try FileManager.default.attributesOfItem(atPath: comparison.output.path)[.posixPermissions]
        #expect(permissions as? Int == 0o600)
        #expect(output.contains("120 tokens"))
        #expect(!output.contains("first"))
        #expect(output.split(separator: "\n").count == 6)
        #expect(throws: BatchError.self) { try fixture.files().previous(baseline.output, resuming: true) }
    }

    @Test func pauseRecoverTornRecordAndResume() async throws {
        let fixture = try Fixture("text,label\nfirst,true\nsecond,false")
        let original = fixture.run(Gateway())
        let task = Task {
            try await original.run(isCurrent: { true }) { progress in
                if progress.summary.completed == 1 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        var bytes = try Data(contentsOf: original.output)
        bytes.append(Data("{\"row\":".utf8))
        try bytes.write(to: original.output)
        #expect(throws: BatchError.self) { try fixture.files().previous(original.output, resuming: false) }
        let gateway = Gateway()
        let resumed = fixture.run(gateway, resume: original.output)
        var accuracy: Double?
        try await resumed.run(isCurrent: { true }) { accuracy = $0.summary.evaluation.accuracy }
        #expect(accuracy == 0.5)
        let sent = await gateway.requests
        #expect(sent.count == 1)
        #expect(sent.first?.state["content"] == .text("second"))
        #expect(try Data(contentsOf: original.output) == bytes)
        let files = try fixture.files()
        #expect(try files.previous(resumed.output, resuming: false).predictions.count == 2)
        #expect(throws: (any Error).self) { try files.createOutput(at: fixture.input, resuming: nil) }
        fixture.config.batchSize += 1
        #expect(throws: BatchError.self) { try fixture.files().previous(original.output, resuming: true) }
        fixture.config.batchSize -= 1
        try Data("text\nother\nchanged".utf8).write(to: fixture.input)
        #expect(throws: BatchError.self) { try fixture.files().previous(original.output, resuming: true) }
    }

    @Test func multipleAnswersSurviveReplayWithoutUnknownFields() throws {
        let fixture = try Fixture("text\nhello")
        let level = DecisionQuestion(key: "level", kind: .score, title: "Level", instructions: "Level", options: [
            .init(key: "0", title: "Low", criterion: "Low"), .init(key: "1", title: "High", criterion: "High"),
        ])
        let questions: [DecisionQuestion] = [.relation, level]
        let json = """
        {"model":"A","answers":{
            "relation":{"type":"choice","choice":"supports","probabilities":{"supports":0.8,"says_nothing":0.1,"contradicts":0.1}},
            "level":{"type":"score","score":0.9,"probabilities":{"0":0.1,"1":0.9}}
        },"usage":{"input_tokens":40},"unrecognized":"private-data"}
        """
        let files = try BatchFiles(input: fixture.input, questions: questions, config: fixture.config)
        let output = fixture.root.appendingPathComponent("output.jsonl")
        let handle = try files.createOutput(at: output, resuming: nil)
        let response = try DecisionResponse.validated(Data(json.utf8), for: questions, requestTime: .zero)
        try BatchFiles.append(row: 1, result: .success(response), to: handle)
        try handle.close()
        let saved = try String(contentsOf: output, encoding: .utf8)
        #expect(!saved.contains("private-data"))
        #expect(saved.contains("input_tokens"))
        #expect(try files.previous(output, resuming: true).predictions[0]?.label == "supports")
        let reordered = try BatchFiles(input: fixture.input, questions: questions.reversed(), config: fixture.config)
        #expect(throws: BatchError.self) { try reordered.previous(output, resuming: true) }
    }

    @Test func sheetFitsCompactWindows() throws {
        let fixture = try Fixture("text\nhello")
        let folder = fixture.root
        let supervisor = ServerSupervisor(
            configStore: FileServerConfigStore(fileURL: folder.appending(path: "config.json"), defaultConfig: fixture.config),
            secretStore: FileNetworkSecretStore(apiKeyURL: folder.appending(path: "api-key"), passwordURL: folder.appending(path: "password")),
            runtime: LlamaServerRuntime(executableURL: nil, pidFileURL: folder.appending(path: "server.pid"), logURL: folder.appending(path: "server.log")),
            modelStorage: FileModelStorage(root: folder, verificationDirectory: folder.appending(path: "verified")),
            system: MacSystemInfo()
        )
        let sheet = DecisionBatchSheet(supervisor: supervisor, gateway: Gateway(), questions: fixture.questions)
        let host = NSHostingView(rootView: sheet)
        #expect(host.fittingSize.width <= 600)
        #expect(host.fittingSize.height <= 560)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        if let folder = ProcessInfo.processInfo.environment["VERDICT_RENDER_DIR"] {
            let image = try #require(bitmap.representation(using: .png, properties: [:]))
            try image.write(to: URL(filePath: folder).appending(path: "decision-batch.png"))
        }
    }

    @Test func serviceAndModelChangesStopBeforeSavingRow() async throws {
        let fixture = try Fixture("text\nfirst\noutage\nlast")
        let outage = fixture.run(Gateway())
        await #expect(throws: DecisionsError.timedOut) { try await outage.run(isCurrent: { true }) { _ in } }
        #expect(try fixture.files().previous(outage.output, resuming: true).predictions.count == 1)
        let mismatch = fixture.run(Gateway(model: "B"))
        await #expect(throws: BatchError.self) { try await mismatch.run(isCurrent: { true }) { _ in } }
        #expect(try fixture.files().previous(mismatch.output, resuming: true).predictions.isEmpty)
        let mixed = try String(contentsOf: outage.output, encoding: .utf8)
            .replacingOccurrences(of: "\"row\":1", with: "\"row\":2")
        try Data(mixed.utf8).write(to: outage.output)
        #expect(throws: BatchError.self) { try fixture.files().previous(outage.output, resuming: true) }
    }
}
