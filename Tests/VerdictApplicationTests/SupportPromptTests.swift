import Foundation
import Testing
@testable import VerdictApplication

@MainActor
struct SupportPromptTests {
    private final class Clock: @unchecked Sendable {
        var date = Date(timeIntervalSinceReferenceDate: 800_000_000)
    }

    private let day: TimeInterval = 24 * 60 * 60

    @Test func nothingIsDueBeforeTheFirstLaunchIsRecorded() {
        let clock = Clock()
        let prompt = SupportPrompt(preferences: InMemoryPreferencesStore()) { clock.date }
        clock.date += 1_000 * day
        #expect(!prompt.isDue())
    }

    @Test func aLaterLaunchKeepsTheFirstDate() {
        let clock = Clock()
        let prompt = SupportPrompt(preferences: InMemoryPreferencesStore()) { clock.date }
        #expect(prompt.recordLaunch())
        clock.date += 10 * day
        #expect(!prompt.recordLaunch())
        clock.date += 4 * day
        #expect(prompt.isDue())
    }

    @Test func itWaitsTwoWeeksAfterTheFirstLaunch() {
        let clock = Clock()
        let prompt = SupportPrompt(preferences: InMemoryPreferencesStore()) { clock.date }
        prompt.recordLaunch()
        #expect(!prompt.isDue())
        clock.date += 13 * day
        #expect(!prompt.isDue())
    }

    @Test func itBecomesDueAfterTwoWeeksOfUse() {
        let clock = Clock()
        let prompt = SupportPrompt(preferences: InMemoryPreferencesStore()) { clock.date }
        prompt.recordLaunch()
        clock.date += 14 * day
        #expect(prompt.isDue())
    }

    @Test func showingItWaitsAboutThreeMonthsBeforeAskingAgain() {
        let clock = Clock()
        let prompt = SupportPrompt(preferences: InMemoryPreferencesStore()) { clock.date }
        prompt.recordLaunch()
        clock.date += 14 * day
        prompt.markShown()
        clock.date += 89 * day
        #expect(!prompt.isDue())
        clock.date += 1 * day
        #expect(prompt.isDue())
    }

    @Test func optingOutStopsItForGood() {
        let clock = Clock()
        let preferences = InMemoryPreferencesStore()
        let prompt = SupportPrompt(preferences: preferences) { clock.date }
        prompt.recordLaunch()
        prompt.optOut()
        clock.date += 1_000 * day
        #expect(!SupportPrompt(preferences: preferences) { clock.date }.isDue())
    }
}
