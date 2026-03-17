import AppKit
import Foundation
import UserNotifications

/// Manages macOS permission states for JarvisOS.
@MainActor
final class PermissionService: ObservableObject {
    static let shared = PermissionService()

    enum PermissionState: String {
        case granted, denied, notDetermined, restricted
    }

    @Published private(set) var accessibilityGranted: Bool = false
    @Published private(set) var notificationsState: PermissionState = .notDetermined
    @Published private(set) var screenRecordingGranted: Bool = false

    private init() {
        refreshAll()
    }

    // MARK: - Refresh

    func refreshAll() {
        checkAccessibility()
        checkScreenRecording()
        Task { await checkNotifications() }
    }

    // MARK: - Accessibility

    func checkAccessibility() {
        accessibilityGranted = AXIsProcessTrusted()
    }

    /// Prompt the user to grant Accessibility permission.
    /// Opens System Settings to the correct pane.
    func requestAccessibility() {
        let promptKey = "AXTrustedCheckOptionPrompt" as CFString
        let options = [promptKey: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        // Re-check after a delay (user may grant in System Settings)
        Task {
            try? await Task.sleep(for: .seconds(2))
            checkAccessibility()
        }
    }

    // MARK: - Notifications

    /// Safe accessor — returns nil when running outside a real app bundle (e.g. `swift run`).
    private static var notificationCenter: UNUserNotificationCenter? {
        guard Bundle.main.bundleIdentifier != nil else { return nil }
        return UNUserNotificationCenter.current()
    }

    func checkNotifications() async {
        guard let center = Self.notificationCenter else {
            notificationsState = .notDetermined
            return
        }
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional:
            notificationsState = .granted
        case .denied:
            notificationsState = .denied
        case .notDetermined:
            notificationsState = .notDetermined
        case .ephemeral:
            notificationsState = .granted
        @unknown default:
            notificationsState = .notDetermined
        }
    }

    func requestNotifications() async -> Bool {
        guard let center = Self.notificationCenter else { return false }
        do {
            let granted = try await center
                .requestAuthorization(options: [.alert, .sound, .badge])
            notificationsState = granted ? .granted : .denied
            return granted
        } catch {
            notificationsState = .denied
            return false
        }
    }

    // MARK: - Screen Recording

    func checkScreenRecording() {
        // On macOS 15+, CGWindowListCreateImage is deprecated. Use a simple
        // heuristic: attempt to get the window list. If screen recording is
        // denied, the list will be empty or nil.
        if let windowList = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] {
            // If we can see windows belonging to other apps, permission is granted.
            let otherAppWindows = windowList.filter {
                ($0[kCGWindowOwnerPID as String] as? Int32) != ProcessInfo.processInfo.processIdentifier
            }
            screenRecordingGranted = !otherAppWindows.isEmpty
        } else {
            screenRecordingGranted = false
        }
    }

    /// Opens System Settings to the Screen Recording pane.
    func requestScreenRecording() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
        Task {
            try? await Task.sleep(for: .seconds(2))
            checkScreenRecording()
        }
    }

    // MARK: - Open System Settings

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func openNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
            NSWorkspace.shared.open(url)
        }
    }
}
