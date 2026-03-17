import Foundation

// MARK: - Agent Phase

/// Represents a discrete phase in an agent's execution flow (e.g. planning, searching).
struct AgentPhase: Identifiable, Codable, Sendable {
    let id: String
    let phase: String   // "planning", "searching", "executing", "verifying", "summarizing", "responding"
    let label: String   // human-readable label
    var isActive: Bool = true
    var startTime: Date = Date()
    var endTime: Date? = nil

    var duration: TimeInterval? {
        guard let end = endTime else { return nil }
        return end.timeIntervalSince(startTime)
    }

    var elapsed: TimeInterval {
        Date().timeIntervalSince(startTime)
    }

    enum CodingKeys: String, CodingKey {
        case id, phase, label
        case isActive   = "is_active"
        case startTime  = "start_time"
        case endTime    = "end_time"
    }
}

// MARK: - Turn-Indexed Thinking

/// A block of thinking content associated with a specific turn index.
struct ThinkingBlock: Identifiable, Codable, Sendable {
    let id: String
    let turnIndex: Int
    var content: String
    var isComplete: Bool = false
    var timestamp: Date?

    enum CodingKeys: String, CodingKey {
        case id, content, timestamp
        case turnIndex  = "turn_index"
        case isComplete = "is_complete"
    }
}

// MARK: - Conversation

struct Conversation: Identifiable, Codable, Hashable, Sendable {
    let id: String
    var title: String
    let modelProvider: String?
    let modelName: String?
    var isPinned: Bool
    var isArchived: Bool
    let createdAt: Date
    var updatedAt: Date
    var messages: [Message]?
    let directory: String?

    enum CodingKeys: String, CodingKey {
        case id, title, messages, directory
        case modelProvider = "model_provider"
        case modelName     = "model_name"
        case isPinned      = "is_pinned"
        case isArchived    = "is_archived"
        case createdAt     = "created_at"
        case updatedAt     = "updated_at"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = (try? c.decode(String.self, forKey: .title)) ?? "New Conversation"
        modelProvider = try c.decodeIfPresent(String.self, forKey: .modelProvider)
        modelName = try c.decodeIfPresent(String.self, forKey: .modelName)
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        isArchived = try c.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        createdAt = (try? c.decode(Date.self, forKey: .createdAt)) ?? Date()
        updatedAt = (try? c.decode(Date.self, forKey: .updatedAt)) ?? Date()
        messages = try c.decodeIfPresent([Message].self, forKey: .messages)
        directory = try c.decodeIfPresent(String.self, forKey: .directory)
    }

    init(
        id: String,
        title: String,
        modelProvider: String? = nil,
        modelName: String? = nil,
        isPinned: Bool = false,
        isArchived: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        messages: [Message]? = nil,
        directory: String? = nil
    ) {
        self.id = id
        self.title = title
        self.modelProvider = modelProvider
        self.modelName = modelName
        self.isPinned = isPinned
        self.isArchived = isArchived
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.messages = messages
        self.directory = directory
    }

    static func == (lhs: Conversation, rhs: Conversation) -> Bool {
        lhs.id == rhs.id && lhs.updatedAt == rhs.updatedAt
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(updatedAt)
    }
}

struct Message: Identifiable, Codable, Hashable, Equatable, Sendable {
    let id: String
    let conversationId: String
    let role: MessageRole
    let content: String
    let thinkingContent: String?
    let parentMessageId: String?
    let model: String?
    let siblingsCount: Int?
    let siblingIndex: Int?
    let createdAt: Date
    let fileAttachments: [FileAttachment]?
    let toolCalls: [PersistedToolCall]?
    let tokenCount: Int?
    let responseTimeMs: Int?
    var phases: [AgentPhase]?
    var thinkingBlocks: [ThinkingBlock]?
    var thinkingDuration: TimeInterval?
    var timelineItems: [TimelineItem]?
    /// Whether this message was produced by a stopped (cancelled) generation.
    var wasStopped: Bool
    /// True while this message is being actively streamed into.
    var isStreamingPlaceholder: Bool

    /// Lightweight equality: compare by ID and content hash to help SwiftUI skip re-renders.
    static func == (lhs: Message, rhs: Message) -> Bool {
        lhs.id == rhs.id
            && lhs.role == rhs.role
            && lhs.content == rhs.content
            && lhs.thinkingContent == rhs.thinkingContent
            && lhs.toolCalls?.count == rhs.toolCalls?.count
            && lhs.phases?.count == rhs.phases?.count
            && lhs.thinkingBlocks?.count == rhs.thinkingBlocks?.count
            && lhs.thinkingDuration == rhs.thinkingDuration
            && lhs.timelineItems?.count == rhs.timelineItems?.count
            && lhs.wasStopped == rhs.wasStopped
            && lhs.isStreamingPlaceholder == rhs.isStreamingPlaceholder
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(content)
    }

    init(
        id: String,
        conversationId: String,
        role: MessageRole,
        content: String,
        thinkingContent: String?,
        parentMessageId: String? = nil,
        model: String?,
        siblingsCount: Int? = nil,
        siblingIndex: Int? = nil,
        createdAt: Date,
        fileAttachments: [FileAttachment]? = nil,
        toolCalls: [PersistedToolCall]? = nil,
        tokenCount: Int? = nil,
        responseTimeMs: Int? = nil,
        phases: [AgentPhase]? = nil,
        thinkingBlocks: [ThinkingBlock]? = nil,
        thinkingDuration: TimeInterval? = nil,
        timelineItems: [TimelineItem]? = nil,
        wasStopped: Bool = false,
        isStreamingPlaceholder: Bool = false
    ) {
        self.id = id
        self.conversationId = conversationId
        self.role = role
        self.content = content
        self.thinkingContent = thinkingContent
        self.parentMessageId = parentMessageId
        self.model = model
        self.siblingsCount = siblingsCount
        self.siblingIndex = siblingIndex
        self.createdAt = createdAt
        self.fileAttachments = fileAttachments
        self.toolCalls = toolCalls
        self.tokenCount = tokenCount
        self.responseTimeMs = responseTimeMs
        self.phases = phases
        self.thinkingBlocks = thinkingBlocks
        self.thinkingDuration = thinkingDuration
        self.timelineItems = timelineItems
        self.wasStopped = wasStopped
        self.isStreamingPlaceholder = isStreamingPlaceholder
    }

    enum CodingKeys: String, CodingKey {
        case id, role, content, model
        case conversationId   = "conversation_id"
        case thinkingContent  = "thinking_content"
        case parentMessageId  = "parent_message_id"
        case siblingsCount    = "siblings_count"
        case siblingIndex     = "sibling_index"
        case createdAt        = "created_at"
        case fileAttachments  = "file_attachments"
        case toolCalls        = "tool_calls"
        case tokenCount       = "token_count"
        case responseTimeMs   = "response_time_ms"
        case phases
        case thinkingBlocks   = "thinking_blocks"
        case thinkingDuration = "thinking_duration"
        case timelineItems    = "timeline_items"
        case wasStopped       = "was_stopped"
        case isStreamingPlaceholder = "is_streaming_placeholder"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        conversationId = (try? c.decode(String.self, forKey: .conversationId)) ?? ""
        role = try c.decode(MessageRole.self, forKey: .role)
        content = (try? c.decode(String.self, forKey: .content)) ?? ""
        thinkingContent = try c.decodeIfPresent(String.self, forKey: .thinkingContent)
        parentMessageId = try c.decodeIfPresent(String.self, forKey: .parentMessageId)
        model = try c.decodeIfPresent(String.self, forKey: .model)
        siblingsCount = try c.decodeIfPresent(Int.self, forKey: .siblingsCount)
        siblingIndex = try c.decodeIfPresent(Int.self, forKey: .siblingIndex)
        createdAt = (try? c.decode(Date.self, forKey: .createdAt)) ?? Date()
        fileAttachments = try c.decodeIfPresent([FileAttachment].self, forKey: .fileAttachments)
        toolCalls = (try? c.decodeIfPresent([PersistedToolCall].self, forKey: .toolCalls)) ?? nil
        tokenCount = try c.decodeIfPresent(Int.self, forKey: .tokenCount)
        responseTimeMs = try c.decodeIfPresent(Int.self, forKey: .responseTimeMs)
        phases = (try? c.decodeIfPresent([AgentPhase].self, forKey: .phases)) ?? nil
        thinkingBlocks = (try? c.decodeIfPresent([ThinkingBlock].self, forKey: .thinkingBlocks)) ?? nil
        thinkingDuration = try c.decodeIfPresent(TimeInterval.self, forKey: .thinkingDuration)
        timelineItems = (try? c.decodeIfPresent([TimelineItem].self, forKey: .timelineItems)) ?? nil
        wasStopped = (try? c.decode(Bool.self, forKey: .wasStopped)) ?? false
        isStreamingPlaceholder = (try? c.decode(Bool.self, forKey: .isStreamingPlaceholder)) ?? false
    }
}

/// Tool call data persisted in the database (returned when loading conversations).
struct PersistedToolCall: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let toolName: String
    let toolInput: String
    let toolOutput: String?
    let status: String
    let dangerLevel: String?
    var diffData: String?    // unified diff string for file tool operations
    var filePath: String?    // file path for file operations
    var language: String?    // language of the diff content
    var timestamp: Date?
    var progressText: String?     // live progress description (e.g. "Reading file…")
    var durationSeconds: Double?  // elapsed seconds for completed calls

    enum CodingKeys: String, CodingKey {
        case id, status, timestamp, language
        case toolName        = "tool_name"
        case toolInput       = "tool_input"
        case toolOutput      = "tool_output"
        case dangerLevel     = "danger_level"
        case diffData        = "diff_data"
        case filePath        = "file_path"
        case progressText    = "progress_text"
        case durationSeconds = "duration_seconds"
    }

    init(id: String, toolName: String, toolInput: String, toolOutput: String?, status: String, dangerLevel: String?,
         diffData: String? = nil, filePath: String? = nil, language: String? = nil, timestamp: Date? = nil,
         progressText: String? = nil, durationSeconds: Double? = nil) {
        self.id = id
        self.toolName = toolName
        self.toolInput = toolInput
        self.toolOutput = toolOutput
        self.status = status
        self.dangerLevel = dangerLevel
        self.diffData = diffData
        self.filePath = filePath
        self.language = language
        self.timestamp = timestamp
        self.progressText = progressText
        self.durationSeconds = durationSeconds
    }

    /// Extra key for backend's alternate field name ("name" instead of "tool_name")
    private enum AltKeys: String, CodingKey {
        case name
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString

        // Backend may return "tool_name" or "name" depending on the endpoint
        if let tn = try? c.decode(String.self, forKey: .toolName) {
            toolName = tn
        } else {
            let alt = try decoder.container(keyedBy: AltKeys.self)
            toolName = (try? alt.decode(String.self, forKey: .name)) ?? "unknown"
        }

        toolOutput = try c.decodeIfPresent(String.self, forKey: .toolOutput)
        status = (try? c.decode(String.self, forKey: .status)) ?? "completed"
        dangerLevel = try c.decodeIfPresent(String.self, forKey: .dangerLevel)
        diffData = try c.decodeIfPresent(String.self, forKey: .diffData)
        filePath = try c.decodeIfPresent(String.self, forKey: .filePath)
        language = try c.decodeIfPresent(String.self, forKey: .language)
        timestamp = try c.decodeIfPresent(Date.self, forKey: .timestamp)
        progressText = try c.decodeIfPresent(String.self, forKey: .progressText)
        durationSeconds = try c.decodeIfPresent(Double.self, forKey: .durationSeconds)
        // toolInput can be a JSON object or string — normalize to string
        if let str = try? c.decode(String.self, forKey: .toolInput) {
            toolInput = str
        } else if let dict = try? c.decode([String: String].self, forKey: .toolInput) {
            if let data = try? JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted]),
               let s = String(data: data, encoding: .utf8) {
                toolInput = s
            } else {
                toolInput = "\(dict)"
            }
        } else {
            toolInput = ""
        }
    }

    /// Convert to ToolCallResult for display in ToolResultCard.
    func toResult() -> ToolCallResult {
        let tcStatus: ToolCallStatus = switch status {
        case "completed": .completed
        case "failed": .failed
        case "running": .running
        case "rejected": .rejected
        case "waitingApproval", "waiting_approval": .waitingApproval
        default: .completed
        }
        return ToolCallResult(
            id: id,
            toolName: toolName,
            input: toolInput,
            output: toolOutput,
            status: tcStatus,
            durationMs: nil,
            dangerLevel: DangerLevel(rawValue: dangerLevel ?? "safe") ?? .safe
        )
    }

    /// Convert to a ToolCallEvent for display in CompactToolCallView.
    func toToolCallEvent() -> ToolCallEvent {
        var event = ToolCallEvent(name: toolName, input: toolInput, id: id)
        event.result = toolOutput
        event.dangerLevel = dangerLevel
        event.diffData = diffData
        event.filePath = filePath
        event.language = language
        event.progressText = progressText
        event.durationSeconds = durationSeconds
        event.startTimestamp = timestamp
        event.status = switch status {
        case "completed": .completed
        case "failed": .failed
        case "running": .running
        case "rejected": .rejected
        case "waitingApproval", "waiting_approval": .waitingApproval
        default: .completed
        }
        return event
    }
}

// MARK: - Unified Timeline Item

/// Unified timeline entry for both streaming and finalized messages.
enum TimelineItem: Identifiable, Sendable {
    case phase(AgentPhase)
    case thinking(ThinkingBlock)
    case toolCall(PersistedToolCall)
    case reasoning(id: String, content: String, timestamp: Date)
    case turnDivider(id: String, turnIndex: Int, timestamp: Date)
    case hitlRequest(id: String, toolName: String, toolInput: String, dangerLevel: String?, timestamp: Date)
    case subagentStart(id: String, agent: String, task: String, timestamp: Date)
    case subagentEnd(id: String, agent: String, durationMs: Int, timestamp: Date)
    case planUpdate(id: String, plan: [String: String], timestamp: Date)
    case error(id: String, message: String, toolCallId: String?, timestamp: Date)
    case finalResponse(id: String, content: String, timestamp: Date)

    var id: String {
        switch self {
        case .phase(let p): return "phase-\(p.id)"
        case .thinking(let t): return "think-\(t.id)"
        case .toolCall(let t): return "tool-\(t.id)"
        case .reasoning(let id, _, _): return "reason-\(id)"
        case .turnDivider(let id, _, _): return "turn-\(id)"
        case .hitlRequest(let id, _, _, _, _): return "hitl-\(id)"
        case .subagentStart(let id, _, _, _): return "substart-\(id)"
        case .subagentEnd(let id, _, _, _): return "subend-\(id)"
        case .planUpdate(let id, _, _): return "plan-\(id)"
        case .error(let id, _, _, _): return "error-\(id)"
        case .finalResponse(let id, _, _): return "final-\(id)"
        }
    }

    var timestamp: Date {
        switch self {
        case .phase(let p): return p.startTime
        case .thinking(let t): return t.timestamp ?? Date()
        case .toolCall(let t): return t.timestamp ?? Date()
        case .reasoning(_, _, let t): return t
        case .turnDivider(_, _, let t): return t
        case .hitlRequest(_, _, _, _, let t): return t
        case .subagentStart(_, _, _, let t): return t
        case .subagentEnd(_, _, _, let t): return t
        case .planUpdate(_, _, let t): return t
        case .error(_, _, _, let t): return t
        case .finalResponse(_, _, let t): return t
        }
    }
}

extension TimelineItem: Codable {
    private enum ItemType: String, Codable {
        case phase, thinking, toolCall, reasoning, turnDivider, hitlRequest, subagentStart, subagentEnd, planUpdate, error, finalResponse
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case phase, thinkingBlock, persistedToolCall
        case id, content, turnIndex, toolName, toolInput, dangerLevel, message, toolCallId, timestamp
        case agent, task, durationMs, plan
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .phase(let p):
            try container.encode(ItemType.phase, forKey: .type)
            try container.encode(p, forKey: .phase)
        case .thinking(let t):
            try container.encode(ItemType.thinking, forKey: .type)
            try container.encode(t, forKey: .thinkingBlock)
        case .toolCall(let t):
            try container.encode(ItemType.toolCall, forKey: .type)
            try container.encode(t, forKey: .persistedToolCall)
        case .reasoning(let id, let content, let ts):
            try container.encode(ItemType.reasoning, forKey: .type)
            try container.encode(id, forKey: .id)
            try container.encode(content, forKey: .content)
            try container.encode(ts, forKey: .timestamp)
        case .turnDivider(let id, let turnIndex, let ts):
            try container.encode(ItemType.turnDivider, forKey: .type)
            try container.encode(id, forKey: .id)
            try container.encode(turnIndex, forKey: .turnIndex)
            try container.encode(ts, forKey: .timestamp)
        case .hitlRequest(let id, let toolName, let toolInput, let dangerLevel, let ts):
            try container.encode(ItemType.hitlRequest, forKey: .type)
            try container.encode(id, forKey: .id)
            try container.encode(toolName, forKey: .toolName)
            try container.encode(toolInput, forKey: .toolInput)
            try container.encodeIfPresent(dangerLevel, forKey: .dangerLevel)
            try container.encode(ts, forKey: .timestamp)
        case .subagentStart(let id, let agent, let task, let ts):
            try container.encode(ItemType.subagentStart, forKey: .type)
            try container.encode(id, forKey: .id)
            try container.encode(agent, forKey: .agent)
            try container.encode(task, forKey: .task)
            try container.encode(ts, forKey: .timestamp)
        case .subagentEnd(let id, let agent, let durationMs, let ts):
            try container.encode(ItemType.subagentEnd, forKey: .type)
            try container.encode(id, forKey: .id)
            try container.encode(agent, forKey: .agent)
            try container.encode(durationMs, forKey: .durationMs)
            try container.encode(ts, forKey: .timestamp)
        case .planUpdate(let id, let plan, let ts):
            try container.encode(ItemType.planUpdate, forKey: .type)
            try container.encode(id, forKey: .id)
            try container.encode(plan, forKey: .plan)
            try container.encode(ts, forKey: .timestamp)
        case .error(let id, let message, let toolCallId, let ts):
            try container.encode(ItemType.error, forKey: .type)
            try container.encode(id, forKey: .id)
            try container.encode(message, forKey: .message)
            try container.encodeIfPresent(toolCallId, forKey: .toolCallId)
            try container.encode(ts, forKey: .timestamp)
        case .finalResponse(let id, let content, let ts):
            try container.encode(ItemType.finalResponse, forKey: .type)
            try container.encode(id, forKey: .id)
            try container.encode(content, forKey: .content)
            try container.encode(ts, forKey: .timestamp)
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(ItemType.self, forKey: .type)
        switch type {
        case .phase:
            self = .phase(try container.decode(AgentPhase.self, forKey: .phase))
        case .thinking:
            self = .thinking(try container.decode(ThinkingBlock.self, forKey: .thinkingBlock))
        case .toolCall:
            self = .toolCall(try container.decode(PersistedToolCall.self, forKey: .persistedToolCall))
        case .reasoning:
            self = .reasoning(
                id: try container.decode(String.self, forKey: .id),
                content: try container.decode(String.self, forKey: .content),
                timestamp: try container.decode(Date.self, forKey: .timestamp)
            )
        case .turnDivider:
            self = .turnDivider(
                id: try container.decode(String.self, forKey: .id),
                turnIndex: try container.decode(Int.self, forKey: .turnIndex),
                timestamp: try container.decode(Date.self, forKey: .timestamp)
            )
        case .hitlRequest:
            self = .hitlRequest(
                id: try container.decode(String.self, forKey: .id),
                toolName: try container.decode(String.self, forKey: .toolName),
                toolInput: try container.decode(String.self, forKey: .toolInput),
                dangerLevel: try container.decodeIfPresent(String.self, forKey: .dangerLevel),
                timestamp: try container.decode(Date.self, forKey: .timestamp)
            )
        case .subagentStart:
            self = .subagentStart(
                id: try container.decode(String.self, forKey: .id),
                agent: try container.decode(String.self, forKey: .agent),
                task: try container.decode(String.self, forKey: .task),
                timestamp: try container.decode(Date.self, forKey: .timestamp)
            )
        case .subagentEnd:
            self = .subagentEnd(
                id: try container.decode(String.self, forKey: .id),
                agent: try container.decode(String.self, forKey: .agent),
                durationMs: try container.decode(Int.self, forKey: .durationMs),
                timestamp: try container.decode(Date.self, forKey: .timestamp)
            )
        case .planUpdate:
            self = .planUpdate(
                id: try container.decode(String.self, forKey: .id),
                plan: (try? container.decode([String: String].self, forKey: .plan)) ?? [:],
                timestamp: try container.decode(Date.self, forKey: .timestamp)
            )
        case .error:
            self = .error(
                id: try container.decode(String.self, forKey: .id),
                message: try container.decode(String.self, forKey: .message),
                toolCallId: try container.decodeIfPresent(String.self, forKey: .toolCallId),
                timestamp: try container.decode(Date.self, forKey: .timestamp)
            )
        case .finalResponse:
            self = .finalResponse(
                id: try container.decode(String.self, forKey: .id),
                content: try container.decode(String.self, forKey: .content),
                timestamp: try container.decode(Date.self, forKey: .timestamp)
            )
        }
    }
}

enum MessageRole: String, Codable, Hashable, Sendable {
    case user
    case assistant
    case system
    case developer
    case tool
}

// MARK: - API requests / responses

struct CreateConversationRequest: Encodable, Sendable {
    let title: String
    let modelProvider: String?
    let modelName: String?
    let directory: String?

    enum CodingKeys: String, CodingKey {
        case title, directory
        case modelProvider = "model_provider"
        case modelName     = "model_name"
    }
}

struct ChatSendRequest: Encodable, Sendable {
    let conversationId: String
    let message: String
    let directory: String?
    let modelProvider: String?
    let modelName: String?
    let fileReferences: [String]?

    enum CodingKeys: String, CodingKey {
        case conversationId = "conversation_id"
        case message, directory
        case modelProvider = "model_provider"
        case modelName = "model_name"
        case fileReferences = "file_references"
    }
}

struct ChatSendResponse: Decodable, Sendable {
    let conversationId: String
    let messageId: String
    let status: String

    enum CodingKeys: String, CodingKey {
        case conversationId = "conversation_id"
        case messageId = "message_id"
        case status
    }
}


// MARK: - Stream events

enum StreamEventType: String, Codable, Sendable {
    case token
    case thinking
    case status
    case toolCallStart = "tool_call_start"
    case toolCallEnd = "tool_call_end"
    case toolCallProgress = "tool_call_progress"
    case subagentStart = "subagent_start"
    case subagentEnd = "subagent_end"
    case hitlRequest = "hitl_request"
    case planUpdate = "plan_update"
    case error
    case done
    case heartbeat
    case unknown

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = StreamEventType(rawValue: raw) ?? .unknown
    }
}

struct StreamEvent: Codable, Sendable {
    let type: StreamEventType
    let data: StreamEventData?

    enum CodingKeys: String, CodingKey {
        case type, data
    }

    /// Convenience accessors for common fields
    var content: String? { data?.content }
    var messageId: String? { data?.messageId }
}

struct StreamEventData: Codable, Sendable {
    let content: String?
    let message: String?
    let messageId: String?
    let status: String?
    let source: String?
    let turn: Int?
    let id: String?
    let tool: String?
    let toolCallId: String?
    let input: [String: String]?
    let outputSummary: String?
    let durationMs: Int?
    let task: String?
    let percent: Int?
    let toolCallCount: Int?
    let tokenCount: Int?
    let dangerLevel: String?

    // Server timestamp & sequence (every event has these)
    let ts: String?
    let seq: Int?

    // Subagent fields
    let subagentId: String?
    let agentType: String?
    let resultSummary: String?

    // Plan fields
    let plan: [String: String]?

    enum CodingKeys: String, CodingKey {
        case content, message, status, source, turn, id, tool, input, task, percent, plan, ts, seq
        case messageId       = "message_id"
        case toolCallId      = "tool_call_id"
        case outputSummary   = "output_summary"
        case durationMs      = "duration_ms"
        case toolCallCount   = "tool_call_count"
        case tokenCount      = "token_count"
        case dangerLevel     = "danger_level"
        case subagentId      = "subagent_id"
        case agentType       = "agent_type"
        case resultSummary   = "result_summary"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        content = try container.decodeIfPresent(String.self, forKey: .content)
        message = try container.decodeIfPresent(String.self, forKey: .message)
        messageId = try container.decodeIfPresent(String.self, forKey: .messageId)
        status = try container.decodeIfPresent(String.self, forKey: .status)
        source = try container.decodeIfPresent(String.self, forKey: .source)
        turn = try container.decodeIfPresent(Int.self, forKey: .turn)
        id = try container.decodeIfPresent(String.self, forKey: .id)
        tool = try container.decodeIfPresent(String.self, forKey: .tool)
        toolCallId = try container.decodeIfPresent(String.self, forKey: .toolCallId)
        input = try container.decodeIfPresent([String: String].self, forKey: .input)
        outputSummary = try container.decodeIfPresent(String.self, forKey: .outputSummary)
        durationMs = try container.decodeIfPresent(Int.self, forKey: .durationMs)
        task = try container.decodeIfPresent(String.self, forKey: .task)
        percent = try container.decodeIfPresent(Int.self, forKey: .percent)
        toolCallCount = try container.decodeIfPresent(Int.self, forKey: .toolCallCount)
        tokenCount = try container.decodeIfPresent(Int.self, forKey: .tokenCount)
        dangerLevel = try container.decodeIfPresent(String.self, forKey: .dangerLevel)
        ts = try container.decodeIfPresent(String.self, forKey: .ts)
        seq = try container.decodeIfPresent(Int.self, forKey: .seq)
        subagentId = try container.decodeIfPresent(String.self, forKey: .subagentId)
        agentType = try container.decodeIfPresent(String.self, forKey: .agentType)
        resultSummary = try container.decodeIfPresent(String.self, forKey: .resultSummary)
        plan = try container.decodeIfPresent([String: String].self, forKey: .plan)
    }
}

// MARK: - Tool Call Events (streaming accumulator)

/// Lightweight tool call event used during streaming. Converted to ToolCallResult for display.
struct ToolCallEvent: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    var input: String
    var result: String?
    var status: ToolCallStatus = .running
    var dangerLevel: String?
    var progressText: String?     // live progress description
    var progressPercent: Int?     // progress percentage (0–100)
    var diffData: String?         // unified diff for file operations
    var filePath: String?         // file path for file operations
    var language: String?         // language of the diff content
    var durationSeconds: Double?  // elapsed seconds for completed calls
    var startTimestamp: Date?     // when the tool call started (for elapsed timer)

    /// Lightweight equality: compare by ID and status to help SwiftUI skip re-renders.
    static func == (lhs: ToolCallEvent, rhs: ToolCallEvent) -> Bool {
        lhs.id == rhs.id && lhs.status == rhs.status && lhs.result == rhs.result
    }

    init(name: String, input: String, id: String? = nil) {
        self.id = id ?? UUID().uuidString
        self.name = name
        self.input = input
    }

    /// Convert to a ToolCallResult for display in ToolResultCard.
    func toResult() -> ToolCallResult {
        ToolCallResult(
            id: id,
            toolName: name,
            input: input,
            output: result,
            status: status,
            durationMs: nil,
            dangerLevel: DangerLevel(rawValue: dangerLevel ?? "safe") ?? .safe
        )
    }
}
