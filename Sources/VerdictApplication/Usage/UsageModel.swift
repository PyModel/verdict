import Foundation
import Observation
import VerdictDomain

@MainActor
@Observable
public final class UsageModel {
    public enum State: Equatable, Sendable {
        case empty
        case loaded(UsageReport)
        case failed(String)
    }

    public static let fileNameKey = "usageFileName"
    public static let legacyFilePathKey = "usageFilePath"

    public private(set) var state: State = .empty
    public private(set) var importError: String?
    public private(set) var fileName: String

    @ObservationIgnored private let store: any UsageStore
    @ObservationIgnored private let preferences: any PreferencesStore

    public init(store: any UsageStore, preferences: any PreferencesStore) {
        self.store = store
        self.preferences = preferences
        self.fileName = preferences.string(forKey: Self.fileNameKey) ?? ""
    }

    public var report: UsageReport? {
        if case .loaded(let report) = state { report } else { nil }
    }

    public var error: String? {
        switch state {
        case .failed(let message): message
        case .loaded: importError
        case .empty: importError
        }
    }

    public func load() async {
        if let legacyPath = preferences.string(forKey: Self.legacyFilePathKey), !legacyPath.isEmpty {
            let legacy = URL(filePath: legacyPath)
            preferences.set("", forKey: Self.legacyFilePathKey)
            if !store.hasStoredReport {
                await importUsage(from: legacy)
                return
            }
        }
        guard store.hasStoredReport else {
            state = .empty
            return
        }
        do {
            let loaded = try await Self.loadReport(using: store)
            state = loaded.days.isEmpty ? .empty : .loaded(loaded)
            importError = nil
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    public func importUsage(from url: URL) async {
        do {
            let imported = try await Self.importReport(using: store, from: url)
            state = imported.days.isEmpty ? .empty : .loaded(imported)
            fileName = url.lastPathComponent
            preferences.set(fileName, forKey: Self.fileNameKey)
            importError = nil
        } catch {
            recordImportFailure(error.localizedDescription)
        }
    }

    public func recordImportFailure(_ message: String) {
        switch state {
        case .loaded:
            importError = message
        case .empty, .failed:
            state = .failed(message)
            importError = nil
        }
    }

    public func clearImportError() {
        importError = nil
    }

    @concurrent
    private nonisolated static func loadReport(using store: any UsageStore) async throws -> UsageReport {
        try store.load()
    }

    @concurrent
    private nonisolated static func importReport(using store: any UsageStore, from url: URL) async throws -> UsageReport {
        try store.importFile(from: url)
    }
}
