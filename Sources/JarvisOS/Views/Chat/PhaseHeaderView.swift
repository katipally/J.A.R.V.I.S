import SwiftUI

/// Displays a labeled phase header in the agent timeline.
struct PhaseHeaderView: View {
    let phase: String
    let label: String
    let isActive: Bool
    let elapsed: TimeInterval?

    @State private var isPulsing = false

    // MARK: Phase Icon Mapping

    static func icon(for phase: String) -> String {
        switch phase.lowercased() {
        case "planning",
             "thinking":    "brain.head.profile"
        case "searching":   "magnifyingglass"
        case "executing":   "hammer.fill"
        case "verifying":   "checkmark.shield"
        case "summarizing": "text.redaction"
        case "responding":  "text.bubble.fill"
        default:            "circle.fill"
        }
    }

    // MARK: Body

    var body: some View {
        HStack(spacing: JarvisSpacing.xs) {
            phaseIcon
            phaseLabel
            Spacer()
            elapsedLabel
        }
        .padding(.horizontal, JarvisSpacing.sm)
        .padding(.vertical, JarvisSpacing.xxs)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(phaseColor.opacity(0.08))
        )
        .onAppear {
            if isActive { isPulsing = true }
        }
        .onChange(of: isActive) { _, active in
            isPulsing = active
        }
    }

    // MARK: - Subviews

    private var phaseIcon: some View {
        Image(systemName: Self.icon(for: phase))
            .font(JarvisTypography.footnoteMedium)
            .foregroundStyle(phaseColor)
            .opacity(isPulsing ? 1.0 : 0.6)
            .animation(isPulsing ? JarvisAnimation.breathing : .none, value: isPulsing)
    }

    private var phaseLabel: some View {
        Text(label.uppercased())
            .font(JarvisTypography.phaseLabel)
            .foregroundStyle(JarvisColors.textSecondary)
            .lineLimit(1)
    }

    @ViewBuilder
    private var elapsedLabel: some View {
        if let elapsed {
            Text(formatElapsed(elapsed))
                .font(JarvisTypography.timestamp)
                .foregroundStyle(JarvisColors.textTertiary)
                .contentTransition(.numericText())
        }
    }

    // MARK: - Helpers

    private var phaseColor: Color {
        JarvisColors.phaseColor(for: phase)
    }

    private func formatElapsed(_ t: TimeInterval) -> String {
        if t < 1 {
            return String(format: "%dms", Int(t * 1000))
        }
        return String(format: "%.1fs", t)
    }
}
