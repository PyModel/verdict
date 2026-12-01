import Foundation
import Testing
@testable import VerdictCore

@Suite struct UpdateCheckerTests {
    private static let release = """
    {"tag_name":"v0.2.0","html_url":"https://github.com/PyModel/verdict/releases/tag/v0.2.0",
     "assets":[{"browser_download_url":"https://github.com/PyModel/verdict/releases/download/v0.2.0/Verdict-0.2.0.dmg"}]}
    """

    private func checker(_ status: Int, _ body: String) -> UpdateChecker {
        let (session, url) = StubProtocol.session(replying: status, body: body)
        return UpdateChecker(session: session, endpoint: url)
    }

    @Test func aNewerReleaseIsOfferedWithItsDiskImage() async throws {
        let result = try await checker(200, Self.release).check(currentVersion: "0.1.0")
        #expect(result == .available(AppRelease(
            version: "0.2.0",
            pageURL: URL(string: "https://github.com/PyModel/verdict/releases/tag/v0.2.0")!,
            downloadURL: URL(string: "https://github.com/PyModel/verdict/releases/download/v0.2.0/Verdict-0.2.0.dmg")!
        )))
    }

    @Test func theSameOrAnOlderReleaseIsUpToDate() async throws {
        #expect(try await checker(200, Self.release).check(currentVersion: "0.2.0") == .upToDate(latest: "0.2.0"))
        #expect(try await checker(200, Self.release).check(currentVersion: "0.10.0") == .upToDate(latest: "0.2.0"))
    }

    @Test func noPublishedReleaseIsNotAnError() async throws {
        #expect(try await checker(404, #"{"message":"Not Found"}"#).check(currentVersion: "0.1.0") == .noReleases)
    }

    @Test func linksOutsideGitHubAreRefused() async {
        let foreignPage = #"{"tag_name":"v9.0.0","html_url":"https://evil.example/verdict","assets":[]}"#
        await #expect(throws: UpdateCheckError.badResponse) { try await checker(200, foreignPage).check(currentVersion: "0.1.0") }
        let foreignAsset = #"{"tag_name":"v9.0.0","html_url":"https://github.com/PyModel/verdict/releases/tag/v9.0.0","assets":[{"browser_download_url":"http://github.com/x.dmg"},{"browser_download_url":"https://evil.example/x.dmg"}]}"#
        let result = try? await checker(200, foreignAsset).check(currentVersion: "0.1.0")
        guard case .available(let release) = result else { Issue.record("expected an available release"); return }
        #expect(release.downloadURL == nil)
    }

    @Test func serverErrorsAndGarbageAreReported() async {
        await #expect(throws: UpdateCheckError.status(500)) { try await checker(500, "").check(currentVersion: "0.1.0") }
        await #expect(throws: UpdateCheckError.badResponse) { try await checker(200, "{}").check(currentVersion: "0.1.0") }
    }

    @Test func versionsCompareNumerically() {
        #expect(AppRelease.isVersion("0.10.0", newerThan: "0.9.9"))
        #expect(AppRelease.isVersion("v1.0", newerThan: "0.99.0"))
        #expect(!AppRelease.isVersion("0.1.0", newerThan: "0.1"))
        #expect(!AppRelease.isVersion("0.1.0-beta", newerThan: "0.1.0"))
    }
}

@MainActor
@Suite struct UpdateModelTests {
    private func defaults() -> UserDefaults {
        let name = "verdict-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func model(_ defaults: UserDefaults, status: Int = 404, at date: Date = Date(timeIntervalSince1970: 1_000_000)) -> (UpdateModel, URL) {
        let (session, url) = StubProtocol.session(replying: status, body: #"{"message":"Not Found"}"#)
        return (UpdateModel(currentVersion: "0.1.0", checker: UpdateChecker(session: session, endpoint: url), defaults: defaults, now: { date }), url)
    }

    @Test func automaticChecksRunOncePerDay() async {
        let store = defaults()
        let start = Date(timeIntervalSince1970: 1_000_000)
        let (first, firstURL) = model(store, at: start)
        await first.checkIfDue()
        #expect(StubProtocol.lastRequest(to: firstURL) != nil)
        #expect(first.status == .finished(.noReleases, at: start))

        let (soon, soonURL) = model(store, at: start.addingTimeInterval(3600))
        await soon.checkIfDue()
        #expect(StubProtocol.lastRequest(to: soonURL) == nil)

        let (later, laterURL) = model(store, at: start.addingTimeInterval(UpdateModel.interval + 1))
        await later.checkIfDue()
        #expect(StubProtocol.lastRequest(to: laterURL) != nil)
    }

    @Test func turningAutomaticChecksOffStopsThemButNotAManualCheck() async {
        let store = defaults()
        let (updates, url) = model(store)
        updates.checksAutomatically = false
        await updates.checkIfDue()
        #expect(StubProtocol.lastRequest(to: url) == nil)
        #expect(model(store).0.checksAutomatically == false)
        await updates.check()
        #expect(StubProtocol.lastRequest(to: url) != nil)
    }

    @Test func aFailedCheckIsReportedAndNotRecorded() async {
        let store = defaults()
        let (updates, _) = model(store, status: 500)
        await updates.check()
        #expect(updates.status == .failed(UpdateCheckError.status(500).localizedDescription))
        #expect(store.object(forKey: "lastUpdateCheck") == nil)
    }
}
