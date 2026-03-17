import AppKit
import SwiftUI

/// Manages a separate macOS settings window.
@MainActor
final class SettingsWindowController: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private var window: NSWindow?
    var onVisibilityChange: ((Bool) -> Void)?

    private static let frameKey = "jarvis.settingsWindow.frame"

    func showSettings(chatViewModel: ChatViewModel, backendManager: BackendManager) {
        // Guard: if the window already exists and is visible, just bring it forward
        if let existingWindow = window {
            // Use responds(to:) to avoid _NSGraphicsView isVisible crash on macOS 26
            let visible = existingWindow.responds(to: #selector(getter: NSWindow.isVisible))
                ? existingWindow.isVisible
                : false
            if visible {
                existingWindow.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
                onVisibilityChange?(true)
                return
            }
        }

        // Defer window creation to the next run-loop tick to avoid layout recursion
        // crashes with NSHostingView + NavigationSplitView on macOS 26
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.createAndShowWindow(chatViewModel: chatViewModel, backendManager: backendManager)
        }
    }

    private func createAndShowWindow(chatViewModel: ChatViewModel, backendManager: BackendManager) {
        let settingsView = SettingsRootView(chatViewModel: chatViewModel, backendManager: backendManager)
            .frame(minWidth: 650, minHeight: 520)
            .preferredColorScheme(.dark)

        let hostingView = NSHostingView(rootView: settingsView)
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 680, height: 560),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: true  // defer display to avoid layout during creation
        )
        win.contentView = hostingView
        win.title = "JarvisOS Settings"
        win.titlebarAppearsTransparent = true
        win.toolbarStyle = .unified
        win.backgroundColor = NSColor(JarvisColors.surface)
        win.delegate = self

        // Restore saved window position, or center
        if let frameString = UserDefaults.standard.string(forKey: Self.frameKey) {
            win.setFrame(NSRectFromString(frameString), display: true)
        } else {
            win.center()
        }

        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window = win
        onVisibilityChange?(true)
    }

    func windowWillClose(_ notification: Notification) {
        if let frame = window?.frame {
            UserDefaults.standard.set(NSStringFromRect(frame), forKey: Self.frameKey)
        }
        onVisibilityChange?(false)
    }
}

// MARK: - Root settings view

struct SettingsRootView: View {
    @ObservedObject var chatViewModel: ChatViewModel
    @ObservedObject var backendManager: BackendManager
    @State private var selectedSection: SettingsSection = .general

    enum SettingsSection: String, CaseIterable, Identifiable {
        case general     = "General"
        case providers   = "Providers"
        case agents      = "Connected Agents"
        case mcp         = "MCP Tools"
        case memory      = "Memory"
        case permissions = "Permissions"
        case logs        = "Logs"
        case advanced    = "Advanced"
        case about       = "About"
        var id: String { rawValue }

        var icon: String {
            switch self {
            case .general:     return "gear"
            case .providers:   return "cpu"
            case .agents:      return "person.2.fill"
            case .mcp:         return "wrench.and.screwdriver"
            case .memory:      return "brain"
            case .permissions: return "lock.shield"
            case .logs:        return "doc.text"
            case .advanced:    return "slider.horizontal.3"
            case .about:       return "info.circle"
            }
        }
    }

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $selectedSection) { section in
                Label {
                    Text(section.rawValue)
                        .font(JarvisTypography.body)
                        .foregroundStyle(JarvisColors.textPrimary)
                } icon: {
                    Image(systemName: section.icon)
                        .foregroundStyle(JarvisColors.accent)
                }
                .tag(section)
                .padding(.vertical, JarvisSpacing.xxxs)
            }
            .listStyle(.sidebar)
            .frame(minWidth: 170)
            .scrollContentBackground(.hidden)
            .background(JarvisColors.surfaceSecondary)
        } detail: {
            Group {
                switch selectedSection {
                case .general:     GeneralSettingsView(backendManager: backendManager)
                case .providers:   ProviderSettingsView()
                case .agents:      AgentSettingsView()
                case .mcp:         MCPSettingsView()
                case .memory:      MemorySettingsView()
                case .permissions: PermissionsSettingsView()
                case .logs:        LogsSettingsView(backendManager: backendManager)
                case .advanced:    AdvancedSettingsView()
                case .about:       AboutView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(JarvisColors.surface)
            .animation(JarvisAnimation.standard, value: selectedSection)
        }
        .background(JarvisColors.surfaceSecondary)
    }
}
