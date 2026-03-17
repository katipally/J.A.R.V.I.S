import AppKit
import SwiftUI
import UserNotifications

// MARK: - Feedback Event

enum FeedbackEvent: Sendable {
    case messageSent
    case toolComplete
    case responseComplete
    case error
    case hitlRequest
    case operationStopped
}

// MARK: - FeedbackService

/// Centralized feedback service for haptics, sound effects, and system notifications.
///
/// Coordinates three feedback channels (haptic, audio, notification) so callers can
/// simply `trigger(_:isNotchExpanded:detail:)` without worrying about the details.
@MainActor
final class FeedbackService: ObservableObject {
    static let shared = FeedbackService()

    // MARK: - Notification Category

    /// Category identifier used for HITL actionable notifications.
    static let hitlCategoryIdentifier = "JARVIS_HITL_REQUEST"
    static let hitlApproveActionIdentifier = "HITL_APPROVE"
    static let hitlRejectActionIdentifier = "HITL_REJECT"

    // MARK: - Published Settings

    @Published var hapticsEnabled: Bool {
        didSet { UserDefaults.standard.set(hapticsEnabled, forKey: Keys.haptics) }
    }
    @Published var soundsEnabled: Bool {
        didSet { UserDefaults.standard.set(soundsEnabled, forKey: Keys.sounds) }
    }
    @Published var notificationsEnabled: Bool {
        didSet { UserDefaults.standard.set(notificationsEnabled, forKey: Keys.notifications) }
    }

    // MARK: - Rate Limiting

    /// Minimum interval between two consecutive system notifications.
    private let notificationCooldown: TimeInterval = 5.0
    private var lastNotificationDate: Date = .distantPast

    // MARK: - Init

    private init() {
        // Restore persisted preferences (default to enabled).
        self.hapticsEnabled = UserDefaults.standard.bool(forKey: Keys.haptics, default: true)
        self.soundsEnabled = UserDefaults.standard.bool(forKey: Keys.sounds, default: true)
        self.notificationsEnabled = UserDefaults.standard.bool(forKey: Keys.notifications, default: true)

        registerNotificationCategory()
        requestNotificationPermission()
    }

    // MARK: - Combined Feedback

    /// Convenience entry point that fires all appropriate feedback channels for an event.
    func trigger(_ event: FeedbackEvent, isNotchExpanded: Bool, detail: String? = nil) {
        haptic(event)
        playSound(event, isNotchExpanded: isNotchExpanded)

        if !isNotchExpanded {
            sendNotification(event, body: detail, isNotchExpanded: isNotchExpanded)
        }
    }

    // MARK: - Haptic Feedback

    func haptic(_ event: FeedbackEvent) {
        guard hapticsEnabled else { return }
        let performer = NSHapticFeedbackManager.defaultPerformer
        switch event {
        case .messageSent:
            performer.perform(.alignment, performanceTime: .default)
        case .toolComplete:
            performer.perform(.generic, performanceTime: .default)
        case .responseComplete:
            performer.perform(.generic, performanceTime: .default)
        case .error:
            performer.perform(.levelChange, performanceTime: .default)
        case .hitlRequest:
            performer.perform(.levelChange, performanceTime: .default)
        case .operationStopped:
            performer.perform(.generic, performanceTime: .default)
        }
    }

    // MARK: - Sound Effects

    /// Plays a system sound for the given event.
    ///
    /// Sounds are only played when the notch is collapsed so the user gets an
    /// audible cue about background activity. `toolComplete` intentionally has
    /// no sound because it fires too frequently during agent work.
    ///
    /// - Note: `NSSound` does not expose a per-instance volume control.  The
    ///   playback volume is governed by the system alert volume in System
    ///   Settings → Sound. There is no reliable public API to lower it
    ///   programmatically without affecting other apps.
    func playSound(_ event: FeedbackEvent, isNotchExpanded: Bool) {
        guard soundsEnabled, !isNotchExpanded else { return }

        let soundName: String? = switch event {
        case .messageSent:      "Tink"
        case .toolComplete:     nil      // too frequent — skip
        case .responseComplete: "Pop"
        case .error:            "Basso"
        case .hitlRequest:      "Purr"
        case .operationStopped: nil
        }

        guard let name = soundName, let sound = NSSound(named: NSSound.Name(name)) else { return }
        sound.play()
    }

    /// Safe accessor — returns nil outside a real app bundle (e.g. `swift run`).
    private static var notificationCenter: UNUserNotificationCenter? {
        guard Bundle.main.bundleIdentifier != nil else { return nil }
        return UNUserNotificationCenter.current()
    }

    /// Posts a `UNNotification` for the event, subject to rate limiting and
    /// the `notificationsEnabled` preference.
    ///
    /// Only certain events produce notifications — `messageSent` and
    /// `toolComplete` are intentionally silent.
    func sendNotification(
        _ event: FeedbackEvent,
        title: String? = nil,
        body: String? = nil,
        isNotchExpanded: Bool
    ) {
        guard notificationsEnabled, !isNotchExpanded else { return }

        // Rate-limit: at most one notification per cooldown interval.
        let now = Date()
        guard now.timeIntervalSince(lastNotificationDate) >= notificationCooldown else { return }

        let resolved = Self.resolveNotificationContent(event: event, title: title, body: body)
        guard let resolved else { return }

        lastNotificationDate = now

        let content = UNMutableNotificationContent()
        content.title = resolved.title
        content.body = resolved.body
        content.sound = .default

        if event == .hitlRequest {
            content.categoryIdentifier = Self.hitlCategoryIdentifier
        }

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )

        Task {
            do {
                try await Self.notificationCenter?.add(request)
            } catch {
                // Silently ignore — matches existing NotificationService pattern.
            }
        }
    }

    // MARK: - Permission & Category Registration

    private func requestNotificationPermission() {
        Task {
            _ = await PermissionService.shared.requestNotifications()
        }
    }

    /// Registers the HITL actionable notification category so the OS knows
    /// about the Approve / Reject buttons before any notification is posted.
    private func registerNotificationCategory() {
        let approveAction = UNNotificationAction(
            identifier: Self.hitlApproveActionIdentifier,
            title: "Approve",
            options: [.authenticationRequired]
        )
        let rejectAction = UNNotificationAction(
            identifier: Self.hitlRejectActionIdentifier,
            title: "Reject",
            options: [.destructive]
        )

        let hitlCategory = UNNotificationCategory(
            identifier: Self.hitlCategoryIdentifier,
            actions: [approveAction, rejectAction],
            intentIdentifiers: [],
            options: []
        )

        Self.notificationCenter?.setNotificationCategories([hitlCategory])
    }

    // MARK: - Helpers

    private struct ResolvedContent {
        let title: String
        let body: String
    }

    /// Maps a ``FeedbackEvent`` to notification title/body, returning `nil`
    /// for events that should not produce a notification.
    private static func resolveNotificationContent(
        event: FeedbackEvent,
        title: String?,
        body: String?
    ) -> ResolvedContent? {
        switch event {
        case .messageSent, .toolComplete, .operationStopped:
            return nil
        case .responseComplete:
            return ResolvedContent(
                title: title ?? "Jarvis",
                body: body ?? "Finished your request."
            )
        case .error:
            return ResolvedContent(
                title: title ?? "Something went wrong",
                body: body ?? "An error occurred while processing your request."
            )
        case .hitlRequest:
            return ResolvedContent(
                title: title ?? "Jarvis needs your approval",
                body: body ?? "A tool is waiting for your confirmation."
            )
        }
    }
}

// MARK: - UserDefaults + Bool Default Value

extension UserDefaults {
    /// Returns the Boolean for `key`, falling back to `default` when the key
    /// has never been written (i.e. `object(forKey:)` returns `nil`).
    ///
    /// The built-in `bool(forKey:)` returns `false` when the key is absent,
    /// which makes it impossible to distinguish "never set" from "set to false".
    func bool(forKey key: String, default defaultValue: Bool) -> Bool {
        object(forKey: key) != nil ? bool(forKey: key) : defaultValue
    }
}

// MARK: - UserDefaults Keys

private enum Keys {
    static let haptics      = "jarvis.feedback.hapticsEnabled"
    static let sounds       = "jarvis.feedback.soundsEnabled"
    static let notifications = "jarvis.feedback.notificationsEnabled"
}
