import Foundation
import VerdictDomain

public struct URLSessionDecisionsClient: DecisionsTransport {
    public static let maxResponseBytes = 1_000_000

    private let session: URLSession
    private let timeout: TimeInterval

    public init(session: URLSession = .shared, timeout: TimeInterval = 600) {
        self.session = session
        self.timeout = timeout
    }

    public func send(_ request: DecisionRequest, to endpoint: DecisionEndpoint) async throws -> DecisionResponse {
        var urlRequest = URLRequest(url: endpoint.url, timeoutInterval: timeout)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try JSONEncoder().encode(request)
        if let token = endpoint.bearerToken {
            urlRequest.setValue("Bearer \(token.rawValue)", forHTTPHeaderField: "Authorization")
        }

        let start = ContinuousClock.now
        var data = Data()
        let response: URLResponse
        do {
            let (bytes, reply) = try await session.bytes(for: urlRequest)
            response = reply
            guard reply.expectedContentLength <= Int64(Self.maxResponseBytes) else { throw DecisionsError.tooLarge }
            for try await byte in bytes {
                guard data.count < Self.maxResponseBytes else { throw DecisionsError.tooLarge }
                data.append(byte)
            }
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch let error as URLError where error.code == .timedOut {
            throw DecisionsError.timedOut
        } catch let error as URLError {
            throw DecisionsError.unreachable(error.localizedDescription)
        }
        let requestTime = ContinuousClock.now - start

        guard let http = response as? HTTPURLResponse else {
            throw DecisionsError.invalidResponse("The reply is not HTTP.")
        }
        switch http.statusCode {
        case 200..<300:
            return try DecisionResponse.validated(data, for: request.questions, requestTime: requestTime)
        case 401:
            throw DecisionsError.unauthorized
        default:
            throw Self.error(status: http.statusCode, in: data)
        }
    }

    static func error(status: Int, in data: Data) -> DecisionsError {
        struct Wire: Decodable {
            struct Detail: Decodable {
                let message: String
                let type: String?
                let promptTokens: Int?
                let contextSize: Int?

                enum CodingKeys: String, CodingKey {
                    case message, type
                    case promptTokens = "n_prompt_tokens"
                    case contextSize = "n_ctx"
                }
            }
            let error: Detail
        }
        guard let detail = try? JSONDecoder().decode(Wire.self, from: data).error else {
            return .server(status: status, message: String(decoding: data.prefix(300), as: UTF8.self))
        }
        if detail.type == "exceed_context_size_error", let tokens = detail.promptTokens, let limit = detail.contextSize {
            return .inputTooLong(tokens: tokens, limit: limit)
        }
        if let match = detail.message.firstMatch(of: /^input \((\d+) tokens\) is too large to process\. increase the physical batch size \(current batch size: (\d+)\)/),
           let tokens = Int(match.1), let limit = Int(match.2) {
            return .inputTooLong(tokens: tokens, limit: limit)
        }
        return .server(status: status, message: String(detail.message.prefix(300)))
    }
}
