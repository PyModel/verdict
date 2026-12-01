import os
import UserNotifications

@MainActor
protocol UpdateNotificationCenter: AnyObject {
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool
    func add(_ request: UNNotificationRequest) async throws
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
    func removeDeliveredNotifications(withIdentifiers identifiers: [String])
}

extension UNUserNotificationCenter: UpdateNotificationCenter {}

@MainActor
final class UpdateNotifier: NSObject, @preconcurrency UNUserNotificationCenterDelegate {
    static let identifier = "com.pymodel.verdict.update-available"

    var onOpen: () -> Void = {}
    private let center: any UpdateNotificationCenter
    private let logger = Logger(subsystem: "com.pymodel.verdict", category: "updates")
    private var generation = 0

    convenience override init() {
        let center = UNUserNotificationCenter.current()
        self.init(center: center)
        center.delegate = self
    }

    init(center: any UpdateNotificationCenter) {
        self.center = center
        super.init()
    }

    func announce(version: String) {
        let generation = generation
        Task {
            do {
                guard try await center.requestAuthorization(options: [.alert]), generation == self.generation else { return }
                let content = UNMutableNotificationContent()
                content.title = "Verdict \(version) is available"
                content.body = "Click to see what's new and install it."
                try await center.add(UNNotificationRequest(identifier: Self.identifier, content: content, trigger: nil))
                if generation != self.generation { removeNotification() }
            } catch {
                logger.error("Could not post the update notification: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func withdraw() {
        generation += 1
        removeNotification()
    }

    private func removeNotification() {
        center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])
        center.removeDeliveredNotifications(withIdentifiers: [Self.identifier])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.notification.request.identifier == Self.identifier,
           response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            onOpen()
        }
        completionHandler()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list])
    }
}
