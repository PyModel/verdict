import Foundation
import Observation

@MainActor
@Observable
public final class UpdateModel {
    public enum Status: Equatable, Sendable {
        case idle
        case checking
        case finished(UpdateCheck, at: Date)
        case failed(String)
    }

    public static let interval: TimeInterval = 24 * 60 * 60
    private static let automaticKey = "checkForUpdatesAutomatically"
    private static let lastCheckKey = "lastUpdateCheck"

    public let currentVersion: String
    public private(set) var status = Status.idle

    public var checksAutomatically: Bool {
        didSet { defaults.set(checksAutomatically, forKey: Self.automaticKey) }
    }

    public var available: AppRelease? {
        if case .finished(.available(let release), _) = status { release } else { nil }
    }

    private let checker: UpdateChecker
    private let defaults: UserDefaults
    private let now: @Sendable () -> Date

    public init(currentVersion: String, checker: UpdateChecker = UpdateChecker(), defaults: UserDefaults = .standard, now: @escaping @Sendable () -> Date = Date.init) {
        self.currentVersion = currentVersion
        self.checker = checker
        self.defaults = defaults
        self.now = now
        checksAutomatically = defaults.object(forKey: Self.automaticKey) as? Bool ?? true
    }

    public func checkIfDue() async {
        guard checksAutomatically else { return }
        if let last = defaults.object(forKey: Self.lastCheckKey) as? Date, now().timeIntervalSince(last) < Self.interval {
            return
        }
        await check()
    }

    public func check() async {
        guard status != .checking else { return }
        status = .checking
        do {
            let result = try await checker.check(currentVersion: currentVersion)
            let checkedAt = now()
            defaults.set(checkedAt, forKey: Self.lastCheckKey)
            status = .finished(result, at: checkedAt)
        } catch {
            status = .failed(error.localizedDescription)
        }
    }
}
