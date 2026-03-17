import SwiftUI

/// Status of a tool call execution.
enum ToolCallStatus: String, Sendable {
    case pending
    case running
    case completed
    case failed
    case approved
    case rejected
    case waitingApproval

    var icon: String {
        switch self {
        case .pending: return "clock"
        case .running: return "arrow.triangle.2.circlepath"
        case .completed: return "checkmark.circle.fill"
        case .failed: return "xmark.circle.fill"
        case .approved: return "hand.thumbsup.fill"
        case .rejected: return "hand.thumbsdown.fill"
        case .waitingApproval: return "hand.raised.fill"
        }
    }

    var color: Color {
        switch self {
        case .pending: return .secondary
        case .running: return .blue
        case .completed: return .green
        case .failed: return .red
        case .approved: return .green
        case .rejected: return .orange
        case .waitingApproval: return .yellow
        }
    }

    var label: String {
        switch self {
        case .pending: return "Pending"
        case .running: return "Running..."
        case .completed: return "Completed"
        case .failed: return "Failed"
        case .approved: return "Approved"
        case .rejected: return "Rejected"
        case .waitingApproval: return "Awaiting Approval"
        }
    }
}

/// Model for a tool call result displayed in chat.
struct ToolCallResult: Identifiable, Sendable {
    let id: String
    let toolName: String
    let input: String?
    let output: String?
    let status: ToolCallStatus
    let durationMs: Int?
    let dangerLevel: DangerLevel?
}

/// Expandable tool result card — shows tool name, status, and expandable input/output.
struct ToolResultCard: View {
    let result: ToolCallResult

    @State private var isExpanded = false
    @State private var showInput = true
    @State private var showOutput = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header — always visible
            Button {
                withAnimation(JarvisAnimation.quick) {
                    isExpanded.toggle()
                }
            } label: {
                headerView
            }
            .buttonStyle(.plain)

            // Expandable content
            if isExpanded {
                expandedContent
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(result.status.color.opacity(0.04))
                .overlay(.ultraThinMaterial.opacity(0.5))
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(result.status.color.opacity(0.15), lineWidth: 0.5)
        )
        .padding(.horizontal, 12)
        .padding(.vertical, 2)
    }

    // MARK: - Header

    private var headerView: some View {
        HStack(spacing: 8) {
            // Status indicator
            Group {
                if result.status == .running {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.7)
                } else {
                    Image(systemName: result.status.icon)
                        .font(JarvisTypography.caption)
                        .foregroundStyle(result.status.color)
                }
            }
            .frame(width: 16, height: 16)

            // Tool name
            Text(result.toolName)
                .font(JarvisTypography.codeFootnote)
                .foregroundStyle(.primary)
                .lineLimit(1)

            // Status label
            Text(result.status.label)
                .font(JarvisTypography.captionMedium)
                .foregroundStyle(result.status.color)

            Spacer()

            // Duration
            if let ms = result.durationMs {
                Text(formatDuration(ms))
                    .font(JarvisTypography.timestamp)
                    .foregroundStyle(.tertiary)
            }

            // Danger badge
            if let danger = result.dangerLevel, danger != .safe {
                Circle()
                    .fill(danger.color)
                    .frame(width: 6, height: 6)
            }

            // Expand chevron
            Image(systemName: "chevron.right")
                .font(JarvisTypography.micro)
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    // MARK: - Expanded Content

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()
                .padding(.horizontal, 10)

            // Input section
            if let input = result.input, !input.isEmpty {
                collapsibleSection(
                    title: "Input",
                    content: input,
                    isShown: $showInput
                )
            }

            // Output section
            if let output = result.output, !output.isEmpty {
                collapsibleSection(
                    title: "Output",
                    content: output,
                    isShown: $showOutput
                )
            }
        }
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private func collapsibleSection(
        title: String,
        content: String,
        isShown: Binding<Bool>
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(JarvisAnimation.micro) {
                    isShown.wrappedValue.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.right")
                        .font(JarvisTypography.micro)
                        .rotationEffect(.degrees(isShown.wrappedValue ? 90 : 0))

                    Text(title)
                        .font(JarvisTypography.captionMedium)
                        .textCase(.uppercase)

                    Spacer()

                    // Copy button
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(content, forType: .string)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(JarvisTypography.micro)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tertiary)
                }
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)

            if isShown.wrappedValue {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(content)
                        .font(JarvisTypography.timestamp)
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 200)
                .padding(8)
                .background(JarvisColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
    }

    private func formatDuration(_ ms: Int) -> String {
        if ms < 1000 {
            return "\(ms)ms"
        } else {
            let seconds = Double(ms) / 1000.0
            return String(format: "%.1fs", seconds)
        }
    }
}
