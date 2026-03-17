import SwiftUI

/// A pulsing glow effect applied to the notch border when the agent is actively working.
struct WorkingGlow: ViewModifier {
    let isActive: Bool
    let color: Color

    @State private var phase: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                if isActive && !reduceMotion {
                    glowOverlay
                }
            }
            .onChange(of: isActive) { _, active in
                guard !reduceMotion else { return }
                if active {
                    withAnimation(.linear(duration: 2.0).repeatForever(autoreverses: false)) {
                        phase = 1.0
                    }
                } else {
                    phase = 0
                }
            }
    }

    @ViewBuilder
    private var glowOverlay: some View {
        // Outer glow
        RoundedRectangle(cornerRadius: 20)
            .stroke(
                AngularGradient(
                    gradient: Gradient(colors: [
                        color.opacity(0),
                        color.opacity(0.6),
                        color.opacity(0),
                        color.opacity(0.3),
                        color.opacity(0),
                    ]),
                    center: .center,
                    angle: .degrees(phase * 360)
                ),
                lineWidth: 2
            )
            .blur(radius: 4)

        // Inner glow
        RoundedRectangle(cornerRadius: 20)
            .stroke(
                AngularGradient(
                    gradient: Gradient(colors: [
                        color.opacity(0),
                        color.opacity(0.4),
                        color.opacity(0),
                    ]),
                    center: .center,
                    angle: .degrees(Double(phase) * 360.0 + 180.0)
                ),
                lineWidth: 1
            )
            .blur(radius: 2)
    }
}

extension View {
    /// Apply a working glow effect to the view.
    func workingGlow(isActive: Bool, color: Color = .blue) -> some View {
        modifier(WorkingGlow(isActive: isActive, color: color))
    }
}

/// A simple breathing pulse animation for status indicators.
struct BreathingPulse: ViewModifier {
    let isActive: Bool

    @State private var scale: CGFloat = 1.0
    @State private var opacity: Double = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(isActive ? scale : 1.0)
            .opacity(isActive ? opacity : 1.0)
            .onAppear {
                if isActive && !reduceMotion {
                    startAnimation()
                }
            }
            .onChange(of: isActive) { _, active in
                if active && !reduceMotion {
                    startAnimation()
                } else {
                    scale = 1.0
                    opacity = 1.0
                }
            }
    }

    private func startAnimation() {
        withAnimation(JarvisAnimation.breathing) {
            scale = 1.08
            opacity = 0.7
        }
    }
}

extension View {
    /// Apply a breathing pulse animation to the view.
    func breathingPulse(isActive: Bool) -> some View {
        modifier(BreathingPulse(isActive: isActive))
    }
}

/// Gradient border that animates around a shape when working.
struct AnimatedGradientBorder: View {
    let isActive: Bool
    let lineWidth: CGFloat
    let cornerRadius: CGFloat
    let colors: [Color]

    @State private var rotation: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        isActive: Bool,
        lineWidth: CGFloat = 2,
        cornerRadius: CGFloat = 20,
        colors: [Color] = [JarvisColors.accent, JarvisColors.accent.opacity(0.7), JarvisColors.accent.opacity(0.5), JarvisColors.accent]
    ) {
        self.isActive = isActive
        self.lineWidth = lineWidth
        self.cornerRadius = cornerRadius
        self.colors = colors
    }

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .stroke(
                AngularGradient(
                    gradient: Gradient(colors: isActive ? colors : [.clear]),
                    center: .center,
                    startAngle: .degrees(rotation),
                    endAngle: .degrees(rotation + 360)
                ),
                lineWidth: lineWidth
            )
            .blur(radius: isActive ? 3 : 0)
            .opacity(isActive ? 1 : 0)
            .onAppear {
                if isActive && !reduceMotion { startRotation() }
            }
            .onChange(of: isActive) { _, active in
                if active && !reduceMotion { startRotation() }
            }
    }

    private func startRotation() {
        withAnimation(.linear(duration: 3).repeatForever(autoreverses: false)) {
            rotation = 360
        }
    }
}
