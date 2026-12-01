import Foundation
import Observation
import VerdictDomain

@MainActor
@Observable
public final class UsageModel {
    public enum State: Equatable, Sendable {
        case empty
        case loaded(UsageReport, importError: String?)
        case failed(String)
    }

    public static let fileNameKey = "usageFileName"
    public static let legacyFilePathKey = "usageFilePath"

    public private(set) var state: State = .empty
    public private(set) var fileName: String

    @ObservationIgnored private let store: any UsageStore
    @ObservationIgnored private let preferences: any PreferencesStore

    public init(store: any UsageStore, preferences: any PreferencesStore) {
        self.store = store
        self.preferences = preferences
        self.fileName = preferences.string(forKey: Self.fileNameKey) ?? ""
    }

    public var report: UsageReport? {
        if case .loaded(let report, _) = state { report } else { nil }
    }

    public var importError: String? {
        if case .loaded(_, let importError) = state { importError } else { nil }
    }

    public func load() async {
        let legacyPath = preferences.string(forKey: Self.legacyFilePathKey) ?? ""
        preferences.set("", forKey: Self.legacyFilePathKey)
        if !legacyPath.isEmpty, !store.hasStoredReport {
            await importUsage(from: URL(filePath: legacyPath))
            return
        }
        guard store.hasStoredReport else {
            state = .empty
            return
        }
        do {
            show(try await Self.loadReport(using: store))
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    @discardableResult
    public func importUsage(from url: URL) async -> Bool {
        do {
            show(try await Self.importReport(using: store, from: url))
            fileName = url.lastPathComponent
            preferences.set(fileName, forKey: Self.fileNameKey)
            return true
        } catch {
            recordImportFailure(error.localizedDescription)
            return false
        }
    }

    public func recordImportFailure(_ message: String) {
        if case .loaded(let report, _) = state {
            state = .loaded(report, importError: message)
        } else {
            state = .failed(message)
        }
    }

    public func clearImportError() {
        if case .loaded(let report, _) = state {
            state = .loaded(report, importError: nil)
        }
    }

    private func show(_ report: UsageReport) {
        state = report.days.isEmpty ? .empty : .loaded(report, importError: nil)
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
