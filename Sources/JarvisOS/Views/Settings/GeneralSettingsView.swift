import SwiftUI

/// General application settings: default model, hotkey, theme, auto-extract memories.
struct GeneralSettingsView: View {
    @ObservedObject var backendManager: BackendManager
    @ObservedObject private var settings = SettingsManager.shared
    @ObservedObject private var feedbackService = FeedbackService.shared

    @AppStorage("jarvis.settings.autoExtractMemories") private var autoExtractMemories = true
    @AppStorage("jarvis.settings.launchAtLogin") private var launchAtLogin = false
    @AppStorage("jarvis.settings.autoStartBackend") private var autoStartBackend = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header
                VStack(alignment: .leading, spacing: JarvisSpacing.xxs) {
                    Text("General")
                        .font(JarvisTypography.title)
                        .foregroundStyle(JarvisColors.textPrimary)
                    Text("Core application preferences.")
                        .font(JarvisTypography.caption)
                        .foregroundStyle(JarvisColors.textTertiary)
                }

                // Backend control
                BackendControlCard(backendManager: backendManager, autoStartBackend: $autoStartBackend)

                // Active model summary
                SettingsCard {
                    VStack(alignment: .leading, spacing: JarvisSpacing.md) {
                        Text("Default Model")
                            .font(JarvisTypography.headline)
                            .foregroundStyle(JarvisColors.textPrimary)

                        TextField("Model name", text: $settings.activeModel)
                            .textFieldStyle(.plain)
                            .padding(8)
                            .background(
                                JarvisColors.separator,
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(JarvisColors.border, lineWidth: 0.5)
                            )
                            .onChange(of: settings.activeModel) { _, _ in
                                settings.persistLocally()
                                Task { await settings.saveCurrentSettings() }
                            }
                    }
                }

                // Hotkey
                SettingsCard {
                    VStack(alignment: .leading, spacing: JarvisSpacing.sm) {
                        Text("Global Hotkey")
                            .font(JarvisTypography.headline)
                            .foregroundStyle(JarvisColors.textPrimary)

                        HStack {
                            Text("Toggle JarvisOS")
                                .font(JarvisTypography.body)
                                .foregroundStyle(JarvisColors.textSecondary)
                            Spacer()
                            Text("⌥ Space")
                                .font(JarvisTypography.toolName)
                                .foregroundStyle(JarvisColors.textPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, JarvisSpacing.xxs)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(JarvisColors.surface)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .strokeBorder(JarvisColors.border, lineWidth: 0.5)
                                        )
                                )
                        }

                        Text("Hotkey customisation coming in a future update.")
                            .font(JarvisTypography.timestamp)
                            .foregroundStyle(JarvisColors.textTertiary)
                    }
                }

                // Behaviour toggles
                SettingsCard {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Behaviour")
                            .font(JarvisTypography.headline)
                            .foregroundStyle(JarvisColors.textPrimary)

                        Toggle(isOn: $autoExtractMemories) {
                            VStack(alignment: .leading, spacing: JarvisSpacing.xxxs) {
                                Text("Auto-extract Memories")
                                    .font(JarvisTypography.body)
                                    .foregroundStyle(JarvisColors.textPrimary)
                                Text("Automatically save important facts from conversations.")
                                    .font(JarvisTypography.timestamp)
                                    .foregroundStyle(JarvisColors.textTertiary)
                            }
                        }
                        .toggleStyle(.switch)
                        .tint(JarvisColors.accent)

                        Divider().opacity(0.1)

                        Toggle(isOn: $launchAtLogin) {
                            VStack(alignment: .leading, spacing: JarvisSpacing.xxxs) {
                                Text("Launch at Login")
                                    .font(JarvisTypography.body)
                                    .foregroundStyle(JarvisColors.textPrimary)
                                Text("Start JarvisOS when you log in.")
                                    .font(JarvisTypography.timestamp)
                                    .foregroundStyle(JarvisColors.textTertiary)
                            }
                        }
                        .toggleStyle(.switch)
                        .tint(JarvisColors.accent)

                        Divider().opacity(0.1)

                        Toggle("Sound Effects", isOn: $feedbackService.soundsEnabled)
                            .font(JarvisTypography.body)
                            .foregroundStyle(JarvisColors.textPrimary)
                            .toggleStyle(.switch)
                            .tint(JarvisColors.accent)

                        Toggle("Haptic Feedback", isOn: $feedbackService.hapticsEnabled)
                            .font(JarvisTypography.body)
                            .foregroundStyle(JarvisColors.textPrimary)
                            .toggleStyle(.switch)
                            .tint(JarvisColors.accent)

                        Toggle("Notifications", isOn: $feedbackService.notificationsEnabled)
                            .font(JarvisTypography.body)
                            .foregroundStyle(JarvisColors.textPrimary)
                            .toggleStyle(.switch)
                            .tint(JarvisColors.accent)
                    }
                }

                // Theme
                SettingsCard {
                    HStack {
                        VStack(alignment: .leading, spacing: JarvisSpacing.xxxs) {
                            Text("Theme")
                                .font(JarvisTypography.headline)
                                .foregroundStyle(JarvisColors.textPrimary)
                            Text("JarvisOS currently uses a dark theme.")
                                .font(JarvisTypography.timestamp)
                                .foregroundStyle(JarvisColors.textTertiary)
                        }
                        Spacer()
                        HStack(spacing: 5) {
                            Image(systemName: "moon.fill")
                                .font(JarvisTypography.footnote)
                            Text("Dark")
                                .font(JarvisTypography.caption)
                        }
                        .foregroundStyle(JarvisColors.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(JarvisColors.surface))
                    }
                }

                // Re-run Onboarding
                SettingsCard {
                    HStack {
                        VStack(alignment: .leading, spacing: JarvisSpacing.xxxs) {
                            Text("Setup Wizard")
                                .font(JarvisTypography.headline)
                                .foregroundStyle(JarvisColors.textPrimary)
                            Text("Re-run the onboarding to reconfigure Ollama, models, and permissions.")
                                .font(JarvisTypography.timestamp)
                                .foregroundStyle(JarvisColors.textTertiary)
                        }
                        Spacer()
                        Button {
                            UserDefaults.standard.set(false, forKey: "jarvis.onboardingComplete")
                            NotificationCenter.default.post(name: .init("jarvis.showOnboarding"), object: nil)
                        } label: {
                            HStack(spacing: JarvisSpacing.xxs) {
                                Image(systemName: "arrow.counterclockwise")
                                    .font(JarvisTypography.footnote)
                                Text("Re-run")
                                    .font(JarvisTypography.caption)
                            }
                            .foregroundStyle(JarvisColors.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(JarvisColors.accent.opacity(0.15))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(JarvisSpacing.xl)
        }
    }
}

// MARK: - Backend Control Card

private struct BackendControlCard: View {
    @ObservedObject var backendManager: BackendManager
    @Binding var autoStartBackend: Bool

    var body: some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Backend Server")
                        .font(JarvisTypography.headline)
                        .foregroundStyle(JarvisColors.textPrimary)
                    Spacer()
                    statusBadge
                }

                // Status details
                if case .error(let msg) = backendManager.status {
                    Text(msg)
                        .font(JarvisTypography.codeSmall)
                        .foregroundStyle(JarvisColors.error.opacity(0.8))
                        .lineLimit(4)
                        .textSelection(.enabled)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 6).fill(JarvisColors.error.opacity(0.08)))
                }

                // Path display
                HStack(spacing: JarvisSpacing.xs) {
                    Image(systemName: "folder")
                        .font(JarvisTypography.smallCaption)
                        .foregroundStyle(JarvisColors.textTertiary)
                    Text(backendManager.resolvedPath)
                        .font(JarvisTypography.codeSmall)
                        .foregroundStyle(JarvisColors.textTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }

                Divider().opacity(0.1)

                // Controls
                HStack(spacing: 10) {
                    controlButton(
                        title: "Start",
                        icon: "play.fill",
                        color: .green,
                        disabled: backendManager.status == .starting || backendManager.status == .running
                    ) {
                        backendManager.start()
                    }

                    controlButton(
                        title: "Stop",
                        icon: "stop.fill",
                        color: .red,
                        disabled: backendManager.status == .stopped
                    ) {
                        backendManager.stop()
                    }

                    controlButton(
                        title: "Restart",
                        icon: "arrow.clockwise",
                        color: .orange,
                        disabled: backendManager.status == .stopped
                    ) {
                        backendManager.restart()
                    }

                    Spacer()
                }

                Divider().opacity(0.1)

                Toggle(isOn: $autoStartBackend) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Auto-start Backend")
                            .font(JarvisTypography.body)
                            .foregroundStyle(JarvisColors.textPrimary)
                        Text("Automatically start the backend when JarvisOS launches.")
                            .font(JarvisTypography.timestamp)
                            .foregroundStyle(JarvisColors.textTertiary)
                    }
                }
                .toggleStyle(.switch)
                .tint(JarvisColors.accent)
            }
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        let (color, text, pulse): (Color, String, Bool) = {
            switch backendManager.status {
            case .stopped: return (JarvisColors.textTertiary, "Stopped", false)
            case .starting: return (JarvisColors.warning, "Starting…", true)
            case .running: return (JarvisColors.success, "Running", false)
            case .error: return (JarvisColors.error, "Error", false)
            }
        }()

        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
                .opacity(pulse ? 0.6 : 1)
                .animation(pulse ? JarvisAnimation.pulseFast : .none, value: pulse)
            Text(text)
                .font(JarvisTypography.footnoteMedium)
                .foregroundStyle(color.opacity(0.9))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(color.opacity(0.1)))
    }

    private func controlButton(title: String, icon: String, color: Color, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(JarvisTypography.micro)
                Text(title)
                    .font(JarvisTypography.footnoteMedium)
            }
            .foregroundStyle(disabled ? JarvisColors.textTertiary.opacity(0.6) : color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(disabled ? JarvisColors.separator : color.opacity(0.1))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(disabled ? JarvisColors.separator : color.opacity(0.2), lineWidth: 0.5)
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}
