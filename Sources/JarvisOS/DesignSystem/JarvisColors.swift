import SwiftUI

// MARK: - JarvisOS Color Palette

enum JarvisColors {

    // MARK: Backgrounds
    static let background = Color.black
    static let surface = Color(red: 0.1, green: 0.1, blue: 0.1)            // #1A1A1A
    static let surfaceSecondary = Color(red: 0.078, green: 0.078, blue: 0.078) // #141414

    // MARK: Text
    static let textPrimary = Color.white.opacity(0.9)
    static let textSecondary = Color.white.opacity(0.6)
    static let textTertiary = Color.white.opacity(0.35)

    // MARK: Accent
    static let accent = Color.accentColor

    // MARK: Phase Colors
    static let phasePlanning = Color(red: 0.482, green: 0.549, blue: 0.871)   // #7B8CDE
    static let phaseSearching = Color(red: 0.420, green: 0.773, blue: 0.824)  // #6BC5D2
    static let phaseExecuting = Color(red: 0.831, green: 0.659, blue: 0.325)  // #D4A853
    static let phaseVerifying = Color(red: 0.420, green: 0.824, blue: 0.541)  // #6BD28A
    static let phaseResponding = Color.blue

    // MARK: Status
    static let success = Color.green
    static let error = Color.red
    static let warning = Color.yellow

    // MARK: Borders & Separators
    static let border = Color.white.opacity(0.08)
    static let separator = Color.white.opacity(0.05)
    static let focusRing = Color.blue.opacity(0.3)

    // MARK: Phase Helpers

    static func phaseColor(for phase: String) -> Color {
        switch phase.lowercased() {
        case "planning":  phasePlanning
        case "searching": phaseSearching
        case "executing": phaseExecuting
        case "verifying": phaseVerifying
        case "responding": phaseResponding
        default:          accent
        }
    }

    static func phaseBackgroundColor(for phase: String) -> Color {
        phaseColor(for: phase).opacity(0.15)
    }
}
