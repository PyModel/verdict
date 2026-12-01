import Foundation
import Observation
import VerdictDomain

@MainActor
@Observable
public final class UsageModel {
    public static let fileNameKey = "usageFileName"
    public static let legacyFilePathKey = "usageFilePath"

    public private(set) var report: UsageReport?
    public private(set) var error: String?
    public private(set) var fileName: String

    @ObservationIgnored private let store: any UsageStore
    @ObservationIgnored private let preferences: any PreferencesStore

    public init(store: any UsageStore, preferences: any PreferencesStore) {
        self.store = store
        self.preferences = preferences
        self.fileName = preferences.string(forKey: Self.fileNameKey) ?? ""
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
        guard store.hasStoredReport else { return }
        let store = store
        do {
            report = try await Task.detached { try store.load() }.value
            error = nil
        } catch {
            report = nil
            self.error = error.localizedDescription
        }
    }

    public func importUsage(from url: URL) async {
        let store = store
        do {
            report = try await Task.detached { try store.importFile(from: url) }.value
            fileName = url.lastPathComponent
            preferences.set(fileName, forKey: Self.fileNameKey)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    public func recordImportFailure(_ message: String) {
        error = message
    }
}
