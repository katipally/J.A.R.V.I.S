import SwiftUI

/// Danger level classification for tool calls requiring HITL approval.
enum DangerLevel: String, Sendable {
    case safe
    case moderate
    case dangerous

    var color: Color {
        switch self {
        case .safe: return .green
        case .moderate: return .orange
        case .dangerous: return .red
        }
    }

    var icon: String {
        switch self {
        case .safe: return "checkmark.shield"
        case .moderate: return "exclamationmark.triangle"
        case .dangerous: return "xmark.shield"
        }
    }

    var label: String {
        switch self {
        case .safe: return "Safe"
        case .moderate: return "Needs Review"
        case .dangerous: return "Dangerous"
        }
    }
}

/// Model for a pending HITL approval request.
struct HITLRequest: Identifiable, Sendable {
    let id: String
    let hitlId: String
    let toolCallId: String
    let toolName: String
    let toolInput: String?
    let dangerLevel: DangerLevel
    let timestamp: Date
    var status: HITLStatus = .pending

    enum HITLStatus: Sendable {
        case pending
        case approved
        case rejected
        case timedOut
    }
}

/// HITL Approval Card — compact inline card for agent action approval.
struct HITLApprovalCard: View {
    let request: HITLRequest
    let onApprove: () -> Void
    let onReject: (String?) -> Void

    @State private var isExpanded = false
    @State private var feedback = ""
    @State private var showFeedback = false
    @State private var timeRemaining: Int = 300
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if request.status == .pending {
                pendingCard
            } else {
                resolvedCard
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(JarvisColors.surface)
        )
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(
                topLeadingRadius: 8,
                bottomLeadingRadius: 8,
                bottomTrailingRadius: 0,
                topTrailingRadius: 0
            )
            .fill(accentBorderColor)
            .frame(width: 3)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(JarvisColors.border, lineWidth: 1)
        )
        .opacity(request.status == .pending ? 1 : 0.7)
        .padding(.horizontal, JarvisSpacing.md)
        .padding(.vertical, JarvisSpacing.xxs)
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }

    // MARK: - Pending Card

    private var pendingCard: some View {
        VStack(alignment: .leading, spacing: JarvisSpacing.sm) {
            // Row 1 – icon, tool name, danger dot, chevron
            HStack(spacing: JarvisSpacing.xs) {
                Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                    .font(JarvisTypography.bodyLargeMedium)
                    .foregroundStyle(JarvisColors.warning)

                Text(request.toolName)
                    .font(JarvisTypography.toolName)
                    .foregroundStyle(JarvisColors.textPrimary)

                dangerDot

                Spacer(minLength: 0)

                if request.toolInput != nil {
                    Button {
                        withAnimation(JarvisAnimation.quick) {
                            isExpanded.toggle()
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(JarvisTypography.micro)
                            .foregroundStyle(JarvisColors.textTertiary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .animation(JarvisAnimation.quick, value: isExpanded)
                    }
                    .buttonStyle(.plain)
                }
            }

            // Row 2 – brief description (first line of params)
            if let input = request.toolInput, !input.isEmpty, !isExpanded {
                Text(input)
                    .font(JarvisTypography.caption)
                    .foregroundStyle(JarvisColors.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            // Expanded detail
            if isExpanded {
                expandedDetail
            }

            // Feedback field
            if showFeedback {
                feedbackField
            }

            // Row 3 – action buttons + countdown
            HStack(spacing: JarvisSpacing.sm) {
                HITLActionButton(
                    label: "⌘Y Approve",
                    style: .approve,
                    action: onApprove
                )

                HITLActionButton(
                    label: showFeedback ? "⌘N Confirm Reject" : "⌘N Reject",
                    style: .reject,
                    action: {
                        if showFeedback {
                            onReject(feedback.isEmpty ? nil : feedback)
                        } else {
                            withAnimation(JarvisAnimation.quick) {
                                showFeedback = true
                                isExpanded = true
                            }
                        }
                    }
                )

                Spacer(minLength: 0)

                // Countdown
                HStack(spacing: 3) {
                    Image(systemName: "clock")
                        .font(JarvisTypography.micro)
                    Text("\(timeRemaining / 60):\(String(format: "%02d", timeRemaining % 60))")
                        .font(JarvisTypography.timestamp)
                }
                .foregroundStyle(JarvisColors.textTertiary)
            }
        }
        .padding(JarvisSpacing.md)
    }

    // MARK: - Expanded Detail

    private var expandedDetail: some View {
        VStack(alignment: .leading, spacing: JarvisSpacing.xxs) {
            Text("PARAMETERS")
                .font(JarvisTypography.micro)
                .foregroundStyle(JarvisColors.textTertiary)

            if let input = request.toolInput, !input.isEmpty {
                ScrollView {
                    Text(input)
                        .font(JarvisTypography.codeSmall)
                        .foregroundStyle(JarvisColors.textSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 120)
                .padding(JarvisSpacing.sm)
                .background(JarvisColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    // MARK: - Feedback Field

    private var feedbackField: some View {
        VStack(alignment: .leading, spacing: JarvisSpacing.xxs) {
            Text("Feedback (optional)")
                .font(JarvisTypography.micro)
                .foregroundStyle(JarvisColors.textTertiary)

            TextField("Tell the agent why…", text: $feedback)
                .textFieldStyle(.plain)
                .font(JarvisTypography.codeSmall)
                .padding(JarvisSpacing.sm)
                .background(JarvisColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    // MARK: - Resolved Card

    private var resolvedCard: some View {
        HStack(spacing: JarvisSpacing.xs) {
            resolvedIcon
            resolvedText
            Spacer(minLength: 0)
            Text(request.toolName)
                .font(JarvisTypography.toolName)
                .foregroundStyle(JarvisColors.textTertiary)
        }
        .padding(JarvisSpacing.md)
    }

    @ViewBuilder
    private var resolvedIcon: some View {
        switch request.status {
        case .approved:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(JarvisColors.success)
                .font(JarvisTypography.bodyLarge)
        case .rejected:
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(JarvisColors.error)
                .font(JarvisTypography.bodyLarge)
        case .timedOut:
            Image(systemName: "clock.badge.xmark")
                .foregroundStyle(JarvisColors.textTertiary)
                .font(JarvisTypography.bodyLarge)
        case .pending:
            EmptyView()
        }
    }

    @ViewBuilder
    private var resolvedText: some View {
        switch request.status {
        case .approved:
            Text("Approved")
                .font(JarvisTypography.footnoteMedium)
                .foregroundStyle(JarvisColors.success)
        case .rejected:
            Text("Rejected")
                .font(JarvisTypography.footnoteMedium)
                .foregroundStyle(JarvisColors.error)
        case .timedOut:
            Text("Timed Out")
                .font(JarvisTypography.footnoteMedium)
                .foregroundStyle(JarvisColors.textTertiary)
        case .pending:
            EmptyView()
        }
    }

    // MARK: - Helpers

    private var dangerDot: some View {
        Circle()
            .fill(request.dangerLevel.color)
            .frame(width: 6, height: 6)
    }

    private var accentBorderColor: Color {
        switch request.status {
        case .pending:  return JarvisColors.warning
        case .approved: return JarvisColors.success
        case .rejected: return JarvisColors.error
        case .timedOut: return JarvisColors.textTertiary
        }
    }
}

// MARK: - HITL Action Button

private struct HITLActionButton: View {
    enum Style { case approve, reject }

    let label: String
    let style: Style
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(JarvisTypography.footnoteMedium)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(backgroundFill)
                .foregroundStyle(foregroundColor)
                .clipShape(Capsule())
                .animation(JarvisAnimation.micro, value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }

    private var backgroundFill: Color {
        switch style {
        case .approve:
            return isHovered ? JarvisColors.accent.opacity(0.25) : JarvisColors.accent.opacity(0.15)
        case .reject:
            return isHovered ? JarvisColors.border : JarvisColors.separator
        }
    }

    private var foregroundColor: Color {
        switch style {
        case .approve: return .blue
        case .reject:  return JarvisColors.textSecondary
        }
    }
}
