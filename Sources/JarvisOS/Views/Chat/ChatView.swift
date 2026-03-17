import SwiftUI

/// Main chat panel: scrollable messages + input bar.
struct ChatView: View {
    @EnvironmentObject private var chatVM: ChatViewModel
    @State private var isUserScrolledUp = false
    @State private var showScrollToBottom = false
    @State private var scrollProxy: ScrollViewProxy?

    var body: some View {
        VStack(spacing: 0) {
            // Connection status banner
            ConnectionStatusView(state: chatVM.connectionState) {
                chatVM.checkBackendHealth()
            }
            .padding(.horizontal, 8)
            .animation(JarvisAnimation.quick, value: chatVM.connectionState.isVisible)

            // Error banner
            if let error = chatVM.errorMessage {
                ErrorMessageView(
                    errorMessage: error,
                    onRetry: { chatVM.retryLastMessage() },
                    onCopyError: {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(error, forType: .string)
                    },
                    onDismiss: { chatVM.dismissError() }
                )
                .padding(.horizontal, 8)
                .padding(.top, 4)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            // Editing indicator
            if chatVM.editingMessageId != nil {
                EditingBanner {
                    chatVM.editingMessageId = nil
                    chatVM.inputText = ""
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            if chatVM.selectedDirectory == nil {
                FolderPickerView()
            } else if chatVM.messages.isEmpty && !chatVM.isStreaming {
                // Directory selected but no messages — show minimal empty area
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "bubble.left")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(JarvisColors.textTertiary.opacity(0.4))
                    Text("Start a conversation")
                        .font(JarvisTypography.footnote)
                        .foregroundStyle(JarvisColors.textTertiary)
                }
                Spacer()
            } else {
                messageList
            }

            // Input bar + breadcrumb (only when directory is selected)
            if chatVM.selectedDirectory != nil {
                VStack(spacing: 0) {
                    ChatInputBar()
                    if let dir = chatVM.selectedDirectory {
                        BreadcrumbPathControl(path: dir) {
                            chatVM.triggerDirectoryPicker()
                        }
                    }
                }
            }
        }
        .animation(JarvisAnimation.quick, value: chatVM.errorMessage != nil)
        .animation(JarvisAnimation.quick, value: chatVM.editingMessageId != nil)
    }

    // MARK: - Empty state (replaced by FolderPickerView inline above)

    @ViewBuilder
    private var messageList: some View {
        ZStack(alignment: .bottom) {
            scrollableMessages
            jumpToBottomButton
        }
        .animation(JarvisAnimation.quick, value: isUserScrolledUp)
    }

    /// Combined scroll fingerprint — any change triggers scroll-to-streaming
    private var streamingScrollFingerprint: Int {
        var h = Hasher()
        h.combine(chatVM.streamingContent.count)
        h.combine(chatVM.streamingThinking.count)
        h.combine(chatVM.activePhases.count)
        h.combine(chatVM.pendingToolCalls.count)
        h.combine(chatVM.streamingTimelineItems.count)
        h.combine(chatVM.currentThinkingBlocks.count)
        h.combine(chatVM.hasReceivedFirstEvent)
        return h.finalize()
    }

    @ViewBuilder
    private var scrollableMessages: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                messageContent
            }
            .coordinateSpace(name: "chatScroll")
            .scrollContentBackground(.hidden)
            .mask(chatFadeMask)
            .onPreferenceChange(ScrollOffsetPreferenceKey.self) { maxY in
                let threshold: CGFloat = 50
                let atBottom = maxY <= threshold
                isUserScrolledUp = !atBottom
                showScrollToBottom = !atBottom && chatVM.isStreaming
            }
            .onPreferenceChange(ScrollTopPreferenceKey.self) { minY in
                if minY > -100, chatVM.hasMoreMessages, !chatVM.isLoadingMore {
                    let anchorId = chatVM.messages.first?.id
                    Task {
                        await chatVM.loadMoreMessages()
                        if let anchorId {
                            proxy.scrollTo(anchorId, anchor: .top)
                        }
                    }
                }
            }
            .onChange(of: chatVM.messages.count) { _, _ in
                guard !isUserScrolledUp else { return }
                scrollToEnd(proxy: proxy)
            }
            .onChange(of: chatVM.messages.last?.id) { _, _ in
                withAnimation(JarvisAnimation.micro) {
                    proxy.scrollTo("bottom-anchor", anchor: .bottom)
                }
            }
            .onChange(of: streamingScrollFingerprint) { _, _ in
                guard !isUserScrolledUp, chatVM.isStreaming else { return }
                withAnimation(JarvisAnimation.micro) {
                    proxy.scrollTo("streaming-message", anchor: .bottom)
                }
            }
            .onChange(of: chatVM.isStreaming) { _, streaming in
                if streaming {
                    isUserScrolledUp = false
                    showScrollToBottom = false
                }
            }
            .onAppear { scrollProxy = proxy }
        }
    }

    @ViewBuilder
    private var messageContent: some View {
        LazyVStack(spacing: 14) {
            // Pagination: loading indicator at the top
            if chatVM.hasMoreMessages {
                if chatVM.isLoadingMore {
                    ProgressView()
                        .controlSize(.small)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .id("load-more-indicator")
                } else {
                    Color.clear
                        .frame(height: 1)
                        .id("load-more-trigger")
                }
            }

            ForEach(chatVM.messages) { message in
                MessageRow(message: message)
                    .id(message.id)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 8)),
                        removal: .opacity
                    ))
            }

            // HITL approval cards shown during streaming
            if chatVM.isStreaming {
                ForEach(chatVM.pendingHITLRequests.filter { $0.status == .pending }) { request in
                    HITLApprovalCard(
                        request: request,
                        onApprove: { chatVM.approveHITL(request) },
                        onReject: { feedback in chatVM.rejectHITL(request, feedback: feedback) }
                    )
                }
            }

            stopUndoSection

            Color.clear.frame(height: 1).id("bottom-anchor")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 12)
        .background(
            GeometryReader { geo in
                let frame = geo.frame(in: .named("chatScroll"))
                Color.clear
                    .preference(key: ScrollOffsetPreferenceKey.self, value: frame.maxY)
                    .preference(key: ScrollTopPreferenceKey.self, value: frame.minY)
            }
        )
    }

    // MARK: - Stop / Undo

    @ViewBuilder
    private var stopUndoSection: some View {
        EmptyView()
    }

    private var chatFadeMask: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0.00),
                .init(color: .black, location: 0.06),
                .init(color: .black, location: 0.93),
                .init(color: .clear, location: 1.00),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    @ViewBuilder
    private var jumpToBottomButton: some View {
        if isUserScrolledUp {
            Button {
                isUserScrolledUp = false
                showScrollToBottom = false
                if let proxy = scrollProxy {
                    withAnimation(JarvisAnimation.standard) {
                        proxy.scrollTo("bottom-anchor", anchor: .bottom)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.down")
                        .font(JarvisTypography.captionMedium)
                    Text(showScrollToBottom ? "New content" : "Jump to bottom")
                        .font(JarvisTypography.caption)
                }
                .foregroundStyle(JarvisColors.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
            }
            .buttonStyle(.plain)
            .padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func scrollToEnd(proxy: ScrollViewProxy) {
        withAnimation(JarvisAnimation.quick) {
            if let last = chatVM.messages.last {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
    }

}

// MARK: - Message row dispatcher

struct MessageRow: View, Equatable {
    let message: Message
    @EnvironmentObject private var chatVM: ChatViewModel

    nonisolated static func == (lhs: MessageRow, rhs: MessageRow) -> Bool {
        lhs.message == rhs.message
    }

    var body: some View {
        Group {
            switch message.role {
            case .user:
                UserBubble(message: message)
            case .assistant:
                assistantContent
            case .system, .tool, .developer:
                SystemBubble(message: message)
            }
        }
    }

    // MARK: - Assistant message (unified streaming + finalized renderer)

    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// True when this message is the active streaming placeholder.
    private var isLiveStreaming: Bool {
        message.isStreamingPlaceholder
    }

    /// Returns timeline items: live from chatVM during streaming, or stored from message when finalized.
    private var effectiveTimelineItems: [TimelineItem] {
        if isLiveStreaming {
            return buildStreamingItems()
        }
        if let items = message.timelineItems, !items.isEmpty {
            return items
        }
        // Legacy fallback: construct timeline from flat fields
        var items: [TimelineItem] = []
        if let thinking = message.thinkingContent, !thinking.isEmpty {
            items.append(.thinking(ThinkingBlock(
                id: "\(message.id)-thinking",
                turnIndex: 0,
                content: thinking,
                isComplete: true
            )))
        }
        if let tools = message.toolCalls {
            for tc in tools {
                items.append(.toolCall(tc))
            }
        }
        if !message.content.isEmpty {
            items.append(.finalResponse(
                id: "\(message.id)-response",
                content: message.content,
                timestamp: message.createdAt
            ))
        }
        return items
    }

    /// Build timeline items from chatVM live streaming state.
    private func buildStreamingItems() -> [TimelineItem] {
        var items: [TimelineItem] = []

        // Add phases
        for phase in chatVM.activePhases {
            items.append(.phase(phase))
        }

        // Add thinking blocks (now have proper timestamps)
        for block in chatVM.currentThinkingBlocks {
            items.append(.thinking(block))
        }

        // Add all streaming timeline items (reasoning, subagents, etc.)
        for existing in chatVM.streamingTimelineItems {
            switch existing {
            case .phase, .thinking:
                break // already added above
            default:
                items.append(existing)
            }
        }

        // Add pending tool calls
        for tc in chatVM.pendingToolCalls {
            if !items.contains(where: { if case .toolCall(let t) = $0 { return t.id == tc.id }; return false }) {
                items.append(.toolCall(PersistedToolCall(
                    id: tc.id,
                    toolName: tc.name,
                    toolInput: tc.input,
                    toolOutput: tc.result,
                    status: tc.status.rawValue,
                    dangerLevel: tc.dangerLevel,
                    timestamp: tc.startTimestamp ?? Date(),
                    progressText: tc.progressText,
                    durationSeconds: tc.durationSeconds
                )))
            }
        }

        // Add streaming text as the latest item
        if !chatVM.streamingContent.isEmpty {
            items.append(.finalResponse(
                id: "streaming-response",
                content: chatVM.streamingContent,
                timestamp: Date()
            ))
        }

        // Sort chronologically — timestamps determine display order
        items.sort { $0.timestamp < $1.timestamp }
        return items
    }

    @ViewBuilder
    private var assistantContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            if isLiveStreaming && !chatVM.hasReceivedFirstEvent {
                SkeletonShimmerView()
            } else if isLiveStreaming && effectiveTimelineItems.isEmpty {
                // Status phase: first event received but no content yet (agent initializing/thinking)
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(chatVM.statusMessage ?? "Thinking…")
                        .font(JarvisTypography.smallCaption)
                        .foregroundStyle(JarvisColors.textSecondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .transition(.opacity)
            } else {
                AgentTimelineView(
                    items: effectiveTimelineItems,
                    isStreaming: isLiveStreaming,
                    isFinalized: !isLiveStreaming,
                    onToolCallTap: { _ in },
                    onHITLApprove: isLiveStreaming ? { id in
                        if let req = chatVM.pendingHITLRequests.first(where: { $0.id == id }) {
                            chatVM.approveHITL(req)
                        }
                    } : nil,
                    onHITLReject: isLiveStreaming ? { id in
                        if let req = chatVM.pendingHITLRequests.first(where: { $0.id == id }) {
                            chatVM.rejectHITL(req, feedback: nil)
                        }
                    } : nil
                )
            }

            // Stopped indicator (only for finalized messages)
            if !isLiveStreaming && message.wasStopped {
                HStack(spacing: 4) {
                    Image(systemName: "stop.circle")
                        .font(JarvisTypography.smallCaption)
                    Text("Stopped")
                        .font(JarvisTypography.smallCaption)
                }
                .foregroundStyle(JarvisColors.textTertiary)
                .padding(.horizontal, 16)
            }

            // Metadata + actions — fade in after streaming completes
            if !isLiveStreaming {
                HStack(spacing: 6) {
                    MessageMetadataView(
                        model: message.model,
                        tokenCount: message.tokenCount,
                        responseTime: message.responseTimeMs.map { Double($0) / 1000.0 }
                    )

                    MessageActions(
                        message: message,
                        actions: [.copy, .edit]
                    )
                }
                .transition(.opacity.animation(JarvisAnimation.quick))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        // Only animate appearance for non-streaming messages (prevents snap on finalize)
        .opacity(isLiveStreaming ? 1.0 : (appeared ? 1.0 : 0))
        .scaleEffect(isLiveStreaming ? 1.0 : (appeared ? 1.0 : 0.95), anchor: .leading)
        .onAppear {
            if !isLiveStreaming {
                withAnimation(reduceMotion ? nil : JarvisAnimation.quick) {
                    appeared = true
                }
            } else {
                appeared = true
            }
        }
    }
}

// MARK: - System bubble

struct SystemBubble: View {
    let message: Message

    var body: some View {
        HStack(spacing: 6) {
            Rectangle()
                .fill(JarvisColors.border)
                .frame(height: 0.5)
            Text(message.content)
                .font(JarvisTypography.captionMedium)
                .foregroundStyle(JarvisColors.textTertiary)
                .lineLimit(1)
            Rectangle()
                .fill(JarvisColors.border)
                .frame(height: 0.5)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
    }
}

// MARK: - Streaming bubble

struct StreamingBubble: View {
    let content: String
    let thinking: String
    @State private var thinkingExpanded: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !thinking.isEmpty {
                ThinkingView(
                    content: thinking,
                    isExpanded: $thinkingExpanded,
                    isStreaming: content.isEmpty
                )
            }
            if !content.isEmpty {
                MarkdownTextView(content: content, isStreaming: true)
            } else if thinking.isEmpty {
                SkeletonShimmerView()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
    }
}

// MARK: - Skeleton Shimmer Loading View

struct SkeletonShimmerView: View {
    @State private var shimmerPhase: CGFloat = -1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            shimmerBar(width: 240)
            shimmerBar(width: 180)
            shimmerBar(width: 280)
        }
        .padding(.vertical, 8)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: false)) {
                shimmerPhase = 2.0
            }
        }
    }

    @ViewBuilder
    private func shimmerBar(width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.08),
                        Color.white.opacity(0.22),
                        Color.white.opacity(0.08),
                    ],
                    startPoint: UnitPoint(x: shimmerPhase - 1, y: 0.5),
                    endPoint: UnitPoint(x: shimmerPhase, y: 0.5)
                )
            )
            .frame(width: width, height: 12)
    }
}

// MARK: - Editing indicator

struct EditingBanner: View {
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "pencil.circle.fill")
                .font(JarvisTypography.footnote)
                .foregroundStyle(JarvisColors.accent.opacity(0.7))
            Text("Editing message…")
                .font(JarvisTypography.footnoteMedium)
                .foregroundStyle(JarvisColors.textSecondary)
            Spacer()
            Button(action: cancel) {
                Text("Cancel")
                    .font(JarvisTypography.captionMedium)
                    .foregroundStyle(JarvisColors.accent.opacity(0.8))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel editing")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(JarvisColors.accent.opacity(0.08))
        )
        .padding(.horizontal, 8)
        .padding(.top, 2)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

// MARK: - Tool call bubble

struct ToolCallBubble: View {
    let event: ToolCallEvent
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header - always visible
            HStack(spacing: 6) {
                Image(systemName: statusIcon)
                    .font(JarvisTypography.smallCaption)
                    .foregroundStyle(statusColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text(event.name)
                        .font(JarvisTypography.codeFootnote)
                        .foregroundStyle(JarvisColors.textSecondary)
                    if let result = event.result {
                        Text(result.prefix(80))
                            .font(JarvisTypography.smallCaption)
                            .foregroundStyle(JarvisColors.textTertiary)
                            .lineLimit(isExpanded ? nil : 1)
                    } else {
                        HStack(spacing: 4) {
                            ProgressView().scaleEffect(0.5).frame(width: 10, height: 10)
                            Text("Running…")
                                .font(JarvisTypography.smallCaption)
                                .foregroundStyle(JarvisColors.textTertiary)
                        }
                    }
                }

                Spacer()

                if event.result != nil {
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(JarvisTypography.micro)
                        .foregroundStyle(JarvisColors.textTertiary)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if event.result != nil {
                withAnimation(JarvisAnimation.micro) { isExpanded.toggle() }
                }
            }

            // Expanded details
            if isExpanded, let result = event.result {
                Rectangle().fill(JarvisColors.separator).frame(height: 0.5).padding(.vertical, 4)
                ScrollView {
                    Text(result)
                        .font(JarvisTypography.timestamp)
                        .foregroundStyle(JarvisColors.textSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 200)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(JarvisColors.accent.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(JarvisColors.accent.opacity(0.1), lineWidth: 0.5)
                )
        )
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statusIcon: String {
        switch event.status {
        case .running, .pending: return "gearshape.arrow.triangle.2.circlepath"
        case .completed, .approved: return "checkmark.circle.fill"
        case .failed, .rejected: return "xmark.circle.fill"
        case .waitingApproval: return "hand.raised.fill"
        }
    }

    private var statusColor: Color {
        switch event.status {
        case .running, .pending: return JarvisColors.accent.opacity(0.7)
        case .completed, .approved: return JarvisColors.success.opacity(0.7)
        case .failed, .rejected: return JarvisColors.error.opacity(0.7)
        case .waitingApproval: return JarvisColors.warning.opacity(0.7)
        }
    }
}

// MARK: - Scroll offset tracking

private struct ScrollOffsetPreferenceKey: PreferenceKey {
    nonisolated(unsafe) static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct ScrollTopPreferenceKey: PreferenceKey {
    nonisolated(unsafe) static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

// MARK: - In-chat search bar

struct ChatSearchBar: View {
    @Binding var query: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(JarvisTypography.footnote)
                .foregroundStyle(JarvisColors.textTertiary)
            TextField("Search messages…", text: $query)
                .textFieldStyle(.plain)
                .font(JarvisTypography.caption)
                .foregroundStyle(JarvisColors.textPrimary)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(JarvisTypography.smallCaption)
                        .foregroundStyle(JarvisColors.textTertiary)
                }
                .buttonStyle(.plain)
            }
            Button(action: onDismiss) {
                Text("Done")
                    .font(JarvisTypography.captionMedium)
                    .foregroundStyle(JarvisColors.accent.opacity(0.8))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(JarvisColors.border)
        )
        .padding(.horizontal, 8)
        .padding(.top, 2)
    }
}
