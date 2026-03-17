import SwiftUI

/// Compact model-config popover shown above the chat input bar.
/// Provides quick access to temperature and reasoning effort controls.
struct ModelConfigPopover: View {
    @ObservedObject private var settings = SettingsManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // ── Header ──────────────────────────────────────
            HStack {
                Image(systemName: "slider.horizontal.3")
                    .font(JarvisTypography.footnoteMedium)
                    .foregroundStyle(JarvisColors.accent.opacity(0.8))
                Text("Model Settings")
                    .font(JarvisTypography.caption)
                    .foregroundStyle(JarvisColors.textPrimary)
                Spacer()
                Text(settings.activeModel)
                    .font(JarvisTypography.captionMedium)
                    .foregroundStyle(JarvisColors.textTertiary)
                    .lineLimit(1)
            }

            Divider()
                .overlay(JarvisColors.border)

            // ── Temperature slider ──────────────────────────
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Temperature")
                        .font(JarvisTypography.footnoteMedium)
                        .foregroundStyle(JarvisColors.textSecondary)
                    Spacer()
                    Text(String(format: "%.1f", settings.temperature))
                        .font(JarvisTypography.codeFootnote)
                        .foregroundStyle(JarvisColors.textSecondary)
                }
                HStack(spacing: 6) {
                    Image(systemName: "snowflake")
                        .font(JarvisTypography.micro)
                        .foregroundStyle(JarvisColors.accent.opacity(0.5))
                    Slider(value: $settings.temperature, in: 0...2, step: 0.1)
                        .tint(JarvisColors.accent.opacity(0.6))
                    Image(systemName: "flame.fill")
                        .font(JarvisTypography.micro)
                        .foregroundStyle(JarvisColors.warning.opacity(0.5))
                }
                Text("Lower = more focused, higher = more creative")
                    .font(JarvisTypography.micro)
                    .foregroundStyle(JarvisColors.textTertiary.opacity(0.6))
            }

            // ── Reasoning Effort (OpenAI o-series only) ─────
            if settings.isReasoningModel {
                Divider()
                    .overlay(JarvisColors.border)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Reasoning Effort")
                        .font(JarvisTypography.footnoteMedium)
                        .foregroundStyle(JarvisColors.textSecondary)

                    Picker("", selection: $settings.reasoningEffort) {
                        Text("Low").tag("low")
                        Text("Medium").tag("medium")
                        Text("High").tag("high")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    Text("Higher effort = deeper reasoning, more tokens")
                        .font(JarvisTypography.micro)
                        .foregroundStyle(JarvisColors.textTertiary.opacity(0.6))
                }
            }
        }
        .padding(14)
        .frame(width: 260)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(JarvisColors.border, lineWidth: 0.5)
                )
        )
    }
}
