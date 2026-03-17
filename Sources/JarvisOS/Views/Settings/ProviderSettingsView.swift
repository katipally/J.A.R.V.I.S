import SwiftUI

/// Provider configuration: provider selection, model name, API key, and Ollama URL.
struct ProviderSettingsView: View {
    @ObservedObject private var settings = SettingsManager.shared

    @State private var isSaving = false
    @State private var showSaveConfirmation = false
    @State private var availableModels: [BackendService.ModelInfo] = []
    @State private var isLoadingModels = false
    @State private var modelSearchText = ""
    @State private var showModelSuggestions = false

    private let providers = ["ollama", "openai", "anthropic", "google"]

    private var providerIcon: String {
        switch settings.activeProvider {
        case "openai": return "brain"
        case "anthropic": return "ant"
        case "google": return "globe"
        default: return "server.rack"
        }
    }

    private var providerColor: Color {
        switch settings.activeProvider {
        case "openai": return JarvisColors.success
        case "anthropic": return .orange
        case "google": return .blue
        default: return JarvisColors.warning
        }
    }

    private var filteredModels: [BackendService.ModelInfo] {
        guard !modelSearchText.isEmpty else { return availableModels }
        let query = modelSearchText.lowercased()
        return availableModels.filter { $0.id.lowercased().contains(query) || $0.name.lowercased().contains(query) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // ── Header ──────────────────────────────────────
                VStack(alignment: .leading, spacing: 4) {
                    Text("Model Providers")
                        .font(JarvisTypography.sectionHeader)
                        .foregroundStyle(JarvisColors.textPrimary)
                    Text("Configure your AI provider and model.")
                        .font(JarvisTypography.caption)
                        .foregroundStyle(JarvisColors.textTertiary)
                }

                // ── Active model summary ────────────────────────
                if !settings.activeModel.isEmpty {
                    SettingsCard {
                        HStack(spacing: 10) {
                            Image(systemName: providerIcon)
                                .foregroundStyle(providerColor)
                                .frame(width: 18)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Active Model")
                                    .font(JarvisTypography.footnoteMedium)
                                    .foregroundStyle(JarvisColors.textSecondary)
                                Text(settings.activeModel)
                                    .font(JarvisTypography.bodyLargeMedium)
                                    .foregroundStyle(JarvisColors.textPrimary)
                            }

                            Spacer()

                            HStack(spacing: 5) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(JarvisTypography.footnote)
                                Text(settings.activeProvider.capitalized)
                                    .font(JarvisTypography.footnoteMedium)
                            }
                            .foregroundStyle(JarvisColors.success)
                            .padding(.horizontal, JarvisSpacing.sm)
                            .padding(.vertical, JarvisSpacing.xxs)
                            .background(Capsule().fill(JarvisColors.success.opacity(0.12)))
                        }
                    }
                }

                // ── Provider picker ─────────────────────────────
                SettingsCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Provider")
                            .font(JarvisTypography.subheadlineMedium)
                            .foregroundStyle(JarvisColors.textPrimary)

                        Picker("Provider", selection: $settings.activeProvider) {
                            ForEach(providers, id: \.self) { provider in
                                Text(provider.capitalized).tag(provider)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .onChange(of: settings.activeProvider) { _, _ in
                            Task { await loadModels() }
                        }
                    }
                }

                // ── Model picker (autocomplete) ─────────────────
                SettingsCard {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Model")
                                .font(JarvisTypography.subheadlineMedium)
                                .foregroundStyle(JarvisColors.textPrimary)
                            Spacer()
                            if isLoadingModels {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Button {
                                    Task { await loadModels() }
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 12))
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(JarvisColors.textTertiary)
                            }
                        }

                        ZStack(alignment: .topLeading) {
                            TextField("Type to search models…", text: $modelSearchText)
                                .textFieldStyle(.plain)
                                .padding(JarvisSpacing.sm)
                                .background(JarvisColors.separator, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(JarvisColors.border, lineWidth: 0.5))
                                .onSubmit {
                                    if let first = filteredModels.first {
                                        selectModel(first.id)
                                    } else if !modelSearchText.isEmpty {
                                        selectModel(modelSearchText)
                                    }
                                }
                                .onChange(of: modelSearchText) { _, newValue in
                                    showModelSuggestions = !newValue.isEmpty && !filteredModels.isEmpty
                                }
                        }

                        // Suggestions dropdown
                        if showModelSuggestions {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 0) {
                                    ForEach(filteredModels.prefix(15)) { model in
                                        Button {
                                            selectModel(model.id)
                                        } label: {
                                            HStack {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(model.id)
                                                        .font(JarvisTypography.footnoteMedium)
                                                        .foregroundStyle(JarvisColors.textPrimary)
                                                    if let size = model.parameterSize {
                                                        Text(size)
                                                            .font(JarvisTypography.smallCaption)
                                                            .foregroundStyle(JarvisColors.textTertiary)
                                                    }
                                                }
                                                Spacer()
                                                if let gb = model.sizeGb {
                                                    Text("\(gb, specifier: "%.1f") GB")
                                                        .font(JarvisTypography.smallCaption)
                                                        .foregroundStyle(JarvisColors.textTertiary)
                                                }
                                            }
                                            .padding(.horizontal, JarvisSpacing.sm)
                                            .padding(.vertical, JarvisSpacing.xs)
                                        }
                                        .buttonStyle(.plain)
                                        Divider()
                                    }
                                }
                            }
                            .frame(maxHeight: 200)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(JarvisColors.surface)
                                    .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(JarvisColors.border, lineWidth: 0.5)
                            )
                        }

                        if !availableModels.isEmpty {
                            Text("\(availableModels.count) models available")
                                .font(JarvisTypography.smallCaption)
                                .foregroundStyle(JarvisColors.textTertiary)
                        } else if !isLoadingModels {
                            Text("Enter the model identifier or refresh to load available models.")
                                .font(JarvisTypography.smallCaption)
                                .foregroundStyle(JarvisColors.textTertiary)
                        }
                    }
                }

                // ── API Key (non-ollama providers) ──────────────
                if settings.activeProvider != "ollama" {
                    SettingsCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Label {
                                Text("API Key")
                                    .font(JarvisTypography.subheadlineMedium)
                            } icon: {
                                Image(systemName: "key.fill")
                                    .foregroundStyle(providerColor)
                            }

                            SecureField("API Key", text: $settings.apiKey)
                                .textFieldStyle(.plain)
                                .padding(JarvisSpacing.sm)
                                .background(JarvisColors.separator, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(JarvisColors.border, lineWidth: 0.5))

                            if !settings.apiKey.isEmpty {
                                HStack(spacing: 4) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(JarvisTypography.smallCaption)
                                        .foregroundStyle(JarvisColors.success)
                                    Text("Key provided")
                                        .font(JarvisTypography.footnote)
                                        .foregroundStyle(JarvisColors.textSecondary)
                                }
                            }
                        }
                    }
                }

                // ── Ollama URL ──────────────────────────────────
                if settings.activeProvider == "ollama" {
                    SettingsCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Label {
                                Text("Ollama Base URL")
                                    .font(JarvisTypography.subheadlineMedium)
                            } icon: {
                                Image(systemName: "server.rack")
                                    .foregroundStyle(JarvisColors.warning)
                            }

                            TextField("http://localhost:11434", text: $settings.ollamaBaseUrl)
                                .textFieldStyle(.plain)
                                .padding(JarvisSpacing.sm)
                                .background(JarvisColors.separator, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(JarvisColors.border, lineWidth: 0.5))
                        }
                    }
                }

                // ── Model config (temperature / reasoning) ──────
                modelConfigCard

                // ── Save button ─────────────────────────────────
                HStack {
                    Button {
                        Task { await saveSettings() }
                    } label: {
                        HStack(spacing: 6) {
                            if isSaving {
                                ProgressView()
                                    .controlSize(.small)
                            }
                            Text("Save Settings")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)
                    .disabled(settings.activeModel.isEmpty || isSaving)

                    if showSaveConfirmation {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(JarvisColors.success)
                            Text("Saved")
                                .font(JarvisTypography.footnoteMedium)
                                .foregroundStyle(JarvisColors.success)
                        }
                        .transition(.opacity.combined(with: .move(edge: .leading)))
                    }
                }

                // ── Error ───────────────────────────────────────
                if let errorMessage = settings.errorMessage {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(JarvisTypography.footnote)
                            .foregroundStyle(JarvisColors.error)
                        Text(errorMessage)
                            .font(JarvisTypography.footnote)
                            .foregroundStyle(JarvisColors.error.opacity(0.8))
                    }
                }

                if settings.backendUnavailable {
                    HStack(spacing: 6) {
                        Image(systemName: "wifi.slash")
                            .font(JarvisTypography.footnote)
                            .foregroundStyle(JarvisColors.error.opacity(0.75))
                        Text("Backend is unreachable. Check that the backend is running in General settings.")
                            .font(JarvisTypography.footnote)
                            .foregroundStyle(JarvisColors.error.opacity(0.75))
                    }
                }
            }
            .padding(JarvisSpacing.xl)
        }
        .task {
            await settings.refresh()
            modelSearchText = settings.activeModel
            await loadModels()
        }
    }

    // MARK: - Model Config Card (Temperature / Reasoning)

    private var modelConfigCard: some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Model Configuration")
                    .font(JarvisTypography.subheadlineMedium)
                    .foregroundStyle(JarvisColors.textPrimary)

                if settings.isReasoningModel {
                    HStack {
                        Text("Reasoning Effort")
                            .font(JarvisTypography.footnoteMedium)
                            .foregroundStyle(JarvisColors.textSecondary)
                        Spacer()
                        Picker("", selection: $settings.reasoningEffort) {
                            Text("Low").tag("low")
                            Text("Medium").tag("medium")
                            Text("High").tag("high")
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 200)
                        .labelsHidden()
                    }

                    Text("Reasoning models ignore temperature. Adjust effort level instead.")
                        .font(JarvisTypography.smallCaption)
                        .foregroundStyle(JarvisColors.textTertiary)
                } else {
                    HStack {
                        Text("Temperature")
                            .font(JarvisTypography.footnoteMedium)
                            .foregroundStyle(JarvisColors.textSecondary)
                        Spacer()
                        Text(String(format: "%.1f", settings.temperature))
                            .font(JarvisTypography.toolName)
                            .foregroundStyle(JarvisColors.textSecondary)
                    }

                    Slider(value: $settings.temperature, in: 0...2, step: 0.1)
                        .tint(JarvisColors.accent)

                    Text("Lower = more deterministic. Higher = more creative.")
                        .font(JarvisTypography.smallCaption)
                        .foregroundStyle(JarvisColors.textTertiary)
                }
            }
        }
    }

    // MARK: - Actions

    private func loadModels() async {
        isLoadingModels = true
        defer { isLoadingModels = false }

        do {
            availableModels = try await BackendService.shared.fetchModels(provider: settings.activeProvider)
        } catch {
            availableModels = []
            #if DEBUG
            print("[Settings] Failed to load models: \(error)")
            #endif
        }
    }

    private func selectModel(_ modelId: String) {
        settings.activeModel = modelId
        modelSearchText = modelId
        showModelSuggestions = false
    }

    private func saveSettings() async {
        isSaving = true
        defer { isSaving = false }

        settings.persistLocally()
        await settings.saveCurrentSettings()

        withAnimation(JarvisAnimation.standard) {
            showSaveConfirmation = true
        }
        try? await Task.sleep(for: .seconds(2))
        withAnimation(JarvisAnimation.standard) {
            showSaveConfirmation = false
        }
    }
}

// MARK: - Reusable settings card (shared across settings views)

struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(JarvisSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(JarvisColors.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(JarvisColors.border, lineWidth: 0.5)
                    )
            )
    }
}
