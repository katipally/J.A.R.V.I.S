import SwiftUI
import AppKit

/// Manages keyboard shortcuts for JarvisOS
@MainActor
final class KeyboardShortcutManager: ObservableObject {
    static let shared = KeyboardShortcutManager()

    // Callbacks that views can register
    var onStopOperation: (() -> Void)?
    var onUndo: (() -> Void)?
    var onHITLApprove: (() -> Void)?
    var onHITLReject: (() -> Void)?
    var onScrollToTop: (() -> Void)?
    var onScrollToBottom: (() -> Void)?
    var onNewConversation: (() -> Void)?

    private var localMonitor: Any?

    private init() {}

    func startMonitoring() {
        guard localMonitor == nil else { return }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handleKeyEvent(event)
        }
    }

    func stopMonitoring() {
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
    }

    // MARK: - Event Handling

    private func handleKeyEvent(_ event: NSEvent) -> NSEvent? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let hasCmd = flags.contains(.command)
        let hasShift = flags.contains(.shift)

        guard hasCmd else { return event }

        switch event.keyCode {
        // ⌘. — stop current operation
        case KeyCode.period where flags == .command:
            if let action = onStopOperation {
                action()
                return nil
            }

        // ⌘Z — undo last AI action (only when no text field is focused)
        case KeyCode.z where flags == .command:
            if !isTextFieldFocused(), let action = onUndo {
                action()
                return nil
            }

        // ⌘Y — approve HITL request
        case KeyCode.y where flags == .command:
            if let action = onHITLApprove {
                action()
                return nil
            }

        // ⌘N — reject HITL request (without Shift)
        case KeyCode.n where flags == .command && !hasShift:
            if let action = onHITLReject {
                action()
                return nil
            }

        // ⌘Shift+N — new conversation
        case KeyCode.n where flags == [.command, .shift]:
            if let action = onNewConversation {
                action()
                return nil
            }

        // ⌘↑ — scroll to top
        case KeyCode.upArrow where flags == .command:
            if let action = onScrollToTop {
                action()
                return nil
            }

        // ⌘↓ — scroll to bottom
        case KeyCode.downArrow where flags == .command:
            if let action = onScrollToBottom {
                action()
                return nil
            }

        default:
            break
        }

        return event
    }

    private func isTextFieldFocused() -> Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        return responder is NSTextView || responder is NSTextField
    }
}

// MARK: - Key Codes

private enum KeyCode {
    static let z: UInt16 = 0x06
    static let y: UInt16 = 0x10
    static let n: UInt16 = 0x2D
    static let period: UInt16 = 0x2F
    static let upArrow: UInt16 = 0x7E
    static let downArrow: UInt16 = 0x7D
}

// MARK: - Shortcut Hint Modifier

/// A ViewModifier that adds a keyboard shortcut badge to a view
struct ShortcutHintModifier: ViewModifier {
    let shortcut: String

    func body(content: Content) -> some View {
        HStack(spacing: JarvisSpacing.xxs) {
            content
            Text(shortcut)
                .font(JarvisTypography.codeSmall)
                .foregroundStyle(JarvisColors.textTertiary)
                .padding(.horizontal, JarvisSpacing.xxs)
                .padding(.vertical, 1)
                .background(JarvisColors.border)
                .clipShape(RoundedRectangle(cornerRadius: 3))
        }
    }
}

extension View {
    func shortcutHint(_ shortcut: String) -> some View {
        modifier(ShortcutHintModifier(shortcut: shortcut))
    }
}
