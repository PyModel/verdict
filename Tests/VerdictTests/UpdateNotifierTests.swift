import Testing
import UserNotifications
@testable import Verdict

@MainActor
final class GatedNotificationCenter: UpdateNotificationCenter {
    var authorizationGate: CheckedContinuation<Bool, Never>?
    var addGate: CheckedContinuation<Void, Never>?
    var holdsAdd = false
    var added: [String] = []
    var removed: [String] = []

    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        await withCheckedContinuation { authorizationGate = $0 }
    }

    func add(_ request: UNNotificationRequest) async throws {
        if holdsAdd { await withCheckedContinuation { addGate = $0 } }
        added.append(request.identifier)
    }

    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        removed += identifiers
    }

    func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {}

    func settle() async {
        for _ in 0..<50 { await Task.yield() }
    }
}

@MainActor
struct UpdateNotifierTests {
    @Test func postsWhenNothingWithdrawsTheUpdate() async {
        let center = GatedNotificationCenter()
        let notifier = UpdateNotifier(center: center)
        notifier.announce(version: "9.9.9")
        await center.settle()
        center.authorizationGate?.resume(returning: true)
        await center.settle()
        #expect(center.added == [UpdateNotifier.identifier])
        #expect(center.removed.isEmpty)
    }

    @Test func doesNotPostAfterAWithdrawDuringTheAuthorizationPrompt() async {
        let center = GatedNotificationCenter()
        let notifier = UpdateNotifier(center: center)
        notifier.announce(version: "9.9.9")
        await center.settle()
        notifier.withdraw()
        center.authorizationGate?.resume(returning: true)
        await center.settle()
        #expect(center.added.isEmpty)
    }

    @Test func removesANotificationAddedWhileAWithdrawRan() async {
        let center = GatedNotificationCenter()
        center.holdsAdd = true
        let notifier = UpdateNotifier(center: center)
        notifier.announce(version: "9.9.9")
        await center.settle()
        center.authorizationGate?.resume(returning: true)
        await center.settle()
        notifier.withdraw()
        let removalsBeforeAddFinished = center.removed.count
        center.addGate?.resume()
        await center.settle()
        #expect(center.added == [UpdateNotifier.identifier])
        #expect(center.removed.count > removalsBeforeAddFinished)
    }
}
