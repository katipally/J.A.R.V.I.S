import SwiftUI

/// Collapsible "Thought for Xs" header shown above final assistant messages
struct ThinkingHeaderView: View {
    let thinkingContent: String
    let thinkingBlocks: [ThinkingBlock]?
    let duration: TimeInterval?

    @State private var isExpanded: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header button
            Button {
                withAnimation(JarvisAnimation.snappy) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: JarvisSpacing.xs) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(JarvisTypography.captionMedium)
                        .foregroundStyle(JarvisColors.textTertiary)
                        .frame(width: 12)

                    Text(headerText)
                        .font(JarvisTypography.caption)
                        .foregroundStyle(JarvisColors.textSecondary)
                }
                .padding(.vertical, JarvisSpacing.xs)
                .padding(.horizontal, JarvisSpacing.sm)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Expanded content
            if isExpanded {
                ScrollView {
                    Text(combinedThinking)
                        .font(JarvisTypography.codeSmall)
                        .foregroundStyle(JarvisColors.textSecondary)
                        .textSelection(.enabled)
                        .padding(JarvisSpacing.md)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 200)
                .background(JarvisColors.surfaceSecondary.opacity(0.5))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, JarvisSpacing.sm)
                .padding(.bottom, JarvisSpacing.sm)
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .move(edge: .top)),
                    removal: .opacity
                ))
            }
        }
    }

    private var headerText: String {
        if let dur = duration, dur > 0 {
            let seconds = Int(dur)
            return "Thought for \(seconds)s"
        }
        return "Thinking"
    }

    private var combinedThinking: String {
        if let blocks = thinkingBlocks, !blocks.isEmpty {
            return blocks.map(\.content).joined(separator: "\n\n")
        }
        return thinkingContent
    }
}
