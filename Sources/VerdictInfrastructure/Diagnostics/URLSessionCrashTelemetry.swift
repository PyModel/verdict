import Foundation
import VerdictDomain

public struct URLSessionCrashTelemetry: CrashTelemetryGateway {
    public static let defaultEndpoint = URL(string: "https://verdict.pymodel.com/v1/crashes")!

    private let session: URLSession
    private let endpoint: URL

    public init(session: URLSession = .shared, endpoint: URL = defaultEndpoint) {
        self.session = session
        self.endpoint = endpoint
    }

    public func send(_ report: CrashReport) async throws -> URL? {
        var request = URLRequest(url: endpoint, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(CrashPayload(report))
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw CrashTelemetryError.rejected((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        guard let issue = (try? JSONDecoder().decode(Receipt.self, from: data))?.issue,
              let url = URL(string: issue),
              url.scheme == "https",
              url.host() == "github.com"
        else { return nil }
        return url
    }

    private struct Receipt: Decodable {
        let issue: String?
    }
}
