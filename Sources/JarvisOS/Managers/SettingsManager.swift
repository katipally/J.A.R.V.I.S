import Combine
import Foundation

/// Single source of truth for active provider, model, and related configuration.
/// Uses the new simplified /settings endpoint (GET + PUT).
@MainActor
final class SettingsManager: ObservableObject {
    static let shared = SettingsManager()

    // MARK: - Provider / model state

    @Published var activeProvider: String = "ollama"
    @Published var activeModel: String = ""
    @Published var ollamaBaseUrl: String = "http://localhost:11434"
    @Published var apiKey: String = ""

    @Published var temperature: Double = 0.7
    @Published var reasoningEffort: String = "medium"

    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    @Published var backendUnavailable: Bool = false

    private var lastNetworkFailureAt: Date?

    // MARK: - Computed

    var isReasoningModel: Bool {
        let m = activeModel.lowercased()
        return m.hasPrefix("o1") || m.hasPrefix("o3") || m.hasPrefix("o4") || m.contains("thinking")
    }

    private init() {}

    // MARK: - Bootstrap

    /// Load settings from backend.
    func refresh() async {
        guard shouldAttemptNetworkCall() else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            let appSettings = try await BackendService.shared.getSettings()
            if let provider = appSettings.modelProvider, !provider.isEmpty {
                activeProvider = provider
            }
            if let model = appSettings.modelName, !model.isEmpty {
                activeModel = model
            }
            if let url = appSettings.ollamaUrl, !url.isEmpty {
                ollamaBaseUrl = url
            }
            persistLocally()
            markNetworkSuccess()
        } catch {
            markNetworkFailure(error)
        }
    }

    // MARK: - Persistence

    func saveCurrentSettings() async {
        guard shouldAttemptNetworkCall() else { return }
        isLoading = true
        defer { isLoading = false }
        errorMessage = nil

        do {
            try await BackendService.shared.updateSettings(
                provider: activeProvider,
                model: activeModel,
                apiKey: apiKey.isEmpty ? nil : apiKey,
                ollamaUrl: activeProvider == "ollama" ? ollamaBaseUrl : nil
            )
            persistLocally()
            markNetworkSuccess()
        } catch {
            markNetworkFailure(error)
        }
    }

    func selectModel(_ modelId: String) async {
        activeModel = modelId
        persistLocally()
        await saveCurrentSettings()
    }

    func selectProvider(_ provider: String) async {
        activeProvider = provider
        persistLocally()
        await saveCurrentSettings()
    }

    // MARK: - Network failure backoff

    func resetBackoffState() {
        lastNetworkFailureAt = nil
        backendUnavailable = false
        errorMessage = nil
    }

    private func shouldAttemptNetworkCall() -> Bool {
        if backendUnavailable {
            guard let failedAt = lastNetworkFailureAt else { return true }
            return Date().timeIntervalSince(failedAt) >= 10.0
        }
        guard let failedAt = lastNetworkFailureAt else { return true }
        return Date().timeIntervalSince(failedAt) >= 3.0
    }

    private func markNetworkSuccess() {
        lastNetworkFailureAt = nil
        backendUnavailable = false
    }

    private func markNetworkFailure(_ error: Error) {
        lastNetworkFailureAt = Date()
        backendUnavailable = true
        errorMessage = error.localizedDescription
    }

    // MARK: - Local UserDefaults persistence

    private static let providerKey = "jarvis.settings.activeProvider"
    private static let modelKey = "jarvis.settings.activeModel"
    private static let tempKey = "jarvis.settings.temperature"
    private static let reasoningKey = "jarvis.settings.reasoningEffort"

    func persistLocally() {
        UserDefaults.standard.set(activeProvider, forKey: Self.providerKey)
        UserDefaults.standard.set(activeModel, forKey: Self.modelKey)
        UserDefaults.standard.set(temperature, forKey: Self.tempKey)
        UserDefaults.standard.set(reasoningEffort, forKey: Self.reasoningKey)
    }

    func restoreFromLocal() {
        if let p = UserDefaults.standard.string(forKey: Self.providerKey), !p.isEmpty {
            activeProvider = p
        }
        if let m = UserDefaults.standard.string(forKey: Self.modelKey), !m.isEmpty {
            activeModel = m
        }
        let t = UserDefaults.standard.double(forKey: Self.tempKey)
        if t > 0 { temperature = t }
        if let r = UserDefaults.standard.string(forKey: Self.reasoningKey), !r.isEmpty {
            reasoningEffort = r
        }
    }
}
