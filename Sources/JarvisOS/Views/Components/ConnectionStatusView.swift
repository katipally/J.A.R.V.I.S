import SwiftUI

/// Minimal dot indicator for backend connection status, designed for the header area.
struct ConnectionStatusView: View {
    enum ConnectionState {
        case connected
        case connecting
        case disconnected(String)
        case degraded(String)

        /// Whether the banner is visible (used as an animation value).
        var isVisible: Bool {
            if case .connected = self { return false }
            return true
        }
    }

    let state: ConnectionState
    var onRetry: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showConnectedFlash = false
    @State private var pulseScale: CGFloat = 1.0

    var body: some View {
        Group {
            switch state {
            case .connected:
                if showConnectedFlash {
                    pill(color: .green, text: "Connected", pulsing: false)
                        .transition(.opacity)
                        .onAppear {
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(1500))
                                withAnimation(JarvisAnimation.quick) {
                                    showConnectedFlash = false
                                }
                            }
                        }
                }

            case .connecting:
                pill(color: .orange, text: "Reconnecting…", pulsing: true)
                    .transition(.opacity)

            case .disconnected(let reason):
                HStack(spacing: JarvisSpacing.xs) {
                    pill(color: .red, text: "Offline", pulsing: false)
                    if let onRetry {
                        Button(action: onRetry) {
                            Text("Retry")
                                .font(JarvisTypography.captionMedium)
                                .foregroundStyle(JarvisColors.error)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .transition(.opacity)
                .help(reason)

            case .degraded(let detail):
                pill(color: .orange, text: "Degraded", pulsing: true)
                    .transition(.opacity)
                    .help(detail)
            }
        }
        .animation(JarvisAnimation.micro, value: stateKey)
        .onChange(of: stateKey) { _, newValue in
            if newValue == "connected" {
                withAnimation(JarvisAnimation.micro) {
                    showConnectedFlash = true
                }
            }
        }
    }

    // MARK: - Pill Component

    @ViewBuilder
    private func pill(color: Color, text: String, pulsing: Bool) -> some View {
        HStack(spacing: JarvisSpacing.xxs) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
                .scaleEffect(pulsing ? pulseScale : 1.0)
                .onAppear {
                    if pulsing && !reduceMotion {
                        withAnimation(JarvisAnimation.breathing) {
                            pulseScale = 1.4
                        }
                    }
                }
                .onDisappear { pulseScale = 1.0 }

            Text(text)
                .font(JarvisTypography.caption)
                .foregroundStyle(JarvisColors.textSecondary)
        }
        .padding(.horizontal, JarvisSpacing.sm)
        .padding(.vertical, JarvisSpacing.xxs)
        .background(color.opacity(0.1))
        .clipShape(Capsule())
    }

    // Stable key for onChange / animation value.
    private var stateKey: String {
        switch state {
        case .connected:        return "connected"
        case .connecting:       return "connecting"
        case .disconnected:     return "disconnected"
        case .degraded:         return "degraded"
        }
    }
}
