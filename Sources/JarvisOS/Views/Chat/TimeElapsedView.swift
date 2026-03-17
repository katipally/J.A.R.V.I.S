import SwiftUI

/// A live-updating elapsed time display that ticks up from a given start date.
struct TimeElapsedView: View {
    let since: Date
    @State private var elapsed: TimeInterval = 0

    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    var body: some View {
        Text(Self.formatElapsed(elapsed))
            .font(JarvisTypography.timestamp)
            .foregroundStyle(JarvisColors.textTertiary)
            .contentTransition(.numericText())
            .onReceive(timer) { _ in
                elapsed = Date().timeIntervalSince(since)
            }
            .onAppear {
                elapsed = Date().timeIntervalSince(since)
            }
    }

    /// Format an elapsed interval into a compact human-readable string.
    static func formatElapsed(_ t: TimeInterval) -> String {
        if t < 1 { return "<1s" }
        if t < 60 { return "\(Int(t))s" }
        let mins = Int(t / 60)
        let secs = Int(t.truncatingRemainder(dividingBy: 60))
        return "\(mins)m \(secs)s"
    }
}
