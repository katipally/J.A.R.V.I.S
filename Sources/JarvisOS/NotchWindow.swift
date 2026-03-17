import AppKit

final class NotchWindow: NSPanel {
    /// When true, the window accepts key input (for text fields in expanded state).
    var allowsKeyInput: Bool = false

    override init(
        contentRect: NSRect,
        styleMask: NSWindow.StyleMask,
        backing: NSWindow.BackingStoreType,
        defer flag: Bool
    ) {
        super.init(contentRect: contentRect, styleMask: styleMask, backing: backing, defer: flag)

        isFloatingPanel = true
        isOpaque = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        backgroundColor = .clear
        isMovable = false
        hasShadow = false
        isReleasedWhenClosed = false
        level = .mainMenu + 3
        collectionBehavior = [
            .fullScreenAuxiliary,
            .stationary,
            .canJoinAllSpaces,
            .ignoresCycle,
        ]
    }

    /// Reposition the window centered at the top of the given screen,
    /// respecting the camera notch buffer on displays with a hardware notch.
    func reposition(on screen: NSScreen, viewModel: NotchViewModel) {
        viewModel.refreshClosedSize(for: screen)

        let screenFrame = screen.frame
        let winSize = frame.size

        // Center horizontally, pin to top of screen
        let x = screenFrame.origin.x + (screenFrame.width - winSize.width) / 2
        let y = screenFrame.origin.y + screenFrame.height - winSize.height

        setFrameOrigin(NSPoint(x: x, y: y))
        orderFrontRegardless()
    }

    override var canBecomeKey: Bool { allowsKeyInput }
    override var canBecomeMain: Bool { false }
}
