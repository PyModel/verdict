import os
import UserNotifications

@MainActor
final class UpdateNotifier: NSObject, @preconcurrency UNUserNotificationCenterDelegate {
    static let identifier = "com.pymodel.verdict.update-available"

    var onOpen: () -> Void = {}
    private let center: UNUserNotificationCenter
    private let logger = Logger(subsystem: "com.pymodel.verdict", category: "updates")

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
        super.init()
        center.delegate = self
    }

    func announce(version: String) {
        Task {
            do {
                guard try await center.requestAuthorization(options: [.alert]) else { return }
                let content = UNMutableNotificationContent()
                content.title = "Verdict \(version) is available"
                content.body = "Click to see what's new and install it."
                try await center.add(UNNotificationRequest(identifier: Self.identifier, content: content, trigger: nil))
            } catch {
                logger.error("Could not post the update notification: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func withdraw() {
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
