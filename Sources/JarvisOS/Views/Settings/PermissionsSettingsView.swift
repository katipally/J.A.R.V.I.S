import SwiftUI

/// Displays macOS permission statuses and lets the user open System Settings.
struct PermissionsSettingsView: View {
    @ObservedObject private var permissions = PermissionService.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header
                VStack(alignment: .leading, spacing: 4) {
                    Text("Permissions")
                        .font(JarvisTypography.sectionHeader)
                        .foregroundStyle(JarvisColors.textPrimary)
                    Text("JarvisOS requires certain macOS permissions to function fully.")
                        .font(JarvisTypography.caption)
                        .foregroundStyle(JarvisColors.textTertiary)
                }

                // Accessibility
                PermissionRow(
                    title: "Accessibility",
                    description: "Required for global hotkey and UI automation.",
                    icon: "hand.raised.fill",
                    iconColor: .blue,
                    granted: permissions.accessibilityGranted,
                    action: {
                        if permissions.accessibilityGranted {
                            permissions.openAccessibilitySettings()
                        } else {
                            permissions.requestAccessibility()
                        }
                    }
                )

                // Notifications
                PermissionRow(
                    title: "Notifications",
                    description: "Allows Jarvis to show alerts and updates.",
                    icon: "bell.badge.fill",
                    iconColor: .orange,
                    granted: permissions.notificationsState == .granted,
                    action: {
                        if permissions.notificationsState == .granted {
                            permissions.openNotificationSettings()
                        } else {
                            Task { _ = await permissions.requestNotifications() }
                        }
                    }
                )

                // Screen Recording
                PermissionRow(
                    title: "Screen Recording",
                    description: "Needed for vision features and screenshot analysis.",
                    icon: "rectangle.dashed.badge.record",
                    iconColor: .red,
                    granted: permissions.screenRecordingGranted,
                    action: {
                        permissions.requestScreenRecording()
                    }
                )

                // Refresh button
                HStack {
                    Spacer()
                    Button {
                        permissions.refreshAll()
                    } label: {
                        Label("Refresh Status", systemImage: "arrow.clockwise")
                            .font(JarvisTypography.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(24)
        }
    }
}

// MARK: - Permission row

private struct PermissionRow: View {
    let title: String
    let description: String
    let icon: String
    let iconColor: Color
    let granted: Bool
    let action: () -> Void

    var body: some View {
        SettingsCard {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(JarvisTypography.sectionHeader)
                    .foregroundStyle(iconColor)
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(JarvisTypography.subheadlineMedium)
                        .foregroundStyle(JarvisColors.textPrimary)
                    Text(description)
                        .font(JarvisTypography.footnote)
                        .foregroundStyle(JarvisColors.textTertiary)
                }

                Spacer()

                VStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(granted ? .green : .red)
                            .frame(width: 7, height: 7)
                        Text(granted ? "Granted" : "Not Granted")
                            .font(JarvisTypography.captionMedium)
                            .foregroundStyle(granted ? .green : JarvisColors.error.opacity(0.8))
                    }

                    Button(granted ? "Open Settings" : "Grant") {
                        action()
                    }
                    .font(JarvisTypography.smallCaption)
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
        }
    }
}
