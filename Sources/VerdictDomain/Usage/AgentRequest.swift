import Foundation

public struct AgentRequest: Identifiable, Equatable, Encodable, Sendable {
    public let id: Int
    public let time: Date
    public let client: String
    public let status: Int
    public let durationMilliseconds: Int?
    public let inputTokens: Int
    public let questions: Int
    public let fromNetwork: Bool
    public let errorType: String?

    public init(
        id: Int,
        time: Date,
        client: String,
        status: Int,
        durationMilliseconds: Int?,
        inputTokens: Int,
        questions: Int,
        fromNetwork: Bool,
        errorType: String?
    ) {
        self.id = id
        self.time = time
        self.client = client
        self.status = status
        self.durationMilliseconds = durationMilliseconds
        self.inputTokens = inputTokens
        self.questions = questions
        self.fromNetwork = fromNetwork
        self.errorType = errorType
    }

    public var succeeded: Bool { (200..<300).contains(status) }

    public var agent: String {
        CodingAgent.matching(client: client)?.name ?? Self.unknownName(for: client)
    }

    public var agentIcon: String? {
        CodingAgent.matching(client: client)?.icon
    }

    static func unknownName(for client: String) -> String {
        switch client {
        case "": "Unnamed client"
        case "node": "Node.js client"
        case "curl": "curl"
        case "python-requests", "python-httpx", "python-urllib": "Python client"
        default: client
        }
    }

    public static func parse(lines: some Sequence<Substring>, firstID: Int = 0) -> [AgentRequest] {
        let decoder = JSONDecoder()
        var requests: [AgentRequest] = []
        for (offset, line) in lines.enumerated() where !line.isEmpty {
            guard let row = try? decoder.decode(Row.self, from: Data(line.utf8)), row.timeMs > 0 else { continue }
            requests.append(AgentRequest(
                id: firstID + offset,
                time: Date(timeIntervalSince1970: Double(row.timeMs) / 1000),
                client: row.client ?? "",
                status: row.status,
                durationMilliseconds: row.durationMs.flatMap { $0 >= 0 ? $0 : nil },
                inputTokens: max(row.inputTokens ?? 0, 0),
                questions: max(row.questions ?? 0, 0),
                fromNetwork: row.remote == "network",
                errorType: row.error
            ))
        }
        return requests
    }

    private struct Row: Decodable {
        let timeMs: Int64
        let client: String?
        let status: Int
        let durationMs: Int?
        let inputTokens: Int?
        let questions: Int?
        let remote: String?
        let error: String?

        enum CodingKeys: String, CodingKey {
            case timeMs = "time_ms"
            case client
            case status
            case durationMs = "duration_ms"
            case inputTokens = "input_tokens"
            case questions
            case remote
            case error
        }
    }
}
