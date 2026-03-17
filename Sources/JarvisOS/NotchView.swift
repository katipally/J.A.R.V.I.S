import Combine
import SwiftUI
import UniformTypeIdentifiers

struct NotchView: View {
    @EnvironmentObject private var vm: NotchViewModel
    @EnvironmentObject private var chatVM: ChatViewModel
    @State private var isHovering = false
    @State private var breathingGlow = false
    @State private var streamTickerID = UUID()
    @State private var workingStartDate = Date()
    @State private var elapsedTimeTick = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var breathingOpacity: Double = 0.3
    @State private var isDragTargeted: Bool = false

    private var isOpen: Bool { vm.state == .open || vm.state == .expanded }
    private var isWorking: Bool { vm.state == .working }

    private var topCornerRadius: CGFloat {
        switch vm.state {
        case .open, .expanded: return 20
        case .working: return 14
        case .closed: return 6
        }
    }

    private var bottomCornerRadius: CGFloat {
        switch vm.state {
        case .open, .expanded: return 26
        case .working: return 22
        case .closed: return 14
        }
    }

    private var phaseGlowColor: Color {
        switch vm.workingPhase.lowercased() {
        case "planning", "thinking": return .blue
        case "searching": return .orange
        case "executing", "writing": return .purple
        case "verifying": return .green
        case "responding": return .cyan
        case "summarizing": return .teal
        default: return JarvisColors.accent
        }
    }

    private var headerHeight: CGFloat {
        max(vm.closedNotchSize.height, 32)
    }

    var body: some View {
        VStack(spacing: 0) {
            notchBody
                .frame(width: vm.notchSize.width, height: vm.notchSize.height, alignment: .top)
                .contentShape(Rectangle())
                .onHover(perform: handleHover)
                .onTapGesture {
                    guard vm.state == .closed || vm.state == .working else { return }
                    vm.reopenFromClosed()
                }
                .contextMenu {
                    Button("Settings…") {
                        NotificationCenter.default.post(name: .openSettingsWindow, object: nil)
                    }
                    Button("New Chat") {
                        Task { await chatVM.newConversation() }
                    }
                    Divider()
                    Button("Quit JarvisOS") {
                        NSApp.terminate(nil)
                    }
                }
                .onDrop(of: [.fileURL], isTargeted: $isDragTargeted) { providers in
                    handleFileDrop(providers)
                }
                .onChange(of: isDragTargeted) { _, targeted in
                    if targeted && vm.state == .closed {
                        vm.reopenFromClosed()
                    }
                }
        }
        .frame(width: vm.windowSize.width, height: vm.windowSize.height, alignment: .top)
        .preferredColorScheme(.dark)
        .onChange(of: vm.state) { _, newState in
            if newState == .working {
                workingStartDate = Date()
                elapsedTimeTick = 0
                if !reduceMotion {
                    withAnimation(JarvisAnimation.breathing) {
                        breathingOpacity = 1.0
                    }
                } else {
                    breathingOpacity = 0.6
                }
            } else {
                withAnimation(JarvisAnimation.snappy) {
                    breathingOpacity = 0.3
                }
            }
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            guard vm.state == .working, vm.isAIProcessing else { return }
            elapsedTimeTick += 1
        }
    }

    // MARK: - Notch body

    @ViewBuilder
    private var notchBody: some View {
        let notchShape = NotchShape(
            topCornerRadius: topCornerRadius,
            bottomCornerRadius: bottomCornerRadius
        )

        VStack(spacing: 0) {
            if isOpen {
                ZStack(alignment: .top) {
                    VStack(spacing: 0) {
                        Color.clear
                            .frame(height: headerHeight)

                        tabContent
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .padding(.horizontal, 10)
                            .padding(.bottom, 10)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)

                    NotchHeader()
                        .frame(height: headerHeight)
                        .padding(.horizontal, 4)

                }
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            } else if isWorking {
                workingStateContent
            } else {
                JarvisColors.background
                    .frame(height: vm.closedNotchSize.height)
            }
        }
        .background(JarvisColors.background)
        .compositingGroup()
        .clipShape(notchShape)
        .shadow(
            color: (isOpen || isHovering || isWorking) ? JarvisColors.background.opacity(0.8) : .clear,
            radius: 8, y: 4
        )
        .shadow(
            color: isWorking ? phaseGlowColor.opacity(breathingOpacity * 0.3) : .clear,
            radius: isWorking ? 12 : 0,
            y: 4
        )
        .overlay {
            notchShape
                .stroke(
                    LinearGradient(
                        colors: [
                            isOpen ? JarvisColors.border : JarvisColors.separator,
                            JarvisColors.separator,
                            isOpen ? JarvisColors.separator : JarvisColors.separator
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.5
                )
        }
        .overlay {
            if vm.state == .closed && vm.isBackendConnected && !reduceMotion {
                notchShape
                    .stroke(JarvisColors.accent.opacity(0.15), lineWidth: 1)
                    .opacity(breathingGlow ? 1.0 : 0.95)
                    .animation(
                        JarvisAnimation.breathing,
                        value: breathingGlow
                    )
                    .onAppear { breathingGlow = true }
                    .onDisappear { breathingGlow = false }
            }
        }
        .overlay(alignment: .top) {
            Rectangle()
                .fill(.black)
                .frame(height: 1)
                .padding(.horizontal, topCornerRadius)
        }
    }

    // MARK: - Working state content

    @ViewBuilder
    private var workingStateContent: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: vm.closedNotchSize.height)

            if vm.showCompletionGlow {
                completionRow
            } else {
                // Compact tier: centered phase + stream preview
                VStack(spacing: JarvisSpacing.xxxs) {
                    workingPhaseRow
                    workingPreviewRow

                    if let progress = vm.workingProgress {
                        progressDots(completed: progress.completed, total: progress.total)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                .padding(.horizontal, JarvisSpacing.md)
                .padding(.top, JarvisSpacing.xxs)
                .padding(.bottom, JarvisSpacing.sm)
                .fixedSize(horizontal: false, vertical: true)

                // Expanded tier: tool card area
                if vm.workingTier == .expanded, let tool = vm.workingToolName {
                    workingToolCard(tool: tool)
                        .padding(.horizontal, JarvisSpacing.md)
                        .padding(.bottom, JarvisSpacing.sm)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if vm.workingHITLRequest != nil {
                    workingHITLRow
                        .background(
                            GeometryReader { geo in
                                Color.clear.preference(
                                    key: HITLHeightPreferenceKey.self,
                                    value: geo.size.height
                                )
                            }
                        )
                        .onPreferenceChange(HITLHeightPreferenceKey.self) { height in
                            vm.hitlContentHeight = height
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }

    // MARK: Completion row

    @ViewBuilder
    private var completionRow: some View {
        HStack(spacing: JarvisSpacing.xs) {
            Image(systemName: "checkmark.circle.fill")
                .font(JarvisTypography.bodyLargeMedium)
                .foregroundStyle(JarvisColors.success)
                .transition(.scale.combined(with: .opacity))
            Text("Done")
                .font(JarvisTypography.phaseLabel)
                .foregroundStyle(JarvisColors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.horizontal, JarvisSpacing.md)
        .padding(.bottom, JarvisSpacing.sm)
    }

    // MARK: Phase row — centered with crossfade icon

    @ViewBuilder
    private var workingPhaseRow: some View {
        HStack(spacing: JarvisSpacing.xxs) {
            if !vm.workingPhase.isEmpty {
                Text(vm.phaseIcon)
                    .font(JarvisTypography.captionMedium)
                    .id(vm.phaseIcon)
                    .transition(.opacity)

                Text(vm.workingPhaseLabel.isEmpty ? vm.workingPhase.capitalized : vm.workingPhaseLabel)
                    .font(JarvisTypography.phaseLabel)
                    .foregroundStyle(JarvisColors.phaseColor(for: vm.workingPhase))
                    .lineLimit(1)
                    .id(vm.workingPhase)
                    .transition(.opacity)

                Text("…")
                    .font(JarvisTypography.phaseLabel)
                    .foregroundStyle(JarvisColors.textTertiary)

                if let elapsed = workingElapsedText {
                    Text("(\(elapsed))")
                        .font(JarvisTypography.timestamp)
                        .foregroundStyle(JarvisColors.textTertiary)
                        .contentTransition(.numericText())
                        .monospacedDigit()
                }
            } else if vm.hasReceivedFirstEvent {
                Text("⚡")
                    .font(JarvisTypography.captionMedium)

                Text("Generating…")
                    .font(JarvisTypography.phaseLabel)
                    .foregroundStyle(JarvisColors.textSecondary)
                    .lineLimit(1)

                if let elapsed = workingElapsedText {
                    Text("(\(elapsed))")
                        .font(JarvisTypography.timestamp)
                        .foregroundStyle(JarvisColors.textTertiary)
                        .contentTransition(.numericText())
                        .monospacedDigit()
                }
            } else {
                Text(vm.workingStatusText.isEmpty ? "Thinking…" : vm.workingStatusText)
                    .font(JarvisTypography.footnoteMedium)
                    .foregroundStyle(JarvisColors.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .contentTransition(.numericText())
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: Preview row — centered stream ticker

    @ViewBuilder
    private var workingPreviewRow: some View {
        Group {
            if !vm.tickerWords.isEmpty {
                HStack(spacing: 4) {
                    ForEach(Array(vm.tickerWords.enumerated()), id: \.offset) { _, word in
                        Text(word)
                            .font(JarvisTypography.caption)
                            .foregroundStyle(JarvisColors.textSecondary)
                            .transition(.asymmetric(
                                insertion: .push(from: .trailing).combined(with: .opacity),
                                removal: .push(from: .leading).combined(with: .opacity)
                            ))
                    }
                }
                .animation(JarvisAnimation.snappy, value: vm.tickerWords)
                .lineLimit(1)
                .truncationMode(.head)
                .clipped()
            } else if !vm.workingStreamPreview.isEmpty {
                Text(vm.workingStreamPreview)
                    .font(JarvisTypography.caption)
                    .foregroundStyle(JarvisColors.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .id(streamTickerID)
                    .transition(.push(from: .bottom))
                    .onChange(of: vm.workingStreamPreview) { _, _ in
                        withAnimation(JarvisAnimation.micro) {
                            streamTickerID = UUID()
                        }
                    }
            } else {
                Text(" ")
                    .font(JarvisTypography.caption)
                    .foregroundStyle(.clear)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: Tool card (expanded tier)

    @ViewBuilder
    private func workingToolCard(tool: String) -> some View {
        HStack(spacing: JarvisSpacing.sm) {
            Image(systemName: "hammer.fill")
                .font(JarvisTypography.micro)
                .foregroundStyle(JarvisColors.phaseColor(for: vm.workingPhase))

            Text(tool)
                .font(JarvisTypography.codeSmall)
                .foregroundStyle(JarvisColors.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 0)

            Text("⏳ running")
                .font(JarvisTypography.micro)
                .foregroundStyle(JarvisColors.textTertiary)
        }
        .padding(.horizontal, JarvisSpacing.sm)
        .padding(.vertical, JarvisSpacing.xs)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(JarvisColors.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(JarvisColors.border, lineWidth: 0.5)
                )
        )
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: Elapsed time

    private var workingElapsedText: String? {
        guard vm.isAIProcessing, elapsedTimeTick > 0 else { return nil }
        return "\(elapsedTimeTick)s"
    }

    // MARK: Progress dots

    @ViewBuilder
    private func progressDots(completed: Int, total: Int) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<total, id: \.self) { index in
                Circle()
                    .fill(dotColor(index: index, completed: completed))
                    .frame(width: 4, height: 4)
                    .opacity(index == completed ? pulsingDotOpacity : 1.0)
                    .animation(
                        !reduceMotion && index == completed
                            ? .easeInOut(duration: 0.8).repeatForever(autoreverses: true)
                            : .none,
                        value: index == completed
                    )
            }
        }
    }

    private func dotColor(index: Int, completed: Int) -> Color {
        if index < completed {
            return JarvisColors.accent
        } else if index == completed {
            return JarvisColors.accent.opacity(0.6)
        } else {
            return JarvisColors.textTertiary
        }
    }

    private var pulsingDotOpacity: CGFloat { 0.5 }

    // MARK: HITL approval row (centered)

    @ViewBuilder
    private var workingHITLRow: some View {
        if let request = vm.workingHITLRequest {
            VStack(spacing: JarvisSpacing.xs) {
                HStack(spacing: JarvisSpacing.sm) {
                    Text(request.toolName)
                        .font(JarvisTypography.toolName)
                        .foregroundStyle(JarvisColors.textSecondary)
                        .lineLimit(1)

                    Circle()
                        .fill(request.dangerLevel.color)
                        .frame(width: 6, height: 6)
                }
                .frame(maxWidth: .infinity, alignment: .center)

                HStack(spacing: JarvisSpacing.sm) {
                    Button {
                        chatVM.approveHITL(request)
                        vm.clearWorkingHITL()
                    } label: {
                        Text("Approve")
                            .font(JarvisTypography.captionMedium)
                            .padding(.horizontal, JarvisSpacing.sm)
                            .padding(.vertical, JarvisSpacing.xxxs)
                            .background(JarvisColors.accent, in: Capsule())
                            .foregroundStyle(JarvisColors.textPrimary)
                    }
                    .buttonStyle(.plain)

                    Button {
                        chatVM.rejectHITL(request)
                        vm.clearWorkingHITL()
                    } label: {
                        Text("Reject")
                            .font(JarvisTypography.captionMedium)
                            .padding(.horizontal, JarvisSpacing.sm)
                            .padding(.vertical, JarvisSpacing.xxxs)
                            .background(JarvisColors.textTertiary.opacity(0.3), in: Capsule())
                            .foregroundStyle(JarvisColors.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, JarvisSpacing.md)
            .padding(.bottom, JarvisSpacing.xs)
        }
    }

    // MARK: - Tab content

    @ViewBuilder
    private var tabContent: some View {
        switch vm.activeTab {
        case .chat:
            ChatView()
        case .voice:
            VoiceView()
        case .history:
            HistoryView()
        }
    }

    private func handleHover(_ hovering: Bool) {
        withAnimation(JarvisAnimation.snappy) {
            isHovering = hovering
        }
        if hovering {
            vm.hoverEntered()
        } else {
            vm.hoverExited()
        }
    }

    private func handleFileDrop(_ providers: [NSItemProvider]) -> Bool {
        Task { @MainActor in
            var urls: [URL] = []
            for provider in providers where provider.canLoadObject(ofClass: URL.self) {
                let url: URL? = await withCheckedContinuation { continuation in
                    _ = provider.loadObject(ofClass: URL.self) { object, _ in
                        continuation.resume(returning: object)
                    }
                }
                if let url, url.isFileURL {
                    urls.append(url)
                }
            }
            guard !urls.isEmpty else { return }
            chatVM.attachFiles(urls)
        }
        return true
    }
}

// MARK: - Preference Keys

private struct HITLHeightPreferenceKey: PreferenceKey {
    nonisolated static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
