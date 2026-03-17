import SwiftUI
import Combine

/// Collapsible thinking block — collapsed by default, tap header to expand.
/// Shows "Thinking…" while streaming, "Thought for Xs" when done.
/// Uses server timestamps for accurate duration.
struct InlineThinkingView: View {
    let content: String
    let isStreaming: Bool
    let turnIndex: Int
    var serverStartTime: Date?

    @State private var isExpanded: Bool = false
    @State private var displayedDuration: TimeInterval = 0

    private let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    // MARK: Body

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            thinkingHeader
            if isExpanded {
                thinkingContent
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: isExpanded)
        .onReceive(timer) { _ in
            if isStreaming, let start = serverStartTime {
                displayedDuration = Date().timeIntervalSince(start)
            }
        }
        .onChange(of: isStreaming) { _, streaming in
            if !streaming, let start = serverStartTime {
                displayedDuration = Date().timeIntervalSince(start)
            }
        }
    }

    // MARK: - Header (tappable)

    private var thinkingHeader: some View {
        Button(action: { isExpanded.toggle() }) {
            HStack(spacing: JarvisSpacing.xs) {
                Image(systemName: "brain")
                    .font(JarvisTypography.smallCaption)
                    .foregroundStyle(JarvisColors.phasePlanning)
                    .symbolEffect(.pulse, isActive: isStreaming)

                Text(headerTitle)
                    .font(JarvisTypography.footnoteMedium)
                    .foregroundStyle(JarvisColors.phasePlanning)

                if displayedDuration > 0 {
                    Text(formattedDuration)
                        .font(JarvisTypography.timestamp)
                        .foregroundStyle(JarvisColors.textTertiary)
                        .contentTransition(.numericText())
                }

                Spacer()

                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(JarvisColors.textTertiary)
            }
            .padding(.horizontal, JarvisSpacing.sm)
            .padding(.vertical, JarvisSpacing.xs)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(JarvisColors.phasePlanning.opacity(0.06))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Content (shown when expanded)

    private var thinkingContent: some View {
        ScrollView {
            Text(content)
                .font(.system(size: 12, design: .monospaced))
                .italic()
                .foregroundStyle(JarvisColors.textSecondary.opacity(0.7))
                .lineSpacing(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
        .frame(maxHeight: 300)
        .padding(JarvisSpacing.sm)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(JarvisColors.surface)
        )
    }

    // MARK: - Helpers

    private var headerTitle: String {
        isStreaming ? "Thinking…" : "Thought for \(formattedDuration)"
    }

    private var formattedDuration: String {
        let secs = Int(displayedDuration)
        if secs < 60 {
            return "\(secs)s"
        }
        return "\(secs / 60)m \(secs % 60)s"
    }
}
