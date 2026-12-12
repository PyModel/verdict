import Foundation

public struct BatchError: LocalizedError, Sendable {
    public let errorDescription: String?

    public init(_ message: String) {
        errorDescription = message
    }
}

public struct BatchDataset: Sendable {
    public struct Row: Decodable, Sendable {
        public let text: String
        public let label: String?

        private enum CodingKeys: CodingKey { case text, label }

        fileprivate init(text: String, label: String?) {
            self.text = text
            self.label = label
        }

        public init(from decoder: any Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            text = try fields.decode(String.self, forKey: .text)
            if let value = try? fields.decode(Bool.self, forKey: .label) {
                label = String(value)
            } else if let value = try? fields.decode(Int.self, forKey: .label) {
                label = String(value)
            } else {
                label = try fields.decodeIfPresent(String.self, forKey: .label)
            }
        }
    }

    public static let maxBytes = 16 * 1_024 * 1_024
    public static let maxRows = 10_000

    public let rows: [Row?]

    public init(data: Data, fileExtension: String) throws {
        guard data.count <= Self.maxBytes else { throw BatchError("Choose a file up to 16 MB.") }
        guard var source = String(data: data, encoding: .utf8) else { throw BatchError("Choose a UTF-8 file.") }
        if source.first == "\u{feff}" { source.removeFirst() }
        switch fileExtension.lowercased() {
        case "jsonl":
            var records: [Row?] = []
            let decoder = JSONDecoder()
            var remaining = source.utf8[...]
            while !remaining.isEmpty {
                let end = remaining.firstIndex(of: 10) ?? remaining.endIndex
                let line = remaining[..<end]
                remaining = remaining[end...].dropFirst()
                if line.allSatisfy({ $0 == 13 || $0 == 32 || $0 == 9 }) { continue }
                guard records.count < Self.maxRows else { throw Self.tooMany }
                records.append(try? decoder.decode(Row.self, from: Data(line)))
            }
            rows = records
        case "csv":
            rows = try Self.csv(source)
        default:
            throw BatchError("Choose a CSV or JSONL file.")
        }
        guard !rows.isEmpty else { throw BatchError("The file has no records.") }
    }

    private static var tooMany: BatchError { BatchError("Choose a file with up to 10,000 records.") }

    private static func csv(_ source: String) throws -> [Row?] {
        var records = [Row?]()
        var header = [String]()
        var fields = [String]()
        var field = [UInt8]()
        var quoted = false
        var closed = false
        var afterCR = false

        func finishField() throws {
            guard fields.count < 128 else { throw BatchError("CSV files support up to 128 columns.") }
            fields.append(String(decoding: field, as: UTF8.self))
            field.removeAll(keepingCapacity: true)
            closed = false
        }

        func finishRow() throws {
            if fields.isEmpty && field.isEmpty && !closed { return }
            try finishField()
            defer { fields.removeAll(keepingCapacity: true) }
            if header.isEmpty {
                header = fields.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                guard header.contains("text"), Set(header).count == header.count else {
                    throw BatchError("Use unique CSV headers including a text column and an optional label column.")
                }
                return
            }
            guard records.count < Self.maxRows else { throw tooMany }
            guard fields.count == header.count, let index = header.firstIndex(of: "text") else {
                records.append(nil)
                return
            }
            records.append(Row(text: fields[index], label: header.firstIndex(of: "label").map { fields[$0] }))
        }

        for byte in source.utf8 {
            if afterCR {
                afterCR = false
                if byte == 10 { continue }
            }
            if quoted {
                if byte == 34 {
                    quoted = false
                    closed = true
                } else {
                    field.append(byte)
                }
                continue
            }
            switch byte {
            case 34 where field.isEmpty || closed:
                if closed { field.append(byte) }
                closed = false
                quoted = true
            case 44:
                try finishField()
            case 10, 13:
                try finishRow()
                afterCR = byte == 13
            default:
                guard !closed, byte != 34 else {
                    throw BatchError("Check the quotes in CSV record \(records.count + 1).")
                }
                field.append(byte)
            }
        }
        guard !quoted else { throw BatchError("The CSV ends inside a quoted field.") }
        try finishRow()
        return records
    }
}
