import SwiftUI

/// Collapsible reasoning/chain-of-thought block.
/// Collapsed: shows last few words in a single line as a preview.
/// Expanded: shows the full thinking/reasoning trace.
/// Works for both streaming (live) and finalized messages.
struct ThinkingView: View {
    let content: String
    @Binding var isExpanded: Bool
    var isStreaming: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var thinkingStartDate: Date?
    @State private var elapsedSeconds: Int = 0
    @State private var durationTimer: Timer?

    private var previewText: String {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = trimmed.components(separatedBy: .newlines)
        let preview = lines.suffix(3).joined(separator: " ")
        if preview.count <= 120 { return preview }
        return "… " + String(preview.suffix(120))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // ── Header (tap to toggle) ────────────────────────
            Button {
                withAnimation(reduceMotion ? .none : JarvisAnimation.quick) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    if reduceMotion {
                        Image(systemName: "brain.head.profile")
                            .font(JarvisTypography.smallCaption)
                    } else {
                        Image(systemName: "brain.head.profile")
                            .font(JarvisTypography.smallCaption)
                            .symbolEffect(.pulse, isActive: isStreaming)
                    }
                    Text(isStreaming ? "Thinking…" : "Thought")
                        .font(JarvisTypography.footnoteMedium)

                    if elapsedSeconds > 0 {
                        Text("\(elapsedSeconds)s")
                            .font(JarvisTypography.timestamp)
                            .foregroundStyle(JarvisColors.textTertiary)
                            .contentTransition(.numericText())
                    }

                    if !isExpanded {
                        Text(previewText)
                            .font(JarvisTypography.smallCaption)
                            .foregroundStyle(JarvisColors.textTertiary)
                            .lineLimit(1)
                            .truncationMode(.head)
                    }

                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(JarvisTypography.micro)
                        .foregroundStyle(JarvisColors.textTertiary)
                }
                .foregroundStyle(
                    LinearGradient(
                        colors: [.purple.opacity(0.8), JarvisColors.accent.opacity(0.6)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // ── Expanded content ──────────────────────────────
            if isExpanded {
                ScrollView {
                    Text(content)
                        .font(JarvisTypography.footnote)
                        .foregroundStyle(JarvisColors.textSecondary)
                        .lineSpacing(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 200)
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [.purple.opacity(0.08), JarvisColors.accent.opacity(0.04)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [.purple.opacity(0.15), JarvisColors.accent.opacity(0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.5
                        )
                )
        )
        // Auto-expand when streaming starts, auto-collapse when done
        .onChange(of: isStreaming) { _, streaming in
            if streaming && !isExpanded {
                withAnimation(JarvisAnimation.quick) {
                    isExpanded = true
                }
            } else if !streaming && isExpanded {
                withAnimation(JarvisAnimation.quick) {
                    isExpanded = false
                }
            }
            // Manage thinking duration timer
            if streaming {
                thinkingStartDate = Date()
                elapsedSeconds = 0
                durationTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
                    Task { @MainActor in
                        if let start = thinkingStartDate {
                            withAnimation(JarvisAnimation.micro) {
                                elapsedSeconds = Int(Date().timeIntervalSince(start))
                            }
                        }
                    }
                }
            } else {
                durationTimer?.invalidate()
                durationTimer = nil
            }
        }
    }
}
