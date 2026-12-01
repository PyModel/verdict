import Foundation
import VerdictDomain

public struct URLSessionDecisionsClient: DecisionsTransport {
    public static let maxResponseBytes = 1_000_000

    private let session: URLSession
    private let timeout: TimeInterval

    public init(session: URLSession = .shared, timeout: TimeInterval = 120) {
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
            throw DecisionsError.server(status: http.statusCode, message: Self.errorMessage(in: data))
        }
    }

    static func errorMessage(in data: Data) -> String {
        struct Wire: Decodable {
            struct Detail: Decodable { let message: String }
            let error: Detail
        }
        if let wire = try? JSONDecoder().decode(Wire.self, from: data) {
            return String(wire.error.message.prefix(300))
        }
        return String(decoding: data.prefix(300), as: UTF8.self)
    }
}
