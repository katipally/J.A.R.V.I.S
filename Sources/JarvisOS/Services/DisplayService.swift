import AppKit
import Foundation

/// Manages multi-display awareness for JarvisOS.
@MainActor
final class DisplayService: ObservableObject {
    static let shared = DisplayService()

    @Published private(set) var currentScreen: NSScreen = NSScreen.main ?? NSScreen.screens[0]
    @Published private(set) var hasNotch: Bool = false
    @Published private(set) var notchWidth: CGFloat = 0
    @Published private(set) var notchHeight: CGFloat = 0

    private init() {
        updateScreenInfo()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(displayConfigChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    /// Get the screen where the mouse cursor currently is.
    func screenWithMouse() -> NSScreen {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first { screen in
            NSMouseInRect(mouseLocation, screen.frame, false)
        } ?? currentScreen
    }

    /// Move the notch window to the specified screen.
    func moveToScreen(_ screen: NSScreen) {
        currentScreen = screen
        updateScreenInfo()
    }

    /// Detect if the given screen has a hardware notch.
    func screenHasNotch(_ screen: NSScreen) -> Bool {
        if #available(macOS 12.0, *) {
            if screen.auxiliaryTopLeftArea != nil || screen.auxiliaryTopRightArea != nil {
                return true
            }
        }
        // Fallback: check if safe area top exceeds standard menu bar height
        let menuBarHeight: CGFloat = 24
        let safeTop = screen.frame.height - screen.visibleFrame.height
            - screen.visibleFrame.origin.y + screen.frame.origin.y
        return safeTop > menuBarHeight + 10
    }

    /// Get the notch geometry for a screen (if it has a notch).
    func notchGeometry(for screen: NSScreen) -> (width: CGFloat, height: CGFloat)? {
        guard screenHasNotch(screen) else { return nil }

        var width: CGFloat = 180
        var height: CGFloat = 32

        if #available(macOS 12.0, *),
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            width = screen.frame.width - left.width - right.width + 4
        }

        if screen.safeAreaInsets.top > 0 {
            height = screen.safeAreaInsets.top
        }

        return (width: width, height: height)
    }

    private func updateScreenInfo() {
        hasNotch = screenHasNotch(currentScreen)
        if let geo = notchGeometry(for: currentScreen) {
            notchWidth = geo.width
            notchHeight = geo.height
        } else {
            notchWidth = 0
            notchHeight = 0
        }
    }

    @objc private func displayConfigChanged(_ notification: Notification) {
        // If current screen was disconnected, move to main screen
        if !NSScreen.screens.contains(where: { $0 == currentScreen }) {
            currentScreen = NSScreen.main ?? NSScreen.screens[0]
        }
        updateScreenInfo()
    }
}
