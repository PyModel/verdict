import Foundation
import VerdictDomain

@MainActor
public final class SupportPrompt {
    static let firstSeenKey = "supportPromptFirstSeen"
    static let lastShownKey = "supportPromptLastShown"
    static let optedOutKey = "supportPromptOptedOut"

    public static let firstDelay: TimeInterval = 14 * 24 * 60 * 60
    public static let repeatInterval: TimeInterval = 90 * 24 * 60 * 60

    private let preferences: any PreferencesStore
    private let now: @Sendable () -> Date

    public init(preferences: any PreferencesStore, now: @escaping @Sendable () -> Date = { .now }) {
        self.preferences = preferences
        self.now = now
    }

    @discardableResult
    public func recordLaunch() -> Bool {
        guard preferences.date(forKey: Self.firstSeenKey) == nil else { return false }
        preferences.set(now(), forKey: Self.firstSeenKey)
        return true
    }

    public func isDue() -> Bool {
        guard !preferences.bool(forKey: Self.optedOutKey) else { return false }
        let current = now()
        guard let firstSeen = preferences.date(forKey: Self.firstSeenKey) else { return false }
        guard current.timeIntervalSince(firstSeen) >= Self.firstDelay else { return false }
        guard let lastShown = preferences.date(forKey: Self.lastShownKey) else { return true }
        return current.timeIntervalSince(lastShown) >= Self.repeatInterval
    }

    public func markShown() {
        preferences.set(now(), forKey: Self.lastShownKey)
    }

    public func optOut() {
        preferences.set(true, forKey: Self.optedOutKey)
    }
}
