import Foundation
import UserNotifications

/// Manages macOS system notifications for background events.
final class NotificationService: NSObject, @unchecked Sendable {
    static let shared = NotificationService()

    private override init() {
        super.init()
    }

    func requestPermission() {
        Task { @MainActor in
            _ = await PermissionService.shared.requestNotifications()
        }
    }

    /// Safe accessor — returns nil outside a real app bundle (e.g. `swift run`).
    private static var notificationCenter: UNUserNotificationCenter? {
        guard Bundle.main.bundleIdentifier != nil else { return nil }
        return UNUserNotificationCenter.current()
    }

    func notifyBackgroundChatCompleted(title: String) {
        Task { @MainActor in
            guard PermissionService.shared.notificationsState == .granted else { return }

            let content = UNMutableNotificationContent()
            content.title = "Jarvis"
            content.body = "Finished: \(title)"
            content.sound = .default

            let request = UNNotificationRequest(
                identifier: UUID().uuidString,
                content: content,
                trigger: nil
            )
            do {
                try await Self.notificationCenter?.add(request)
            } catch {
                // Silently ignore — no console spam
            }
        }
    }
}
