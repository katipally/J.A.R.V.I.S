import AppKit
import Foundation
import SwiftUI

/// Drives the chat panel: current conversation, messages, streaming state.
@MainActor
final class ChatViewModel: ObservableObject {

    // MARK: - Published state

    @Published var messages: [Message] = []
    @Published var inputText: String = ""
    @Published private(set) var isStreaming: Bool = false
    @Published private(set) var streamingContent: String = ""
    @Published private(set) var streamingThinking: String = ""
    @Published private(set) var currentConversation: Conversation?
    @Published private(set) var conversations: [Conversation] = []
    @Published private(set) var errorMessage: String?
    @Published private(set) var isLoadingConversation: Bool = false

    // MARK: - Message Pagination
    @Published private(set) var isLoadingMore: Bool = false
    @Published private(set) var hasMoreMessages: Bool = false
    private static let messagePageLimit = 100
    private static let messagePageSize = 50
    private var totalMessageCount: Int = 0

    // MARK: - Streaming accumulator state
    @Published private(set) var pendingToolCalls: [ToolCallEvent] = []
    @Published private(set) var activePhases: [AgentPhase] = []
    @Published private(set) var currentThinkingBlocks: [ThinkingBlock] = []
    @Published private(set) var streamingTimelineItems: [TimelineItem] = []
    @Published private(set) var pendingHITLRequests: [HITLRequest] = []

    /// ID of the placeholder Message currently being streamed into.
    /// Used to update it in-place so there's no view swap on finalization.
    private(set) var streamingMessageId: String?

    // MARK: - Streaming first-event tracking
    @Published private(set) var hasReceivedFirstEvent: Bool = false

    // MARK: - Connection state
    @Published private(set) var connectionState: ConnectionStatusView.ConnectionState = .connected

    func setConnectionState(_ state: ConnectionStatusView.ConnectionState) {
        connectionState = state
    }

    // MARK: - Directory
    @Published var selectedDirectory: String?

    /// Set to true to trigger folder picker from views
    @Published var showDirectoryPicker: Bool = false

    /// Triggers the directory picker (called from breadcrumbs, new chat, etc.)
    func triggerDirectoryPicker() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Select"
        panel.message = "Choose the working directory for this conversation"
        panel.level = NSWindow.Level(.init(Int32(NSWindow.Level.mainMenu.rawValue) + 4))
        if let dir = selectedDirectory {
            panel.directoryURL = URL(fileURLWithPath: dir)
        }
        if panel.runModal() == .OK, let url = panel.url {
            selectedDirectory = url.path
            indexDirectory()
        }
    }

    // MARK: - Model selection (synced from SettingsManager)
    var selectedProvider: String { SettingsManager.shared.activeProvider }
    var selectedModel: String { SettingsManager.shared.activeModel }

    // MARK: - File Attachments
    @Published var attachedFiles: [String] = []

    func attachFiles(_ urls: [URL]) {
        for url in urls {
            let path = url.path
            if !attachedFiles.contains(path) {
                attachedFiles.append(path)
            }
        }
    }

    func removeAttachedFile(at index: Int) {
        guard attachedFiles.indices.contains(index) else { return }
        attachedFiles.remove(at: index)
    }

    func removeAttachedFile(path: String) {
        attachedFiles.removeAll { $0 == path }
    }

    // MARK: - File Index (for @mentions)
    @Published var directoryFiles: [String] = []
    private var fileIndexTask: Task<Void, Never>?

    func indexDirectory() {
        fileIndexTask?.cancel()
        guard let dir = selectedDirectory else {
            directoryFiles = []
            return
        }
        fileIndexTask = Task.detached(priority: .utility) { [weak self] in
            let url = URL(fileURLWithPath: dir)
            let fm = FileManager.default
            let skipDirs: Set<String> = [".git", "node_modules", ".build", "__pycache__", ".venv", "venv", ".DS_Store"]

            // Perform sync enumeration on background thread
            let files: [String] = {
                var result: [String] = []
                if let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
                    while let fileURL = enumerator.nextObject() as? URL {
                        let name = fileURL.lastPathComponent
                        if skipDirs.contains(name) {
                            enumerator.skipDescendants()
                            continue
                        }
                        let relativePath = fileURL.path.replacingOccurrences(of: dir + "/", with: "")
                        result.append(relativePath)
                    }
                }
                result.sort()
                return result
            }()

            await MainActor.run { [weak self] in
                self?.directoryFiles = files
            }
        }
    }

    func mentionSearch(query: String) -> [String] {
        guard !query.isEmpty else {
            return Array(directoryFiles.prefix(20))
        }
        let lower = query.lowercased()
        return directoryFiles.filter { $0.lowercased().contains(lower) }.prefix(20).map { $0 }
    }

    // MARK: - Editing
    @Published var editingMessageId: String?

    /// Status message for notch working display
    @Published var statusMessage: String?

    private var streamTask: Task<Void, Never>?
    private var healthCheckTask: Task<Void, Never>?
    private var titleGenerated: Bool = false

    // MARK: - Token Batching
    private var tokenBuffer: String = ""
    private var tokenFlushTask: Task<Void, Never>?
    private var thinkingBuffer: String = ""
    private var thinkingFlushTask: Task<Void, Never>?
    private var thinkingStartTime: Date?
    private var thinkingEndTime: Date?
    private var hasReceivedThinking: Bool = false

    // MARK: - State persistence keys
    private static let lastConversationKey = "jarvis.chat.lastConversationId"

    init() {}

    deinit {
        streamTask?.cancel()
        healthCheckTask?.cancel()
        tokenFlushTask?.cancel()
        thinkingFlushTask?.cancel()
    }

    // MARK: - Token Batching

    func appendStreamingToken(_ token: String) {
        tokenBuffer += token
        if tokenFlushTask == nil {
            tokenFlushTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(33))
                guard let self else { return }
                self.streamingContent += self.tokenBuffer
                #if DEBUG
                print("[Stream] flush: streamingContent=\(self.streamingContent.count) chars")
                #endif
                self.tokenBuffer = ""
                self.tokenFlushTask = nil
            }
        }
    }

    func appendStreamingThinking(_ token: String) {
        thinkingBuffer += token
        if thinkingFlushTask == nil {
            thinkingFlushTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(33))
                guard let self else { return }
                self.streamingThinking += self.thinkingBuffer
                self.thinkingBuffer = ""
                self.thinkingFlushTask = nil
            }
        }
    }

    private func flushTokenBuffers() {
        tokenFlushTask?.cancel()
        tokenFlushTask = nil
        if !tokenBuffer.isEmpty {
            streamingContent += tokenBuffer
            tokenBuffer = ""
        }
        thinkingFlushTask?.cancel()
        thinkingFlushTask = nil
        if !thinkingBuffer.isEmpty {
            streamingThinking += thinkingBuffer
            thinkingBuffer = ""
        }
    }

    private func resetThinkingState() {
        hasReceivedThinking = false
        thinkingStartTime = nil
        thinkingEndTime = nil
        hasReceivedFirstEvent = false
    }

    // MARK: - Health Check

    func checkBackendHealth() {
        healthCheckTask?.cancel()
        healthCheckTask = Task { [weak self] in
            do {
                let health = try await BackendService.shared.healthCheck()
                await MainActor.run {
                    self?.connectionState = health.status == "ok" ? .connected : .disconnected("Backend degraded")
                }
            } catch {
                await MainActor.run {
                    self?.connectionState = .disconnected("Backend unavailable")
                }
            }
        }
    }

    // MARK: - Message Pagination

    func loadMoreMessages() async {
        guard !isLoadingMore, hasMoreMessages,
              let conv = currentConversation else { return }
        isLoadingMore = true
        do {
            let full = try await BackendService.shared.getConversation(id: conv.id)
            let allMessages = full.messages ?? []
            let existingIds = Set(messages.map(\.id))
            let newMessages = allMessages.filter { !existingIds.contains($0.id) }
            if !newMessages.isEmpty {
                messages.insert(contentsOf: newMessages, at: 0)
            }
            hasMoreMessages = false // Simple: load all at once
        } catch {
            print("[ChatVM] Failed to load more messages: \(error)")
        }
        isLoadingMore = false
    }

    // MARK: - Conversations

    private static let conversationsPageSize = 50

    func loadConversations() async {
        do {
            conversations = try await BackendService.shared.listConversations(limit: Self.conversationsPageSize)
        } catch {
            print("[ChatVM] Failed to load conversations: \(error)")
        }
    }

    func restoreLastConversation() async {
        await loadConversations()
        if let lastId = UserDefaults.standard.string(forKey: Self.lastConversationKey),
           let conv = conversations.first(where: { $0.id == lastId }) {
            await selectConversation(conv)
        }
    }

    func newConversation(directory: String? = nil) async {
        streamTask?.cancel()
        flushTokenBuffers()
        currentConversation = nil
        messages = []
        inputText = ""
        editingMessageId = nil
        isStreaming = false
        streamingContent = ""
        streamingThinking = ""
        pendingToolCalls = []
        activePhases = []
        currentThinkingBlocks = []
        streamingTimelineItems = []
        pendingHITLRequests = []
        errorMessage = nil
        resetThinkingState()
        titleGenerated = false
        hasMoreMessages = false
        totalMessageCount = 0
        selectedDirectory = directory
        indexDirectory()
        persistCurrentConversation()

        // Always prompt for directory on new chat
        if selectedDirectory == nil {
            triggerDirectoryPicker()
        }
    }

    func selectConversation(_ conv: Conversation) async {
        do {
            isLoadingConversation = true
            let full = try await BackendService.shared.getConversation(id: conv.id)
            currentConversation = full
            selectedDirectory = full.directory
            indexDirectory()
            let allMessages = full.messages ?? []
            totalMessageCount = allMessages.count
            if allMessages.count > Self.messagePageLimit {
                messages = Array(allMessages.suffix(Self.messagePageLimit))
                hasMoreMessages = true
            } else {
                messages = allMessages
                hasMoreMessages = false
            }
            isLoadingConversation = false
            titleGenerated = true
            persistCurrentConversation()
        } catch {
            isLoadingConversation = false
            errorMessage = error.localizedDescription
        }
    }

    func deleteConversation(_ conv: Conversation) async {
        do {
            try await BackendService.shared.deleteConversation(id: conv.id)
            if currentConversation?.id == conv.id {
                currentConversation = nil
                messages = []
            }
            await loadConversations()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func renameConversation(_ conv: Conversation, to newTitle: String) async {
        do {
            try await BackendService.shared.updateConversation(id: conv.id, title: newTitle)
            if currentConversation?.id == conv.id {
                currentConversation?.title = newTitle
            }
            if let idx = conversations.firstIndex(where: { $0.id == conv.id }) {
                conversations[idx].title = newTitle
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Send Message (SSE Streaming)

    func sendMessage(text overrideText: String? = nil) {
        let fullText = (overrideText ?? inputText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !fullText.isEmpty else { return }
        guard selectedDirectory != nil else {
            errorMessage = "Please select a directory first"
            return
        }

        streamTask?.cancel()
        inputText = ""
        editingMessageId = nil
        let sentFileRefs = attachedFiles.isEmpty ? nil : attachedFiles
        attachedFiles = []

        // Optimistic user message
        let optimisticConvId = currentConversation?.id ?? "pending-\(UUID().uuidString)"
        let tempUserMsg = Message(
            id: UUID().uuidString,
            conversationId: optimisticConvId,
            role: .user,
            content: fullText,
            thinkingContent: nil,
            parentMessageId: nil,
            model: nil,
            siblingsCount: nil,
            siblingIndex: nil,
            createdAt: Date()
        )
        messages.append(tempUserMsg)

        isStreaming = true
        streamingContent = ""
        streamingThinking = ""
        pendingToolCalls = []
        activePhases = []
        currentThinkingBlocks = []
        streamingTimelineItems = []
        pendingHITLRequests = []
        errorMessage = nil
        resetThinkingState()

        // Insert a placeholder assistant message so the timeline view is
        // always rendered inside a MessageRow — no view swap on finalization.
        let placeholderId = "streaming-\(UUID().uuidString)"
        streamingMessageId = placeholderId
        let placeholder = Message(
            id: placeholderId,
            conversationId: optimisticConvId,
            role: .assistant,
            content: "",
            thinkingContent: nil,
            parentMessageId: nil,
            model: selectedModel,
            siblingsCount: nil,
            siblingIndex: nil,
            createdAt: Date(),
            isStreamingPlaceholder: true
        )
        messages.append(placeholder)

        streamTask = Task { [weak self] in
            guard let self else { return }

            // Auto-create conversation on first message
            if currentConversation == nil {
                do {
                    let conv = try await BackendService.shared.createConversation(
                        title: String(fullText.prefix(50)),
                        directory: selectedDirectory
                    )
                    currentConversation = conv
                } catch {
                    errorMessage = error.localizedDescription
                    isStreaming = false
                    messages.removeAll { $0.id == tempUserMsg.id }
                    return
                }
            }

            guard let convId = currentConversation?.id else {
                isStreaming = false
                messages.removeAll { $0.id == tempUserMsg.id }
                return
            }

            // Patch optimistic message with real conversation ID
            if let idx = messages.firstIndex(where: { $0.id == tempUserMsg.id }) {
                messages[idx] = Message(
                    id: tempUserMsg.id,
                    conversationId: convId,
                    role: .user,
                    content: fullText,
                    thinkingContent: nil,
                    parentMessageId: nil,
                    model: nil,
                    siblingsCount: nil,
                    siblingIndex: nil,
                    createdAt: tempUserMsg.createdAt
                )
            }

            // 1. POST /chat/send to trigger agent
            let request = ChatSendRequest(
                conversationId: convId,
                message: fullText,
                directory: selectedDirectory,
                modelProvider: selectedProvider,
                modelName: selectedModel,
                fileReferences: sentFileRefs
            )

            do {
                let sendResp = try await BackendService.shared.sendChat(request)
                #if DEBUG
                print("[Chat] ✅ POST /chat/send succeeded: convId=\(sendResp.conversationId), msgId=\(sendResp.messageId), status=\(sendResp.status)")
                #endif
            } catch {
                #if DEBUG
                print("[Chat] ❌ POST /chat/send FAILED: \(error)")
                #endif
                errorMessage = "Failed to send message: \(error.localizedDescription)"
                isStreaming = false
                return
            }

            // 2. Connect to SSE stream
            #if DEBUG
            print("[Chat] 🔌 Connecting to SSE stream for conversation: \(convId)")
            #endif
            do {
                var eventCount = 0
                for try await event in SSEService.shared.streamEvents(conversationId: convId) {
                    if Task.isCancelled {
                        #if DEBUG
                        print("[Chat] ⚠️ SSE stream task was cancelled after \(eventCount) events")
                        #endif
                        break
                    }
                    eventCount += 1
                    #if DEBUG
                    print("[Chat] 📨 SSE event #\(eventCount): type=\(event.type.rawValue), data=\(event.rawData.prefix(100))")
                    #endif
                    self.handleSSEEvent(event)
                }
                #if DEBUG
                print("[Chat] 🏁 SSE stream ended normally after \(eventCount) events")
                #endif
            } catch {
                #if DEBUG
                print("[Chat] ❌ SSE stream ERROR: \(error)")
                #endif
                if !Task.isCancelled {
                    errorMessage = "Stream error: \(error.localizedDescription)"
                }
            }

            // 3. Finalize
            flushTokenBuffers()
            if !Task.isCancelled {
                finalizeStreamingMessage()
            }
        }
    }

    // MARK: - SSE Event Handling

    /// Parse server timestamp from event data, falling back to client time.
    private func parseServerTimestamp(_ ts: String?) -> Date {
        guard let ts else { return Date() }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: ts) { return date }
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: ts) ?? Date()
    }

    private func handleSSEEvent(_ event: SSEStreamEvent) {
        let serverTS = parseServerTimestamp(event.data.ts)
        let source = event.data.source ?? "jarvis"

        #if DEBUG
        if event.type == .token {
            print("[SSE] token from \(source): \(event.data.content ?? "<nil>")")
        } else {
            print("[SSE] event: \(event.type.rawValue) source=\(source) seq=\(event.data.seq ?? -1)")
        }
        #endif

        switch event.type {
        case .status:
            hasReceivedFirstEvent = true
            let msg = event.data.message ?? event.data.content ?? "Working…"
            statusMessage = msg

        case .token:
            if let content = event.data.content {
                hasReceivedFirstEvent = true
                appendStreamingToken(content)
                if hasReceivedThinking && thinkingEndTime == nil {
                    thinkingEndTime = serverTS
                }
            }

        case .thinking:
            if let content = event.data.content {
                hasReceivedFirstEvent = true
                if !hasReceivedThinking {
                    hasReceivedThinking = true
                    thinkingStartTime = serverTS
                }
                appendStreamingThinking(content)

                let turnIndex = event.data.turn ?? 0
                if let idx = currentThinkingBlocks.firstIndex(where: { $0.turnIndex == turnIndex && !$0.isComplete }) {
                    currentThinkingBlocks[idx].content += content
                } else {
                    currentThinkingBlocks.append(ThinkingBlock(
                        id: UUID().uuidString,
                        turnIndex: turnIndex,
                        content: content,
                        isComplete: false,
                        timestamp: serverTS
                    ))
                }
            }

        case .toolCallStart:
            hasReceivedFirstEvent = true
            if let idx = currentThinkingBlocks.lastIndex(where: { !$0.isComplete }) {
                currentThinkingBlocks[idx].isComplete = true
            }
            let toolId = event.data.id ?? UUID().uuidString
            let toolName = event.data.tool ?? "tool"
            let inputStr: String = {
                if let inputDict = event.data.input {
                    let pairs = inputDict.map { "\($0.key): \($0.value)" }
                    return pairs.joined(separator: ", ")
                }
                return ""
            }()
            var tc = ToolCallEvent(name: toolName, input: inputStr, id: toolId)
            tc.startTimestamp = serverTS
            pendingToolCalls.append(tc)

            let label = synthesizeReasoningLabel(for: toolName, input: inputStr)
            streamingTimelineItems.append(.reasoning(id: UUID().uuidString, content: "[\(source)] \(label)", timestamp: serverTS))

        case .toolCallEnd:
            if let toolId = event.data.id,
               let idx = pendingToolCalls.firstIndex(where: { $0.id == toolId }) {
                pendingToolCalls[idx].result = event.data.outputSummary ?? event.data.content
                pendingToolCalls[idx].status = event.data.status == "error" ? .failed : .completed
                if let durationMs = event.data.durationMs {
                    pendingToolCalls[idx].durationSeconds = Double(durationMs) / 1000.0
                }
            } else if let lastIdx = pendingToolCalls.lastIndex(where: { $0.status == .running }) {
                pendingToolCalls[lastIdx].result = event.data.outputSummary ?? event.data.content
                pendingToolCalls[lastIdx].status = event.data.status == "error" ? .failed : .completed
                if let durationMs = event.data.durationMs {
                    pendingToolCalls[lastIdx].durationSeconds = Double(durationMs) / 1000.0
                }
            }

        case .toolCallProgress:
            if let toolId = event.data.id,
               let idx = pendingToolCalls.firstIndex(where: { $0.id == toolId }) {
                pendingToolCalls[idx].progressText = event.data.content
                pendingToolCalls[idx].progressPercent = event.data.percent
            }

        case .subagentStart:
            hasReceivedFirstEvent = true
            let agentName = event.data.agentType ?? event.data.source ?? "subagent"
            let task = event.data.task ?? ""
            streamingTimelineItems.append(.subagentStart(
                id: event.data.subagentId ?? UUID().uuidString,
                agent: agentName,
                task: task,
                timestamp: serverTS
            ))

        case .subagentEnd:
            let agentName = event.data.agentType ?? event.data.source ?? "subagent"
            let durationMs = event.data.durationMs ?? 0
            streamingTimelineItems.append(.subagentEnd(
                id: event.data.subagentId ?? UUID().uuidString,
                agent: agentName,
                durationMs: durationMs,
                timestamp: serverTS
            ))

        case .planUpdate:
            hasReceivedFirstEvent = true
            let plan = event.data.plan ?? [:]
            streamingTimelineItems.append(.planUpdate(
                id: UUID().uuidString,
                plan: plan,
                timestamp: serverTS
            ))

        case .hitlRequest:
            let hitlId = event.data.id ?? UUID().uuidString
            let request = HITLRequest(
                id: hitlId,
                hitlId: hitlId,
                toolCallId: event.data.toolCallId ?? "",
                toolName: event.data.tool ?? "unknown",
                toolInput: {
                    if let inputDict = event.data.input {
                        return inputDict.map { "\($0.key): \($0.value)" }.joined(separator: ", ")
                    }
                    return nil
                }(),
                dangerLevel: DangerLevel(rawValue: event.data.dangerLevel ?? "moderate") ?? .moderate,
                timestamp: serverTS
            )
            pendingHITLRequests.append(request)

        case .error:
            let msg = event.data.content ?? event.data.message ?? "Unknown error"
            errorMessage = msg
            streamingTimelineItems.append(.error(
                id: UUID().uuidString,
                message: msg,
                toolCallId: event.data.id,
                timestamp: serverTS
            ))

        case .done:
            for i in pendingToolCalls.indices where pendingToolCalls[i].status == .running {
                pendingToolCalls[i].status = .completed
            }
            for i in currentThinkingBlocks.indices where !currentThinkingBlocks[i].isComplete {
                currentThinkingBlocks[i].isComplete = true
            }

        case .heartbeat, .unknown:
            break
        }
    }

    // MARK: - Finalize Streaming Message

    private func finalizeStreamingMessage() {
        guard let convId = currentConversation?.id else { return }

        let hasContent = !streamingContent.isEmpty
            || !pendingToolCalls.isEmpty
            || !activePhases.isEmpty
            || !currentThinkingBlocks.isEmpty
            || !streamingTimelineItems.isEmpty
            || !streamingThinking.isEmpty

        if hasContent, let placeholderId = streamingMessageId,
           let idx = messages.firstIndex(where: { $0.id == placeholderId }) {
            let persistedTools: [PersistedToolCall]? = pendingToolCalls.isEmpty ? nil : pendingToolCalls.map { tc in
                PersistedToolCall(
                    id: tc.id,
                    toolName: tc.name,
                    toolInput: tc.input,
                    toolOutput: tc.result,
                    status: tc.status.rawValue,
                    dangerLevel: tc.dangerLevel,
                    timestamp: tc.startTimestamp ?? Date(),
                    progressText: tc.progressText,
                    durationSeconds: tc.durationSeconds
                )
            }

            let finalThinking = currentThinkingBlocks.map { block in
                var b = block
                b.isComplete = true
                return b
            }

            let thinkingDur: TimeInterval? = {
                guard let start = thinkingStartTime else { return nil }
                let end = thinkingEndTime ?? Date()
                return end.timeIntervalSince(start)
            }()

            // Build unified timeline
            var finalTimeline = streamingTimelineItems

            for phase in activePhases {
                if !finalTimeline.contains(where: {
                    if case .phase(let p) = $0 { return p.id == phase.id }
                    return false
                }) {
                    finalTimeline.append(.phase(phase))
                }
            }

            for block in finalThinking {
                if !finalTimeline.contains(where: {
                    if case .thinking(let t) = $0 { return t.id == block.id }
                    return false
                }) {
                    finalTimeline.append(.thinking(block))
                }
            }

            if let tools = persistedTools {
                for persisted in tools {
                    if !finalTimeline.contains(where: {
                        if case .toolCall(let t) = $0 { return t.id == persisted.id }
                        return false
                    }) {
                        finalTimeline.append(.toolCall(persisted))
                    }
                }
            }

            if !streamingContent.isEmpty {
                finalTimeline.append(.finalResponse(id: UUID().uuidString, content: streamingContent, timestamp: Date()))
            }

            finalTimeline.sort { $0.timestamp < $1.timestamp }

            // Update the placeholder message in-place — no view swap!
            messages[idx] = Message(
                id: placeholderId,
                conversationId: convId,
                role: .assistant,
                content: streamingContent,
                thinkingContent: streamingThinking.isEmpty ? nil : streamingThinking,
                parentMessageId: nil,
                model: selectedModel,
                siblingsCount: nil,
                siblingIndex: nil,
                createdAt: messages[idx].createdAt,
                toolCalls: persistedTools,
                phases: activePhases,
                thinkingBlocks: finalThinking.isEmpty ? nil : finalThinking,
                thinkingDuration: thinkingDur,
                timelineItems: finalTimeline.isEmpty ? nil : finalTimeline,
                isStreamingPlaceholder: false
            )
        } else if !hasContent, let placeholderId = streamingMessageId {
            // No content was generated — remove the empty placeholder
            messages.removeAll { $0.id == placeholderId }
        }

        isStreaming = false
        streamingMessageId = nil
        streamingContent = ""
        streamingThinking = ""
        pendingToolCalls = []
        activePhases = []
        currentThinkingBlocks = []
        streamingTimelineItems = []
        pendingHITLRequests = []
        resetThinkingState()
        Task { await loadConversations() }
        Task { await generateTitleIfNeeded() }
    }

    // MARK: - Stop Streaming

    func stopStreaming() {
        if let convId = currentConversation?.id {
            Task { try? await BackendService.shared.stopChat(conversationId: convId) }
        }
        streamTask?.cancel()
        streamTask = nil
        flushTokenBuffers()
        finalizeStreamingMessage()
    }

    // MARK: - HITL

    func approveHITL(_ request: HITLRequest) {
        if let idx = pendingHITLRequests.firstIndex(where: { $0.id == request.id }) {
            pendingHITLRequests[idx].status = .approved
        }
        guard let convId = currentConversation?.id else { return }
        Task {
            _ = try? await BackendService.shared.respondToHITL(
                conversationId: convId,
                toolCallId: request.toolCallId,
                hitlId: request.hitlId,
                approved: true
            )
        }
    }

    func rejectHITL(_ request: HITLRequest, feedback: String? = nil) {
        if let idx = pendingHITLRequests.firstIndex(where: { $0.id == request.id }) {
            pendingHITLRequests[idx].status = .rejected
        }
        guard let convId = currentConversation?.id else { return }
        Task {
            _ = try? await BackendService.shared.respondToHITL(
                conversationId: convId,
                toolCallId: request.toolCallId,
                hitlId: request.hitlId,
                approved: false,
                feedback: feedback
            )
        }
    }

    // MARK: - Reasoning Synthesis

    private func synthesizeReasoningLabel(for toolName: String, input: String?) -> String {
        let n = toolName.lowercased()
        switch n {
        case _ where n.contains("read"):
            return "Reading \(extractFileName(from: input))..."
        case _ where n.contains("write") || n.contains("edit"):
            return "Writing changes to \(extractFileName(from: input))..."
        case _ where n.contains("search") || n.contains("grep"):
            return "Searching codebase..."
        case _ where n.contains("run") || n.contains("exec") || n.contains("shell"):
            return "Running command..."
        case _ where n.contains("list") || n.contains("ls"):
            return "Listing files..."
        default:
            return "Executing \(toolName)..."
        }
    }

    private func extractFileName(from input: String?) -> String {
        guard let input = input else { return "file" }
        if let range = input.range(of: #"[^\s"']+\.\w+"#, options: .regularExpression) {
            return String(input[range]).components(separatedBy: "/").last ?? "file"
        }
        return "file"
    }

    // MARK: - Error

    func dismissError() {
        errorMessage = nil
    }

    func retryLastMessage() {
        guard let lastUserMsg = messages.last(where: { $0.role == .user }) else { return }
        errorMessage = nil
        inputText = lastUserMsg.content
        sendMessage()
    }

    // MARK: - AI Title Generation

    func generateTitleIfNeeded() async {
        guard !titleGenerated,
              let convId = currentConversation?.id,
              messages.contains(where: { $0.role == .assistant }) else { return }
        titleGenerated = true
        do {
            let newTitle = try await BackendService.shared.generateConversationTitle(id: convId)
            currentConversation?.title = newTitle
            if let idx = conversations.firstIndex(where: { $0.id == convId }) {
                conversations[idx].title = newTitle
            }
        } catch {
            // Non-critical
        }
    }

    // MARK: - State Persistence

    private func persistCurrentConversation() {
        if let id = currentConversation?.id {
            UserDefaults.standard.set(id, forKey: Self.lastConversationKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.lastConversationKey)
        }
    }
}
