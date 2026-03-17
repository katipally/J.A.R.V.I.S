import SwiftUI

/// About section in settings.
struct AboutView: View {
    @State private var sparkleAnimate = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            // App icon with animated glow
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [JarvisColors.accent.opacity(0.15), .clear],
                            center: .center,
                            startRadius: 10,
                            endRadius: 60
                        )
                    )
                    .frame(width: 100, height: 100)
                    .scaleEffect(reduceMotion ? 1.0 : (sparkleAnimate ? 1.1 : 0.9))
                    .animation(
                        reduceMotion ? .none : JarvisAnimation.breathing,
                        value: sparkleAnimate
                    )

                if reduceMotion {
                    Image(systemName: "sparkles")
                        .font(JarvisTypography.hero)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.blue, .cyan],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                } else {
                    Image(systemName: "sparkles")
                        .font(JarvisTypography.hero)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.blue, .cyan],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .symbolEffect(.variableColor.iterative, isActive: sparkleAnimate)
                }
            }

            VStack(spacing: 6) {
                Text("JarvisOS")
                    .font(JarvisTypography.display)
                    .foregroundStyle(JarvisColors.textPrimary)

                Text("AI assistant in your notch")
                    .font(JarvisTypography.bodyLarge)
                    .foregroundStyle(JarvisColors.textTertiary)
            }

            VStack(alignment: .leading, spacing: 0) {
                InfoRow(label: "Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0", icon: "tag")
                Divider().opacity(0.1)
                InfoRow(label: "Backend", value: "Jarvis (Custom ReAct Agent)", icon: "server.rack")
                Divider().opacity(0.1)
                InfoRow(label: "Protocols", value: "Agent Protocol, MCP", icon: "network")
                Divider().opacity(0.1)
                InfoRow(label: "Providers", value: "OpenAI, Ollama", icon: "cpu")
            }
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(JarvisColors.separator)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(JarvisColors.border, lineWidth: 0.5)
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .frame(maxWidth: 320)

            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .onAppear { sparkleAnimate = !reduceMotion }
        .onChange(of: reduceMotion) { _, newValue in
            sparkleAnimate = !newValue
        }
    }
}

private struct InfoRow: View {
    let label: String
    let value: String
    var icon: String = ""

    var body: some View {
        HStack(spacing: 10) {
            if !icon.isEmpty {
                Image(systemName: icon)
                    .font(JarvisTypography.footnote)
                    .foregroundStyle(JarvisColors.accent.opacity(0.5))
                    .frame(width: 18)
            }
            Text(label)
                .font(JarvisTypography.bodyLarge)
                .foregroundStyle(JarvisColors.textSecondary)
            Spacer()
            Text(value)
                .font(JarvisTypography.bodyLargeMedium)
                .foregroundStyle(JarvisColors.textPrimary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}
