import Foundation
import Testing
import VerdictDomain
@testable import VerdictApplication

@MainActor
struct UsageModelTests {
    private func sampleReport(agent: String) -> UsageReport {
        UsageReport(days: [UsageDay(date: Date(timeIntervalSince1970: 100), agent: agent, requests: 5, inputTokens: 50, outputTokens: 10)])
    }

    @Test func migratesLegacyPathOnceAndClearsPreference() async {
        let store = FakeUsageStore()
        let legacyURL = URL(filePath: "/Downloads/usage-export.json")
        let report = sampleReport(agent: "codex")
        store.registerImport(report, for: legacyURL)
        let preferences = InMemoryPreferencesStore()
        preferences.set(legacyURL.path(percentEncoded: false), forKey: UsageModel.legacyFilePathKey)

        let model = UsageModel(store: store, preferences: preferences)
        await model.load()

        #expect(model.report == report)
        #expect(model.fileName == "usage-export.json")
        #expect(preferences.string(forKey: UsageModel.legacyFilePathKey) == "")
        #expect(store.importedURLs == [legacyURL])

        await model.load()
        #expect(store.importedURLs == [legacyURL])
    }

    @Test func loadsExistingStoredReportWithoutReimportingLegacyPath() async {
        let store = FakeUsageStore()
        let existing = sampleReport(agent: "claude")
        store.setStored(existing)
        let preferences = InMemoryPreferencesStore()
        preferences.set("/Downloads/old.json", forKey: UsageModel.legacyFilePathKey)

        let model = UsageModel(store: store, preferences: preferences)
        await model.load()

        #expect(model.report == existing)
        #expect(store.importedURLs.isEmpty)
        #expect(preferences.string(forKey: UsageModel.legacyFilePathKey) == "")
    }

    @Test func failedImportPreservesLoadedReportAndSurfacesImportError() async {
        let store = FakeUsageStore()
        let existing = sampleReport(agent: "claude")
        store.setStored(existing)
        let model = UsageModel(store: store, preferences: InMemoryPreferencesStore())
        await model.load()

        await model.importUsage(from: URL(filePath: "/Downloads/bad.json"))

        #expect(model.state == .loaded(existing, importError: UsageReportError.unreadable.localizedDescription))
        #expect(model.importError != nil)
        model.clearImportError()
        #expect(model.importError == nil)
    }

    @Test func aFailedLoadDoesNotKeepAnEarlierImportError() async {
        let store = FakeUsageStore()
        let existing = sampleReport(agent: "claude")
        store.setStored(existing)
        let model = UsageModel(store: store, preferences: InMemoryPreferencesStore())
        await model.load()
        await model.importUsage(from: URL(filePath: "/Downloads/bad.json"))
        #expect(model.importError != nil)

        store.setLoadError(UsageReportError.unreadable)
        await model.load()

        #expect(model.importError == nil)
        guard case .failed = model.state else {
            Issue.record("expected failed state, got \(model.state)")
            return
        }
    }

    @Test func aMissingLegacyFileIsTriedOnceAndReported() async {
        let preferences = InMemoryPreferencesStore()
        preferences.set("/Downloads/gone.json", forKey: UsageModel.legacyFilePathKey)
        let store = FakeUsageStore()
        let model = UsageModel(store: store, preferences: preferences)

        await model.load()
        guard case .failed = model.state else {
            Issue.record("expected failed state, got \(model.state)")
            return
        }
        await model.load()

        #expect(store.importedURLs == [URL(filePath: "/Downloads/gone.json")])
    }
}
