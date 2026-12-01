import Foundation
import os
import VerdictDomain

public final class HuggingFaceArtifactTransfer: ArtifactTransfer, Sendable {
    public static let stallTimeout: TimeInterval = 60
    public static let maxDownloadTime: TimeInterval = 7 * 24 * 60 * 60

    private let session: URLSession

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = Self.stallTimeout
            configuration.timeoutIntervalForResource = Self.maxDownloadTime
            self.session = URLSession(configuration: configuration)
        }
    }

    public func download(
        from url: URL,
        token: HuggingFaceToken?,
        onProgress: @escaping @Sendable (Int64) -> Void
    ) async throws -> URL {
        let delegate = HuggingFaceDownloadDelegate()
        let progress = Task {
            while !Task.isCancelled {
                if let task = delegate.task {
                    onProgress(task.countOfBytesReceived)
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        defer { progress.cancel() }

        let request = Self.request(for: url, token: token)
        let temporary: URL
        let response: URLResponse
        do {
            (temporary, response) = try await session.download(for: request, delegate: delegate)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        }
        progress.cancel()

        guard let status = (response as? HTTPURLResponse)?.statusCode, status == 200 else {
            try? FileManager.default.removeItem(at: temporary)
            let status = (response as? HTTPURLResponse)?.statusCode
            throw ModelDownloadError(message: status.map(Self.failureMessage(status:)) ?? "Hugging Face sent an unexpected response.")
        }
        return temporary
    }

    public static func request(for url: URL, token: HuggingFaceToken?) -> URLRequest {
        var request = URLRequest(url: url)
        if let token {
            request.setValue("Bearer \(token.rawValue)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    public static func failureMessage(status: Int) -> String {
        switch status {
        case 401, 403: "Hugging Face refused the download (HTTP \(status)). Check the access token."
        case 404: "The model file was not found on Hugging Face (HTTP 404)."
        case 429: "Hugging Face rate limit reached. Add an access token or try again later."
        default: "The download failed (HTTP \(status))."
        }
    }
}

final class HuggingFaceDownloadDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    private let current = OSAllocatedUnfairLock<URLSessionTask?>(initialState: nil)

    var task: URLSessionTask? { current.withLock { $0 } }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        current.withLock { $0 = task }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        Self.keepingTokenOnlyOnHuggingFace(request)
    }

    static func keepingTokenOnlyOnHuggingFace(_ request: URLRequest) -> URLRequest {
        guard request.url?.scheme != "https" || request.url?.host() != "huggingface.co" else { return request }
        var stripped = request
        stripped.setValue(nil, forHTTPHeaderField: "Authorization")
        return stripped
    }
}
