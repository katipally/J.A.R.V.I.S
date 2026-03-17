import SwiftUI
import ApplicationServices

/// Onboarding step identifiers.
enum OnboardingStep: Int, CaseIterable, Sendable {
    case welcome
    case ollamaCheck
    case modelSetup
    case permissions
    case ready
}

/// Dependency check result from the backend.
struct DependencyCheck: Identifiable, Sendable {
    let id = UUID()
    let name: String
    let status: CheckStatus
    let version: String?
    let message: String?
    let installHint: String?

    enum CheckStatus: String, Sendable {
        case ok
        case missing
        case error
        case unreachable
        case checking

        var icon: String {
            switch self {
            case .ok: return "checkmark.circle.fill"
            case .missing: return "xmark.circle.fill"
            case .error: return "exclamationmark.triangle.fill"
            case .unreachable: return "wifi.slash"
            case .checking: return "arrow.triangle.2.circlepath"
            }
        }

        var color: Color {
            switch self {
            case .ok: return .green
            case .missing, .error: return .red
            case .unreachable: return .orange
            case .checking: return .secondary
            }
        }
    }
}

/// The main onboarding flow shown on first launch or when dependencies are missing.
struct OnboardingView: View {
    @State private var currentStep: OnboardingStep = .welcome
    @State private var checks: [DependencyCheck] = []
    @State private var isChecking = false
    @State private var ollamaRunning = false
    @State private var availableModels: [String] = []
    @State private var selectedModel: String = ""
    @State private var isPullingModel = false
    @State private var pullProgress: Double = 0
    @State private var pullStatusText: String = ""
    @State private var modelsReady = false
    @StateObject private var permissionService = PermissionService.shared

    /// Required models that must be present.
    private let requiredModels = ["mxbai-embed-large"]

    let onComplete: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            progressIndicator
                .padding(.top, JarvisSpacing.xl)

            Spacer()

            Group {
                switch currentStep {
                case .welcome:
                    welcomeStep
                case .ollamaCheck:
                    ollamaCheckStep
                case .modelSetup:
                    modelSetupStep
                case .permissions:
                    permissionsStep
                case .ready:
                    readyStep
                }
            }
            .transition(.asymmetric(
                insertion: .move(edge: .trailing).combined(with: .opacity),
                removal: .move(edge: .leading).combined(with: .opacity)
            ))

            Spacer()

            navigationButtons
                .padding(.bottom, JarvisSpacing.xl)
        }
        .frame(width: 500, height: 520)
        .background(.ultraThinMaterial)
    }

    // MARK: - Progress Indicator

    private var progressIndicator: some View {
        HStack(spacing: JarvisSpacing.sm) {
            ForEach(OnboardingStep.allCases, id: \.rawValue) { step in
                Circle()
                    .fill(step.rawValue <= currentStep.rawValue ? JarvisColors.accent : JarvisColors.textTertiary.opacity(0.4))
                    .frame(width: 8, height: 8)
                    .scaleEffect(step == currentStep ? 1.2 : 1.0)
                    .animation(JarvisAnimation.standard, value: currentStep)
            }
        }
    }

    // MARK: - Welcome

    private var welcomeStep: some View {
        VStack(spacing: JarvisSpacing.lg) {
            Image(systemName: "sparkles")
                .font(JarvisTypography.hero)
                .foregroundStyle(.linearGradient(
                    colors: [JarvisColors.accent, JarvisColors.accent.opacity(0.7), JarvisColors.accent.opacity(0.5)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))

            Text("Welcome to Jarvis")
                .font(JarvisTypography.titleLarge)
                .foregroundStyle(JarvisColors.textPrimary)

            Text("Your private AI assistant running entirely on your machine.\nLet's make sure everything is set up correctly.")
                .font(JarvisTypography.body)
                .foregroundStyle(JarvisColors.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(.horizontal, JarvisSpacing.xxxl)
        }
    }

    // MARK: - Ollama Check

    private var ollamaCheckStep: some View {
        VStack(spacing: JarvisSpacing.lg) {
            Image(systemName: "brain.head.profile")
                .font(JarvisTypography.hero)
                .foregroundStyle(JarvisColors.accent)

            Text("Ollama")
                .font(JarvisTypography.title)
                .foregroundStyle(JarvisColors.textPrimary)

            Text("Ollama runs AI models locally on your Mac.\nIt should be installed and running.")
                .font(JarvisTypography.caption)
                .foregroundStyle(JarvisColors.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, JarvisSpacing.xxxl)

            if isChecking {
                ProgressView("Checking Ollama...")
                    .padding(.top, JarvisSpacing.sm)
            } else {
                checkResultsList(
                    checks.filter { $0.name.contains("Ollama") }
                )
            }

            if !ollamaRunning && !isChecking {
                VStack(spacing: JarvisSpacing.sm) {
                    HStack(spacing: JarvisSpacing.xs) {
                        Image(systemName: "terminal")
                            .font(JarvisTypography.footnote)
                        Text("brew install ollama && ollama serve")
                            .font(JarvisTypography.codeSmall)
                    }
                    .padding(JarvisSpacing.md)
                    .background(JarvisColors.background.opacity(0.2))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .foregroundStyle(JarvisColors.textSecondary)

                    Link("Download from ollama.com", destination: URL(string: "https://ollama.com")!)
                        .font(JarvisTypography.caption)
                        .foregroundStyle(JarvisColors.accent)
                }

                Button("Re-check") {
                    checks.removeAll()
                    Task { await runChecks() }
                }
                .buttonStyle(.plain)
                .font(JarvisTypography.caption)
                .foregroundStyle(JarvisColors.accent)
                .padding(.top, JarvisSpacing.xxs)
            }
        }
        .task {
            await runChecks()
        }
    }

    // MARK: - Model Setup

    private var modelSetupStep: some View {
        VStack(spacing: JarvisSpacing.lg) {
            Image(systemName: "cpu")
                .font(JarvisTypography.hero)
                .foregroundStyle(JarvisColors.success)

            Text("Model Setup")
                .font(JarvisTypography.title)
                .foregroundStyle(JarvisColors.textPrimary)

            Text("Pull required models and choose a default for conversations.\nYou can change this later in Settings.")
                .font(JarvisTypography.caption)
                .foregroundStyle(JarvisColors.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, JarvisSpacing.xxxl)

            // Required models section
            VStack(alignment: .leading, spacing: JarvisSpacing.sm) {
                Text("Required")
                    .font(JarvisTypography.phaseLabel)
                    .foregroundStyle(JarvisColors.textSecondary)
                    .textCase(.uppercase)

                ForEach(requiredModels, id: \.self) { model in
                    let isAvailable = availableModels.contains(where: {
                        $0 == model || $0.hasPrefix("\(model):")
                    })
                    HStack(spacing: JarvisSpacing.md) {
                        Image(systemName: isAvailable ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isAvailable ? JarvisColors.success : JarvisColors.textSecondary)
                            .font(JarvisTypography.subheadline)

                        Text(model)
                            .font(JarvisTypography.body)
                            .foregroundStyle(JarvisColors.textPrimary)

                        Spacer()

                        if !isAvailable && !isPullingModel {
                            Button("Pull") {
                                Task { await pullModel(model) }
                            }
                            .buttonStyle(.plain)
                            .font(JarvisTypography.caption)
                            .padding(.horizontal, JarvisSpacing.md)
                            .padding(.vertical, JarvisSpacing.xxs)
                            .background(JarvisColors.accent.opacity(0.15))
                            .foregroundStyle(JarvisColors.accent)
                            .clipShape(Capsule())
                        }
                    }
                    .padding(.horizontal, JarvisSpacing.md)
                    .padding(.vertical, JarvisSpacing.xs)
                }
            }
            .padding(.horizontal, JarvisSpacing.xxxl)

            if isPullingModel {
                VStack(spacing: JarvisSpacing.xs) {
                    ProgressView(value: pullProgress)
                        .progressViewStyle(.linear)
                    Text(pullStatusText)
                        .font(JarvisTypography.timestamp)
                        .foregroundStyle(JarvisColors.textSecondary)
                }
                .padding(.horizontal, JarvisSpacing.xxxl)
            }

            // Available models for selection
            if !availableModels.isEmpty {
                VStack(alignment: .leading, spacing: JarvisSpacing.sm) {
                    Text("Default Chat Model")
                        .font(JarvisTypography.phaseLabel)
                        .foregroundStyle(JarvisColors.textSecondary)
                        .textCase(.uppercase)

                    ScrollView {
                        LazyVStack(spacing: JarvisSpacing.xxs) {
                            ForEach(availableModels.filter { name in
                                !requiredModels.contains(where: {
                                    name == $0 || name.hasPrefix("\($0):")
                                })
                            }, id: \.self) { model in
                                modelRow(model)
                            }
                        }
                    }
                    .frame(maxHeight: 100)
                }
                .padding(.horizontal, JarvisSpacing.xxxl)
            } else if !isPullingModel {
                VStack(spacing: JarvisSpacing.xs) {
                    Text("No chat models found.")
                        .font(JarvisTypography.caption)
                        .foregroundStyle(JarvisColors.warning)
                    Text("Pull a model: ollama pull llama3.2")
                        .font(JarvisTypography.codeSmall)
                        .foregroundStyle(JarvisColors.textSecondary)
                }
                .padding(.top, JarvisSpacing.xxs)
            }
        }
        .task {
            await loadModels()
        }
    }

    private func modelRow(_ model: String) -> some View {
        HStack {
            Image(systemName: selectedModel == model ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(selectedModel == model ? JarvisColors.success : JarvisColors.textSecondary)
                .font(JarvisTypography.subheadline)

            Text(model)
                .font(selectedModel == model ? JarvisTypography.headline : JarvisTypography.caption)
                .foregroundStyle(JarvisColors.textPrimary)

            Spacer()
        }
        .padding(.horizontal, JarvisSpacing.md)
        .padding(.vertical, JarvisSpacing.sm)
        .background(selectedModel == model ? JarvisColors.accent.opacity(0.1) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture {
            selectedModel = model
        }
    }

    // MARK: - Permissions

    private var permissionsStep: some View {
        VStack(spacing: JarvisSpacing.lg) {
            Image(systemName: "lock.shield")
                .font(JarvisTypography.hero)
                .foregroundStyle(JarvisColors.warning)

            Text("Permissions")
                .font(JarvisTypography.title)
                .foregroundStyle(JarvisColors.textPrimary)

            Text("Jarvis needs a few macOS permissions to work at full power.\nThese are optional but recommended.")
                .font(JarvisTypography.caption)
                .foregroundStyle(JarvisColors.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, JarvisSpacing.xxxl)

            VStack(alignment: .leading, spacing: JarvisSpacing.md) {
                permissionRow(
                    icon: "hand.raised",
                    title: "Accessibility",
                    detail: "GUI automation, keyboard shortcuts, click/type",
                    granted: permissionService.accessibilityGranted
                )

                permissionRow(
                    icon: "bell.badge",
                    title: "Notifications",
                    detail: "Background task alerts and reminders",
                    granted: permissionService.notificationsState == .granted
                )

                permissionRow(
                    icon: "keyboard",
                    title: "Keyboard Shortcut",
                    detail: "Option + Space to toggle Jarvis",
                    granted: true
                )
            }
            .padding(.horizontal, JarvisSpacing.xxxl)

            HStack(spacing: JarvisSpacing.md) {
                if !permissionService.accessibilityGranted {
                    Button("Grant Accessibility") {
                        permissionService.requestAccessibility()
                    }
                    .buttonStyle(.plain)
                    .font(JarvisTypography.caption)
                    .padding(.horizontal, JarvisSpacing.md)
                    .padding(.vertical, JarvisSpacing.xs)
                    .background(JarvisColors.accent.opacity(0.15))
                    .foregroundStyle(JarvisColors.accent)
                    .clipShape(Capsule())
                }

                if permissionService.notificationsState != .granted {
                    Button("Enable Notifications") {
                        Task { _ = await permissionService.requestNotifications() }
                    }
                    .buttonStyle(.plain)
                    .font(JarvisTypography.caption)
                    .padding(.horizontal, JarvisSpacing.md)
                    .padding(.vertical, JarvisSpacing.xs)
                    .background(JarvisColors.accent.opacity(0.15))
                    .foregroundStyle(JarvisColors.accent)
                    .clipShape(Capsule())
                }
            }
            .padding(.top, JarvisSpacing.xxs)
        }
        .onAppear {
            permissionService.refreshAll()
        }
    }

    private func permissionRow(icon: String, title: String, detail: String, granted: Bool) -> some View {
        HStack(spacing: JarvisSpacing.md) {
            Image(systemName: icon)
                .font(JarvisTypography.subheadline)
                .frame(width: 28, height: 28)
                .foregroundStyle(JarvisColors.textSecondary)

            VStack(alignment: .leading, spacing: JarvisSpacing.xxxs) {
                Text(title)
                    .font(JarvisTypography.body)
                    .foregroundStyle(JarvisColors.textPrimary)
                Text(detail)
                    .font(JarvisTypography.timestamp)
                    .foregroundStyle(JarvisColors.textSecondary)
            }

            Spacer()

            Image(systemName: granted ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(granted ? JarvisColors.success : JarvisColors.textSecondary)
        }
    }

    // MARK: - Ready

    private var readyStep: some View {
        VStack(spacing: JarvisSpacing.lg) {
            Image(systemName: "checkmark.seal.fill")
                .font(JarvisTypography.hero)
                .foregroundStyle(JarvisColors.success)

            Text("You're All Set!")
                .font(JarvisTypography.titleLarge)
                .foregroundStyle(JarvisColors.textPrimary)

            Text("Jarvis is ready. Press ⌥ Space to toggle the assistant.\nAll processing happens locally on your machine.")
                .font(JarvisTypography.body)
                .foregroundStyle(JarvisColors.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(.horizontal, JarvisSpacing.xxxl)

            if !selectedModel.isEmpty {
                HStack(spacing: JarvisSpacing.xs) {
                    Image(systemName: "cpu")
                    Text("Default model: \(selectedModel)")
                }
                .font(JarvisTypography.caption)
                .padding(.horizontal, JarvisSpacing.md)
                .padding(.vertical, JarvisSpacing.xs)
                .background(JarvisColors.success.opacity(0.1))
                .clipShape(Capsule())
                .foregroundStyle(JarvisColors.success)
            }

            // First-message prompt suggestions
            VStack(alignment: .leading, spacing: JarvisSpacing.xs) {
                Text("Try asking:")
                    .font(JarvisTypography.phaseLabel)
                    .foregroundStyle(JarvisColors.textSecondary)
                    .textCase(.uppercase)

                ForEach(promptSuggestions, id: \.self) { prompt in
                    HStack(spacing: JarvisSpacing.sm) {
                        Image(systemName: "sparkle")
                            .font(JarvisTypography.smallCaption)
                            .foregroundStyle(JarvisColors.accent)
                        Text(prompt)
                            .font(JarvisTypography.caption)
                            .foregroundStyle(JarvisColors.textPrimary)
                    }
                    .padding(.horizontal, JarvisSpacing.md)
                    .padding(.vertical, JarvisSpacing.xs)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(JarvisColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(.horizontal, JarvisSpacing.xxxl)
        }
    }

    private var promptSuggestions: [String] {
        [
            "Summarize my last meeting notes",
            "Write a Python script to rename files",
            "What can you help me with?",
        ]
    }

    // MARK: - Navigation Buttons

    private var navigationButtons: some View {
        HStack {
            if currentStep != .welcome {
                Button("Back") {
                    withAnimation(JarvisAnimation.standard) {
                        if let prev = OnboardingStep(rawValue: currentStep.rawValue - 1) {
                            currentStep = prev
                        }
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(JarvisColors.textSecondary)
            }

            Spacer()

            if currentStep == .ready {
                Button {
                    onComplete()
                } label: {
                    HStack(spacing: JarvisSpacing.xs) {
                        Text("Get Started")
                            .font(JarvisTypography.body)
                        Image(systemName: "arrow.right")
                            .font(JarvisTypography.footnoteMedium)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, JarvisSpacing.md)
                    .background(JarvisColors.accent)
                    .foregroundStyle(JarvisColors.textPrimary)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    withAnimation(JarvisAnimation.standard) {
                        if let next = OnboardingStep(rawValue: currentStep.rawValue + 1) {
                            currentStep = next
                        }
                    }
                } label: {
                    HStack(spacing: JarvisSpacing.xs) {
                        Text("Continue")
                            .font(JarvisTypography.body)
                        Image(systemName: "arrow.right")
                            .font(JarvisTypography.footnote)
                    }
                    .padding(.horizontal, JarvisSpacing.lg)
                    .padding(.vertical, JarvisSpacing.sm)
                    .background(canProceed ? JarvisColors.accent.opacity(0.15) : JarvisColors.textSecondary.opacity(0.1))
                    .foregroundStyle(canProceed ? JarvisColors.accent : JarvisColors.textSecondary)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!canProceed)
            }
        }
        .padding(.horizontal, JarvisSpacing.xxxl)
    }

    private var canProceed: Bool {
        switch currentStep {
        case .welcome: return true
        case .ollamaCheck: return ollamaRunning
        case .modelSetup: return modelsReady
        case .permissions: return true  // permissions are optional
        case .ready: return true
        }
    }

    // MARK: - Check Results List

    private func checkResultsList(_ items: [DependencyCheck]) -> some View {
        VStack(spacing: JarvisSpacing.xs) {
            ForEach(items) { check in
                HStack(spacing: JarvisSpacing.md) {
                    if check.status == .checking {
                        ProgressView()
                            .controlSize(.mini)
                            .frame(width: 16, height: 16)
                    } else {
                        Image(systemName: check.status.icon)
                            .font(JarvisTypography.subheadline)
                            .foregroundStyle(check.status.color)
                            .frame(width: 16, height: 16)
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: JarvisSpacing.xxs) {
                            Text(check.name)
                                .font(JarvisTypography.body)
                                .foregroundStyle(JarvisColors.textPrimary)
                            if let version = check.version {
                                Text("v\(version)")
                                    .font(JarvisTypography.timestamp)
                                    .foregroundStyle(JarvisColors.textTertiary)
                            }
                        }

                        if let message = check.message {
                            Text(message)
                                .font(JarvisTypography.timestamp)
                                .foregroundStyle(JarvisColors.textSecondary)
                        }
                    }

                    Spacer()
                }
                .padding(.horizontal, JarvisSpacing.md)
                .padding(.vertical, JarvisSpacing.xs)
            }
        }
        .padding(.horizontal, JarvisSpacing.xxxl)
        .padding(.top, JarvisSpacing.sm)
    }

    // MARK: - Network

    private func runChecks() async {
        guard checks.isEmpty else { return }
        isChecking = true

        do {
            let url = BackendConfig.baseURL.appendingPathComponent("onboarding/status")
            let (data, _) = try await URLSession.shared.data(from: url)
            let response = try JSONDecoder().decode(OnboardingStatusResponse.self, from: data)

            checks = response.checks.map { check in
                DependencyCheck(
                    name: check.name,
                    status: DependencyCheck.CheckStatus(rawValue: check.status) ?? .error,
                    version: check.version,
                    message: check.message,
                    installHint: check.installHint
                )
            }

            ollamaRunning = checks.contains { $0.name.contains("Ollama") && $0.status == .ok }
        } catch {
            checks = [
                DependencyCheck(
                    name: "Backend",
                    status: .unreachable,
                    version: nil,
                    message: "Cannot reach the Jarvis backend at \(BackendConfig.baseURL.absoluteString)",
                    installHint: "Run: ./Backend/startup.sh"
                )
            ]
            ollamaRunning = false
        }

        isChecking = false
    }

    private func loadModels() async {
        do {
            let url = BackendConfig.baseURL.appendingPathComponent("onboarding/models")
            let (data, _) = try await URLSession.shared.data(from: url)
            let response = try JSONDecoder().decode(ModelsResponse.self, from: data)
            availableModels = response.models.map(\.name)
            if selectedModel.isEmpty, let first = availableModels.first {
                selectedModel = first
            }
            updateModelsReady()
        } catch {
            availableModels = []
        }
    }

    private func pullModel(_ name: String) async {
        isPullingModel = true
        pullProgress = 0
        pullStatusText = "Starting pull for \(name)..."

        do {
            var request = URLRequest(url: BackendConfig.baseURL.appendingPathComponent("onboarding/pull-model"))
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(["name": name])

            let (bytes, _) = try await URLSession.shared.bytes(for: request)
            for try await line in bytes.lines {
                guard let data = line.data(using: .utf8),
                      let event = try? JSONDecoder().decode(PullEvent.self, from: data) else { continue }

                if let total = event.total, total > 0, let completed = event.completed {
                    pullProgress = Double(completed) / Double(total)
                }
                if let status = event.status {
                    pullStatusText = status
                }
                if event.error != nil {
                    pullStatusText = "Error: \(event.error!)"
                    break
                }
            }

            // Refresh model list after pull
            await loadModels()
        } catch {
            pullStatusText = "Pull failed: \(error.localizedDescription)"
        }

        isPullingModel = false
    }

    private func updateModelsReady() {
        modelsReady = requiredModels.allSatisfy { required in
            availableModels.contains { $0 == required || $0.hasPrefix("\(required):") }
        }
    }
}

// MARK: - Response models

private struct OnboardingStatusResponse: Codable {
    let ready: Bool
    let checks: [CheckItem]

    struct CheckItem: Codable {
        let name: String
        let status: String
        let version: String?
        let message: String?
        let installHint: String?

        enum CodingKeys: String, CodingKey {
            case name, status, version, message
            case installHint = "install_hint"
        }
    }
}

private struct ModelsResponse: Codable {
    let models: [ModelItem]
    let error: String?

    struct ModelItem: Codable {
        let name: String
        let size: Int?
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        models = try container.decode([ModelItem].self, forKey: .models)
        error = try container.decodeIfPresent(String.self, forKey: .error)
    }
}

private struct PullEvent: Codable {
    let status: String?
    let total: Int64?
    let completed: Int64?
    let error: String?
}
