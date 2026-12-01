import Foundation

public struct AppPaths: Equatable, Sendable {
    public let modelsRoot: URL
    public let appSupportDirectory: URL
    public let serverLogURL: URL
    public let diagnosticReportsDirectory: URL

    public init(
        modelsRoot: URL = URL.homeDirectory.appending(path: "models/gguf"),
        appSupportDirectory: URL = URL.applicationSupportDirectory.appending(path: "Verdict"),
        serverLogURL: URL = URL.libraryDirectory.appending(path: "Logs/Verdict/server.log"),
        diagnosticReportsDirectory: URL = URL.libraryDirectory.appending(path: "Logs/DiagnosticReports")
    ) {
        self.modelsRoot = modelsRoot
        self.appSupportDirectory = appSupportDirectory
        self.serverLogURL = serverLogURL
        self.diagnosticReportsDirectory = diagnosticReportsDirectory
    }

    public static let standard = AppPaths()

    public var configURL: URL {
        appSupportDirectory.appending(path: "config.json")
    }

    public var apiKeyURL: URL {
        appSupportDirectory.appending(path: "api-key")
    }

    public var passwordURL: URL {
        appSupportDirectory.appending(path: "network-password")
    }

    public var pidFileURL: URL {
        appSupportDirectory.appending(path: "server.pid")
    }

    public var verifiedModelsDirectory: URL {
        appSupportDirectory.appending(path: "verified-models")
    }

    public var requestLogURL: URL {
        serverLogURL.deletingLastPathComponent().appending(path: "requests.jsonl")
    }
}
