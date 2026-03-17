import SwiftUI

/// Compact single-line tool call card, expandable to show input/output details.
struct CompactToolCallView: View {
    let toolCall: ToolCallEvent
    let isLive: Bool

    @State private var isExpanded: Bool = false
    @State private var isHovered: Bool = false
    @State private var showInput: Bool = true
    @State private var showOutput: Bool = true
    @State private var showCompletionFlash: Bool = false
    @State private var flashResetTask: Task<Void, Never>?

    // MARK: Body

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerRow
            if isLive, toolCall.status == .running, let progress = toolCall.progressText {
                progressRow(progress)
            }
            if isExpanded {
                expandedContent
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovered ? JarvisColors.separator : .clear)
        )
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(JarvisColors.border, lineWidth: 0.5)
        )
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(JarvisColors.success.opacity(showCompletionFlash ? 0.15 : 0))
                .animation(JarvisAnimation.flash, value: showCompletionFlash)
        )
        .onHover { hovering in isHovered = hovering }
        .onChange(of: toolCall.status) { _, newStatus in
            if newStatus == .completed {
                showCompletionFlash = true
                flashResetTask?.cancel()
                flashResetTask = Task {
                    try? await Task.sleep(for: .milliseconds(600))
                    guard !Task.isCancelled else { return }
                    showCompletionFlash = false
                }
            }
        }
        .animation(JarvisAnimation.micro, value: isHovered)
    }

    // MARK: - Header Row

    private var headerRow: some View {
        Button {
            withAnimation(JarvisAnimation.quick) { isExpanded.toggle() }
        } label: {
            HStack(spacing: JarvisSpacing.xs) {
                statusIcon
                    .frame(width: 14, height: 14)

                Text(toolCall.name)
                    .font(JarvisTypography.toolName)
                    .foregroundStyle(JarvisColors.textPrimary)
                    .lineLimit(1)

                Text("·")
                    .foregroundStyle(JarvisColors.textTertiary)

                Text(inputPreview)
                    .font(JarvisTypography.smallCaption)
                    .foregroundStyle(JarvisColors.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer()

                if let duration = formattedDuration {
                    Text(duration)
                        .font(JarvisTypography.timestamp)
                        .foregroundStyle(JarvisColors.textTertiary)
                }

                Image(systemName: "chevron.right")
                    .font(JarvisTypography.micro)
                    .foregroundStyle(JarvisColors.textTertiary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
            }
            .padding(.horizontal, JarvisSpacing.sm)
            .padding(.vertical, JarvisSpacing.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Status Icon

    @ViewBuilder
    private var statusIcon: some View {
        switch toolCall.status {
        case .running:
            ProgressView()
                .controlSize(.mini)
                .scaleEffect(0.7)
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .font(JarvisTypography.footnote)
                .foregroundStyle(JarvisColors.success)
        case .failed:
            Image(systemName: "xmark.circle.fill")
                .font(JarvisTypography.footnote)
                .foregroundStyle(JarvisColors.error)
        case .waitingApproval:
            Image(systemName: "clock.fill")
                .font(JarvisTypography.footnote)
                .foregroundStyle(JarvisColors.warning)
        default:
            Image(systemName: toolCall.status.icon)
                .font(JarvisTypography.footnote)
                .foregroundStyle(toolCall.status.color)
        }
    }

    // MARK: - Progress Row

    private func progressRow(_ text: String) -> some View {
        HStack(spacing: JarvisSpacing.xs) {
            Text(text)
                .font(JarvisTypography.codeSmall)
                .foregroundStyle(JarvisColors.textTertiary)
                .lineLimit(1)
            Spacer()
            if let ts = toolCall.startTimestamp {
                TimeElapsedView(since: ts)
            }
        }
        .padding(.horizontal, JarvisSpacing.sm)
        .padding(.bottom, JarvisSpacing.xxs)
    }

    // MARK: - Expanded Content

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()
                .overlay(JarvisColors.separator)
                .padding(.horizontal, JarvisSpacing.sm)

            // Input section
            if !toolCall.input.isEmpty {
                codeSection(
                    title: "Input",
                    content: toolCall.input,
                    isShown: $showInput
                )
            }

            // Output section
            if let output = toolCall.result, !output.isEmpty {
                codeSection(
                    title: "Output",
                    content: output,
                    isShown: $showOutput
                )
            }

            // Show diff view if diff data is available
            if let diffData = toolCall.diffData {
                InlineDiffView(
                    diff: diffData,
                    filePath: toolCall.filePath,
                    language: toolCall.language
                )
                .padding(.horizontal, JarvisSpacing.sm)
                .padding(.top, JarvisSpacing.sm)
            }
        }
        .padding(.bottom, JarvisSpacing.sm)
    }

    // MARK: - Code Section

    @ViewBuilder
    private func codeSection(
        title: String,
        content: String,
        isShown: Binding<Bool>
    ) -> some View {
        VStack(alignment: .leading, spacing: JarvisSpacing.xxs) {
            Button {
                withAnimation(JarvisAnimation.quick) { isShown.wrappedValue.toggle() }
            } label: {
                HStack(spacing: JarvisSpacing.xxs) {
                    Image(systemName: "chevron.right")
                        .font(JarvisTypography.micro)
                        .rotationEffect(.degrees(isShown.wrappedValue ? 90 : 0))

                    Text(title)
                        .font(JarvisTypography.captionMedium)
                        .textCase(.uppercase)

                    Spacer()

                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(content, forType: .string)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(JarvisTypography.micro)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(JarvisColors.textTertiary)
                }
                .foregroundStyle(JarvisColors.textSecondary)
            }
            .buttonStyle(.plain)

            if isShown.wrappedValue {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(content)
                        .font(JarvisTypography.codeSmall)
                        .foregroundStyle(JarvisColors.textPrimary)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 200)
                .padding(JarvisSpacing.sm)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(JarvisColors.surface)
                )
            }
        }
        .padding(.horizontal, JarvisSpacing.sm)
        .padding(.top, JarvisSpacing.sm)
    }

    // MARK: - Helpers

    /// Extracts the first meaningful argument from the tool input as a preview.
    private var inputPreview: String {
        let trimmed = toolCall.input.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("{"), let value = extractFirstJSONValue(trimmed) {
            return value.count <= 50 ? value : String(value.prefix(50)) + "…"
        }
        if trimmed.count <= 50 { return trimmed }
        return String(trimmed.prefix(50)) + "…"
    }

    private func extractFirstJSONValue(_ json: String) -> String? {
        guard let colonIdx = json.firstIndex(of: ":") else { return nil }
        let afterColon = json[json.index(after: colonIdx)...]
            .trimmingCharacters(in: .whitespaces)
        if afterColon.hasPrefix("\"") {
            let content = afterColon.dropFirst()
            if let endQuote = content.firstIndex(of: "\"") {
                return String(content[content.startIndex..<endQuote])
            }
        }
        return nil
    }

    /// Format tool call progress percentage into an estimated duration string.
    private var formattedDuration: String? {
        if let secs = toolCall.durationSeconds {
            return secs < 1
                ? String(format: "%dms", Int(secs * 1000))
                : String(format: "%.1fs", secs)
        }
        if let pct = toolCall.progressPercent, pct > 0, pct < 100 {
            return "\(pct)%"
        }
        return nil
    }
}
