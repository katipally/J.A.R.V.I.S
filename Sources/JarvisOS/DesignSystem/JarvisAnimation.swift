import SwiftUI

// MARK: - JarvisOS Motion Tokens

enum JarvisAnimation {
    static let standard: Animation = .spring(response: 0.38, dampingFraction: 0.82)
    static let quick: Animation = .spring(response: 0.25, dampingFraction: 0.85)
    static let gentle: Animation = .spring(response: 0.5, dampingFraction: 0.78)
    static let micro: Animation = .easeOut(duration: 0.15)
    static let breathing: Animation = .easeInOut(duration: 2.0).repeatForever(autoreverses: true)
    static let snappy: Animation = .snappy(duration: 0.3)
    /// Bouncy spring for press feedback on buttons.
    static let bouncy: Animation = .spring(response: 0.25, dampingFraction: 0.65)
    /// One-shot fade for completion flash overlays.
    static let flash: Animation = .easeOut(duration: 0.6)
    /// Fast pulsing indicator (status badges, live dots).
    static let pulseFast: Animation = .easeInOut(duration: 0.8).repeatForever(autoreverses: true)

    /// Returns `.linear(duration: 0)` when Reduce Motion is enabled.
    @MainActor
    static func adaptive(_ animation: Animation) -> Animation {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? .linear(duration: 0)
            : animation
    }
}
