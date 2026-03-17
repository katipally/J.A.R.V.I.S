import SwiftUI

// MARK: - Agent Timeline View

/// Sequential timeline showing the AI agent's thinking, tool calls, and responses.
/// Uses the canonical `TimelineItem` model from ConversationModel.swift.
struct AgentTimelineView: View {
    let items: [TimelineItem]
    let isStreaming: Bool
    let isFinalized: Bool

    var onToolCallTap: ((String) -> Void)?
    var onHITLApprove: ((String) -> Void)?
    var onHITLReject: ((String) -> Void)?
    var onRetryToolCall: ((String) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Track current subagent nesting for indentation
    private var subagentNesting: [String] {
        // Extract active subagent names from items for nesting context
        var active: [String] = []
        for item in items {
            if case .subagentStart(_, let agent, _, _) = item {
                active.append(agent)
            } else if case .subagentEnd(_, let agent, _, _) = item {
                active.removeAll { $0 == agent }
            }
        }
        return active
    }

    // MARK: Body

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let nestLevel = nestingLevel(at: index)
                HStack(alignment: .top, spacing: JarvisSpacing.sm + 2) {
                    // Timeline rail (dot + connector line)
                    timelineRail(for: item)

                    // Always expanded — no collapsing
                    timelineContent(for: item)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(reduceMotion ? .opacity : .asymmetric(
                            insertion: .opacity.combined(with: .offset(y: 8)),
                            removal: .opacity
                        ))
                }
                .padding(.leading, CGFloat(nestLevel) * 16) // Indent for subagent nesting
                .padding(.vertical, JarvisSpacing.xxxs)
                .animation(
                    isStreaming && !reduceMotion
                        ? JarvisAnimation.standard.delay(Double(index) * 0.03)
                        : nil,
                    value: items.count
                )
            }
        }
        .padding(.leading, JarvisSpacing.xxs)
        .animation(JarvisAnimation.standard, value: items.count)
    }

    /// Calculate nesting level at a given index based on subagentStart/End pairs
    private func nestingLevel(at index: Int) -> Int {
        var level = 0
        for i in 0..<index {
            if case .subagentStart = items[i] { level += 1 }
            else if case .subagentEnd = items[i] { level = max(0, level - 1) }
        }
        // subagentEnd itself should be at the parent level
        if case .subagentEnd = items[index] { level = max(0, level - 1) }
        return level
    }

    // MARK: - Timeline Rail

    @ViewBuilder
    private func timelineRail(for item: TimelineItem) -> some View {
        VStack(spacing: 0) {
            if case .turnDivider = item {
                // No dot for dividers
                Color.clear.frame(width: 6, height: 6)
            } else {
                Circle()
                    .fill(dotColor(for: item))
                    .frame(width: 6, height: 6)
                    .shadow(color: isItemActive(item) ? dotColor(for: item).opacity(0.6) : .clear, radius: 4)
            }

            // Connector line (skip for last item)
            if item.id != items.last?.id {
                Rectangle()
                    .fill(Color.secondary.opacity(0.2))
                    .frame(width: 2)
                    .frame(maxHeight: .infinity)
            }
        }
        .frame(width: 16)
        .padding(.top, JarvisSpacing.xxs)
    }

    private func dotColor(for item: TimelineItem) -> Color {
        switch item {
        case .phase(let p):
            if p.isActive { return JarvisColors.accent }
            return JarvisColors.phaseColor(for: p.phase)
        case .thinking(let t):
            return t.isComplete ? JarvisColors.phasePlanning : JarvisColors.accent
        case .toolCall(let tc):
            switch tc.status {
            case "failed":    return JarvisColors.error
            case "completed": return JarvisColors.success
            default:          return .orange
            }
        case .reasoning:                return JarvisColors.textTertiary
        case .turnDivider:              return .clear
        case .hitlRequest:              return JarvisColors.warning
        case .planUpdate:               return JarvisColors.accent.opacity(0.8)
        case .error:                    return JarvisColors.error
        case .finalResponse:            return JarvisColors.textPrimary
        case .subagentStart:            return JarvisColors.accent
        case .subagentEnd:              return JarvisColors.accent.opacity(0.6)
        }
    }

    private func isItemActive(_ item: TimelineItem) -> Bool {
        guard isStreaming else { return false }
        switch item {
        case .phase(let p):          return p.isActive
        case .thinking(let t):       return !t.isComplete
        case .toolCall(let tc):      return tc.status == "running"
        default:                     return false
        }
    }

    // MARK: - Expanded Content

    @ViewBuilder
    private func timelineContent(for item: TimelineItem) -> some View {
        switch item {
        case .phase(let p):
            PhaseHeaderView(
                phase: p.phase,
                label: p.label,
                isActive: p.isActive,
                elapsed: p.duration ?? (p.isActive ? p.elapsed : nil)
            )

        case .thinking(let block):
            InlineThinkingView(
                content: block.content,
                isStreaming: !block.isComplete,
                turnIndex: block.turnIndex,
                serverStartTime: block.timestamp
            )

        case .toolCall(let tc):
            CompactToolCallView(toolCall: tc.toToolCallEvent(), isLive: isStreaming)
                .onTapGesture { onToolCallTap?(tc.id) }

        case .reasoning(_, let content, _):
            Text(content)
                .font(.system(size: 12))
                .italic()
                .foregroundStyle(.secondary)
                .padding(.vertical, JarvisSpacing.xxxs)

        case .turnDivider(_, let turnIndex, _):
            HStack(spacing: JarvisSpacing.sm) {
                Rectangle()
                    .fill(Color.secondary.opacity(0.2))
                    .frame(height: 1)
                Text("Turn \(turnIndex)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                Rectangle()
                    .fill(Color.secondary.opacity(0.2))
                    .frame(height: 1)
            }
            .padding(.vertical, JarvisSpacing.xs)

        case .hitlRequest(let id, let toolName, let toolInput, let dangerLevel, _):
            VStack(alignment: .leading, spacing: JarvisSpacing.sm) {
                HStack(spacing: JarvisSpacing.xs) {
                    Image(systemName: "hand.raised.fill")
                        .foregroundStyle(JarvisColors.warning)
                    Text("Approval Required")
                        .font(JarvisTypography.footnoteMedium)
                        .foregroundStyle(JarvisColors.textPrimary)
                    Spacer()
                    if let danger = dangerLevel {
                        Text(danger.uppercased())
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(dangerColor(danger))
                            .clipShape(Capsule())
                    }
                }

                // Tool name and input preview
                VStack(alignment: .leading, spacing: 4) {
                    Text(toolName)
                        .font(JarvisTypography.toolName)
                        .foregroundStyle(JarvisColors.textPrimary)
                    if !toolInput.isEmpty {
                        Text(toolInput.prefix(200))
                            .font(JarvisTypography.codeSmall)
                            .foregroundStyle(JarvisColors.textTertiary)
                            .lineLimit(3)
                    }
                }
                .padding(JarvisSpacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(JarvisColors.surface)
                )

                // Action buttons
                HStack(spacing: JarvisSpacing.sm) {
                    if let approve = onHITLApprove {
                        Button { approve(id) } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark")
                                Text("Approve")
                            }
                            .font(JarvisTypography.footnoteMedium)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(JarvisColors.success)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    if let reject = onHITLReject {
                        Button { reject(id) } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "xmark")
                                Text("Deny")
                            }
                            .font(JarvisTypography.footnoteMedium)
                            .foregroundStyle(JarvisColors.textSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(JarvisColors.textSecondary.opacity(0.1))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(JarvisSpacing.sm + 2)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(JarvisColors.warning.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(JarvisColors.warning.opacity(0.2), lineWidth: 1)
            )

        case .error(_, let message, let toolCallId, _):
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: JarvisSpacing.xs) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(JarvisColors.error)
                        .font(JarvisTypography.footnote)
                    Text("Error")
                        .font(JarvisTypography.footnoteMedium)
                        .foregroundStyle(JarvisColors.error)
                    Spacer()
                    if let tcId = toolCallId, let retry = onRetryToolCall {
                        Button { retry(tcId) } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.clockwise")
                                Text("Retry")
                            }
                            .font(JarvisTypography.captionMedium)
                            .foregroundStyle(JarvisColors.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Always show full error (no collapsing)
                Text(message)
                    .font(JarvisTypography.codeSmall)
                    .foregroundStyle(JarvisColors.error.opacity(0.8))
                    .textSelection(.enabled)
                    .padding(JarvisSpacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(JarvisColors.error.opacity(0.05))
                    )
            }
            .padding(JarvisSpacing.sm)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(JarvisColors.error.opacity(0.03))
            )

        case .finalResponse(_, let content, _):
            MarkdownTextView(content: content, isStreaming: isStreaming)
                .padding(.top, JarvisSpacing.sm)

        case .subagentStart(_, let agent, let task, _):
            HStack(spacing: JarvisSpacing.xs) {
                Image(systemName: "cpu")
                    .font(JarvisTypography.footnoteMedium)
                    .foregroundStyle(JarvisColors.accent)
                Text(agentDisplayName(agent))
                    .font(JarvisTypography.footnoteMedium)
                    .foregroundStyle(JarvisColors.accent)
                if !task.isEmpty {
                    Text("— \(task)")
                        .font(JarvisTypography.footnote)
                        .foregroundStyle(JarvisColors.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, JarvisSpacing.sm)
            .padding(.vertical, JarvisSpacing.xs)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(JarvisColors.accent.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(JarvisColors.accent.opacity(0.15), lineWidth: 1)
            )

        case .subagentEnd(_, let agent, let durationMs, _):
            HStack(spacing: JarvisSpacing.xs) {
                Image(systemName: "checkmark.circle")
                    .font(JarvisTypography.footnote)
                    .foregroundStyle(JarvisColors.success)
                Text("\(agentDisplayName(agent)) completed")
                    .font(JarvisTypography.footnote)
                    .foregroundStyle(JarvisColors.textSecondary)
                if durationMs > 0 {
                    Text(formatDuration(Double(durationMs) / 1000.0))
                        .font(JarvisTypography.timestamp)
                        .foregroundStyle(JarvisColors.textTertiary)
                }
                Spacer()
            }
            .padding(.horizontal, JarvisSpacing.sm)
            .padding(.vertical, JarvisSpacing.xxs)

        case .planUpdate(_, let plan, _):
            VStack(alignment: .leading, spacing: JarvisSpacing.xxs) {
                HStack(spacing: JarvisSpacing.xs) {
                    Image(systemName: "list.bullet.clipboard")
                        .font(JarvisTypography.footnote)
                        .foregroundStyle(JarvisColors.accent)
                    Text("Plan Updated")
                        .font(JarvisTypography.footnote.weight(.medium))
                        .foregroundStyle(JarvisColors.textPrimary)
                }
                ForEach(Array(plan.sorted(by: { $0.key < $1.key })), id: \.key) { key, value in
                    Text("• \(key): \(value)")
                        .font(JarvisTypography.footnote)
                        .foregroundStyle(JarvisColors.textSecondary)
                        .lineLimit(2)
                }
            }
            .padding(.horizontal, JarvisSpacing.sm)
            .padding(.vertical, JarvisSpacing.xxs)
        }
    }

    // MARK: - Helpers

    private func formatDuration(_ t: TimeInterval) -> String {
        if t < 1 { return String(format: "%dms", Int(t * 1000)) }
        return String(format: "%.1fs", t)
    }

    private func dangerColor(_ level: String) -> Color {
        switch level.lowercased() {
        case "high", "critical": return JarvisColors.error
        case "medium":           return .orange
        default:                 return JarvisColors.warning
        }
    }

    private func agentDisplayName(_ agent: String) -> String {
        // DeepAgents uses dynamic subagent names — show them nicely
        if agent.contains(":") {
            return "🤖 \(agent.components(separatedBy: ":").last ?? agent)"
        }
        switch agent {
        case "jarvis":   return "🧠 Jarvis"
        case "subagent": return "🤖 Subagent"
        default:         return "🤖 \(agent)"
        }
    }
}

// MARK: - Blinking Cursor

struct BlinkingCursorView: View {
    @State private var isVisible = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        RoundedRectangle(cornerRadius: 1)
            .fill(JarvisColors.accent)
            .frame(width: 2, height: 14)
            .opacity(isVisible ? 1 : 0)
            .animation(
                reduceMotion ? .none : .easeInOut(duration: 0.5).repeatForever(autoreverses: true),
                value: isVisible
            )
            .onAppear { if !reduceMotion { isVisible = false } }
    }
}
