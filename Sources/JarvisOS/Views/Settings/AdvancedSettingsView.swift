import SwiftUI

/// Advanced settings: backend URL, log level, debug mode, reset.
struct AdvancedSettingsView: View {
    @ObservedObject private var settings = SettingsManager.shared

    @AppStorage("jarvis.settings.logLevel") private var logLevel = "info"
    @AppStorage("jarvis.settings.debugMode") private var debugMode = false

    @State private var ollamaBaseUrl: String = ""
    @State private var showResetConfirmation = false

    private let logLevels = ["debug", "info", "warning", "error"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header
                VStack(alignment: .leading, spacing: 4) {
                    Text("Advanced")
                        .font(JarvisTypography.sectionHeader)
                        .foregroundStyle(JarvisColors.textPrimary)
                    Text("Low-level configuration. Change with care.")
                        .font(JarvisTypography.caption)
                        .foregroundStyle(JarvisColors.textTertiary)
                }

                // Backend connection
                SettingsCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Ollama Base URL")
                            .font(JarvisTypography.subheadlineMedium)
                            .foregroundStyle(JarvisColors.textPrimary)

                        TextField("http://localhost:11434", text: $ollamaBaseUrl)
                            .textFieldStyle(.plain)
                            .padding(8)
                            .background(
                                JarvisColors.border,
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(JarvisColors.border, lineWidth: 0.5)
                            )

                        HStack {
                            Button("Apply") {
                                settings.ollamaBaseUrl = ollamaBaseUrl
                                settings.persistLocally()
                                Task { await settings.saveCurrentSettings() }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(ollamaBaseUrl == settings.ollamaBaseUrl)
                        }
                    }
                }

                // Database location
                SettingsCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Database Location")
                            .font(JarvisTypography.subheadlineMedium)
                            .foregroundStyle(JarvisColors.textPrimary)

                        let dbPath = BackendConfig.baseURL.absoluteString
                        Text("Backend API: \(dbPath)")
                            .font(JarvisTypography.codeFootnote)
                            .foregroundStyle(JarvisColors.textSecondary)
                            .textSelection(.enabled)

                        Text("Data is stored by the backend service.")
                            .font(JarvisTypography.smallCaption)
                            .foregroundStyle(JarvisColors.textTertiary)
                    }
                }

                // Log level
                SettingsCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Log Level")
                            .font(JarvisTypography.subheadlineMedium)
                            .foregroundStyle(JarvisColors.textPrimary)

                        Picker("Log Level", selection: $logLevel) {
                            ForEach(logLevels, id: \.self) { level in
                                Text(level.capitalized).tag(level)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()

                        Text("Controls the verbosity of backend logging.")
                            .font(JarvisTypography.smallCaption)
                            .foregroundStyle(JarvisColors.textTertiary)
                    }
                }

                // Debug mode
                SettingsCard {
                    Toggle(isOn: $debugMode) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Debug Mode")
                                .font(JarvisTypography.subheadlineMedium)
                                .foregroundStyle(JarvisColors.textPrimary)
                            Text("Show extra diagnostic information in the UI.")
                                .font(JarvisTypography.smallCaption)
                                .foregroundStyle(JarvisColors.textTertiary)
                        }
                    }
                    .toggleStyle(.switch)
                    .tint(JarvisColors.warning)
                }

                // Reset
                SettingsCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Reset")
                            .font(JarvisTypography.subheadlineMedium)
                            .foregroundStyle(JarvisColors.textPrimary)

                        Text("Reset all local settings to their defaults. Provider configurations stored on the backend are not affected.")
                            .font(JarvisTypography.footnote)
                            .foregroundStyle(JarvisColors.textTertiary)

                        Button(role: .destructive) {
                            showResetConfirmation = true
                        } label: {
                            Label("Reset All Settings", systemImage: "arrow.counterclockwise")
                                .font(JarvisTypography.caption)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
            .padding(24)
        }
        .onAppear {
            ollamaBaseUrl = settings.ollamaBaseUrl
        }
        .alert("Reset All Settings?", isPresented: $showResetConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Reset", role: .destructive) {
                resetAllSettings()
            }
        } message: {
            Text("This will restore all local preferences to their defaults. This cannot be undone.")
        }
    }

    private func resetAllSettings() {
        let domain = Bundle.main.bundleIdentifier ?? "com.jarvis.JarvisOS"
        UserDefaults.standard.removePersistentDomain(forName: domain)
        UserDefaults.standard.synchronize()

        // Reset observable properties
        logLevel = "info"
        debugMode = false
        ollamaBaseUrl = "http://localhost:11434"
        settings.ollamaBaseUrl = "http://localhost:11434"
        settings.temperature = 0.7
        settings.reasoningEffort = "medium"
        settings.persistLocally()
    }
}
