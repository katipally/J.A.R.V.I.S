import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let viewModel = NotchViewModel()
    private let chatViewModel = ChatViewModel()
    private let backendManager = BackendManager()
    private let displayService = DisplayService.shared
    private var notchWindow: NotchWindow?
    private var screenObserver: NSObjectProtocol?
    private var settingsObserver: NSObjectProtocol?
    private var stateCancellable: AnyCancellable?
    private var backendStatusCancellable: AnyCancellable?
    private var backendBootstrapTask: Task<Void, Never>?
    private var streamingBridgeCancellable: AnyCancellable?
    private var workingTextCancellable: AnyCancellable?
    private var workingPhaseCancellable: AnyCancellable?
    private var workingHITLCancellable: AnyCancellable?
    private var connectionBridgeCancellable: AnyCancellable?
    private var nonThinkingBridgeCancellable: AnyCancellable?
    private var toolTierCancellable: AnyCancellable?
    private var displayMonitorTimer: Timer?
    private var previousState: NotchViewModel.State = .closed
    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var globalClickMonitor: Any?
    private var globalMouseMovedMonitor: Any?
    private var mouseExitCloseTask: Task<Void, Never>?
    private var toolTierCollapseTask: Task<Void, Never>?

    // Menu bar
    private var statusItem: NSStatusItem?

    private let defaults = UserDefaults.standard
    private let preferredScreenKey = "jarvis.preferredScreenID"
    private var currentScreenID: String?
    private let onboardingCompleteKey = "jarvis.onboardingComplete"
    private var onboardingWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        createWindowIfNeeded()
        positionWindow()
        startDisplayMonitor()
        setupMenuBar()

        // Start the backend (unless user disabled auto-start)
        let autoStart = UserDefaults.standard.object(forKey: "jarvis.settings.autoStartBackend") as? Bool ?? true
        if autoStart {
            backendManager.start()
        }

        // Load model/provider settings once backend reports healthy.
        // Also connect WebSocket for real-time chat.
        backendStatusCancellable = backendManager.$status
            .receive(on: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] status in
                guard let self else { return }
                switch status {
                case .running:
                    self.backendBootstrapTask?.cancel()
                    self.backendBootstrapTask = Task { [weak self] in
                        guard let self else { return }
                        let startupProfile = ResponsivenessProfiler.beginMain("startup.bootstrap", thresholdMS: 20)
                        defer { startupProfile.end() }

                        // Give first-launch UI updates a frame before startup networking.
                        await ResponsivenessProfiler.cooperativeYield()

                        // Reset any backoff from earlier failed network calls.
                        SettingsManager.shared.resetBackoffState()
                        SettingsManager.shared.restoreFromLocal()
                        await SettingsManager.shared.refresh()
                        guard !Task.isCancelled else { return }

                        self.chatViewModel.checkBackendHealth()
                        await ResponsivenessProfiler.cooperativeYield()
                        await self.chatViewModel.restoreLastConversation()
                    }
                case .starting:
                    self.backendBootstrapTask?.cancel()
                    self.chatViewModel.setConnectionState(.disconnected("Backend starting…"))
                case .stopped:
                    self.backendBootstrapTask?.cancel()
                    self.chatViewModel.setConnectionState(.disconnected("Backend stopped"))
                case .error(let message):
                    self.backendBootstrapTask?.cancel()
                    self.chatViewModel.setConnectionState(.disconnected("Backend error: \(message)"))
                }
            }

        // Show onboarding on first launch
        if !defaults.bool(forKey: onboardingCompleteKey) {
            showOnboarding()
        }

        // Listen for re-run onboarding from Settings
        NotificationCenter.default.addObserver(forName: .init("jarvis.showOnboarding"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.showOnboarding()
            }
        }

        // Request notification permissions
        NotificationService.shared.requestPermission()

        // Register keyboard shortcuts
        let km = KeyboardShortcutManager.shared
        km.startMonitoring()
        km.onStopOperation = { [weak self] in
            self?.chatViewModel.stopStreaming()
        }
        km.onNewConversation = { [weak self] in
            guard let self else { return }
            Task { await self.chatViewModel.newConversation() }
        }
        km.onHITLApprove = { [weak self] in
            guard let self else { return }
            if let request = self.chatViewModel.pendingHITLRequests.first(where: { $0.status == .pending }) {
                self.chatViewModel.approveHITL(request)
            }
        }
        km.onHITLReject = { [weak self] in
            guard let self else { return }
            if let request = self.chatViewModel.pendingHITLRequests.first(where: { $0.status == .pending }) {
                self.chatViewModel.rejectHITL(request)
            }
        }

        // Observe screen changes (display connect/disconnect)
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                // DisplayService auto-updates its currentScreen on disconnect.
                // Re-resolve: if our tracked screen disappeared, fall back to
                // DisplayService's current screen (which defaults to main).
                if let id = self.currentScreenID, self.screen(withID: id) == nil {
                    self.positionWindow(on: self.displayService.currentScreen)
                } else {
                    self.positionWindow()
                }
            }
        }

        // Observe settings window open requests
        settingsObserver = NotificationCenter.default.addObserver(
            forName: .openSettingsWindow,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                SettingsWindowController.shared.showSettings(chatViewModel: self.chatViewModel, backendManager: self.backendManager)
            }
        }
        SettingsWindowController.shared.onVisibilityChange = { [weak self] isVisible in
            guard let self else { return }
            if isVisible {
                self.viewModel.beginProtectedInteraction(.settingsWindow)
            } else {
                self.viewModel.endProtectedInteraction(.settingsWindow)
            }
        }

        // Toggle key-input when expanded
        stateCancellable = viewModel.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                guard let self, let window = self.notchWindow else { return }
                let isOpeningFromClosed = (self.previousState == .closed || self.previousState == .working) && (state == .open || state == .expanded)
                if isOpeningFromClosed {
                    self.relocateToMouseScreenIfNeeded()
                }
                let needsKey = state == .expanded || state == .open
                window.allowsKeyInput = needsKey
                if needsKey {
                    window.makeKey()
                } else {
                    window.resignKey()
                }
                self.previousState = state
                self.updateMenuBarTitle()
            }

        // ── Bridge ChatViewModel streaming → NotchViewModel working state ──
        streamingBridgeCancellable = chatViewModel.$isStreaming
            .receive(on: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] streaming in
                guard let self else { return }
                self.viewModel.isAIProcessing = streaming
                if streaming {
                    // Auto-enter working state when AI starts and notch is closed
                    if self.viewModel.state == .closed {
                        self.viewModel.enterWorkingState(statusText: "Thinking…")
                    }
                } else if self.viewModel.state == .working {
                    self.viewModel.triggerCompletionGlow()
                }
            }

        workingTextCancellable = Publishers.CombineLatest3(
            chatViewModel.$streamingThinking,
            chatViewModel.$streamingContent,
            chatViewModel.$statusMessage
        )
        .throttle(for: .milliseconds(500), scheduler: RunLoop.main, latest: true)
        .sink { [weak self] thinking, content, status in
            guard let self else { return }
            guard self.viewModel.isAIProcessing else { return }
            let isCompact = self.viewModel.workingTier == .compact
            if !content.isEmpty {
                let words = content.split(whereSeparator: { $0.isWhitespace || $0.isNewline })
                let preview = words.suffix(6).joined(separator: " ")
                self.viewModel.updateWorkingStatus(preview)
                self.viewModel.updateWorkingStreamPreview(String(content.suffix(40)))
                self.viewModel.updateTickerWords(content)
            } else if !thinking.isEmpty && !isCompact {
                // Skip reasoning/thinking in compact — only show in expanded tier
                let words = thinking.split(whereSeparator: { $0.isWhitespace || $0.isNewline })
                let preview = words.suffix(6).joined(separator: " ")
                self.viewModel.updateWorkingStatus("💭 \(preview)")
                self.viewModel.updateWorkingStreamPreview(String(thinking.suffix(40)))
                self.viewModel.updateTickerWords(thinking)
            } else if let status, !status.isEmpty {
                self.viewModel.updateWorkingStatus(status)
            }
        }

        // ── Bridge active phases → working state phase/tool info ──
        workingPhaseCancellable = Publishers.CombineLatest(
            chatViewModel.$activePhases,
            chatViewModel.$pendingToolCalls
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] phases, toolCalls in
            guard let self else { return }
            guard self.viewModel.isAIProcessing else { return }
            if let active = phases.last(where: { $0.isActive }) ?? phases.last {
                self.viewModel.updateWorkingPhase(active.phase, label: active.label)
                let completed = phases.filter { !$0.isActive && $0.endTime != nil }.count
                self.viewModel.updateWorkingProgress(completed: completed, total: max(phases.count, 1))
            }
            if let latestTool = toolCalls.last {
                self.viewModel.updateWorkingTool(latestTool.name)
            } else {
                self.viewModel.updateWorkingTool(nil)
            }
        }

        // ── Bridge HITL requests → working state ──
        workingHITLCancellable = chatViewModel.$pendingHITLRequests
            .receive(on: RunLoop.main)
            .sink { [weak self] requests in
                guard let self else { return }
                if let pending = requests.first(where: { $0.status == .pending }) {
                    self.viewModel.showWorkingHITL(pending)
                } else {
                    self.viewModel.clearWorkingHITL()
                }
            }

        // ── Bridge connection state → breathing glow ──
        connectionBridgeCancellable = chatViewModel.$connectionState
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                guard let self else { return }
                if case .connected = state {
                    self.viewModel.isBackendConnected = true
                } else {
                    self.viewModel.isBackendConnected = false
                }
            }

        // ── Bridge first-event state → NotchViewModel ──
        nonThinkingBridgeCancellable = chatViewModel.$hasReceivedFirstEvent
            .receive(on: RunLoop.main)
            .sink { [weak self] value in
                self?.viewModel.hasReceivedFirstEvent = value
            }

        // ── Bridge tool calls → working tier (compact ↔ expanded) ──
        toolTierCancellable = chatViewModel.$pendingToolCalls
            .receive(on: RunLoop.main)
            .sink { [weak self] toolCalls in
                guard let self, self.viewModel.isAIProcessing else { return }
                let hasActiveTools = toolCalls.contains { $0.status == .running || $0.status == .pending }
                if hasActiveTools {
                    self.toolTierCollapseTask?.cancel()
                    self.viewModel.expandWorkingTier()
                } else if !toolCalls.isEmpty {
                    self.toolTierCollapseTask?.cancel()
                    self.toolTierCollapseTask = Task { [weak self] in
                        try? await Task.sleep(for: .seconds(1))
                        guard !Task.isCancelled, let self else { return }
                        if self.viewModel.workingTier == .expanded {
                            self.viewModel.collapseWorkingTier()
                        }
                    }
                }
            }

        // ── Accessibility permission ──────────────────────────
        // Use PermissionService for permission checks.
        let permissionService = PermissionService.shared

        // Only prompt the system dialog once.
        let axPromptedKey = "jarvis.accessibilityPrompted"
        if permissionService.accessibilityGranted {
            // Already granted — register hotkey immediately.
        } else if !defaults.bool(forKey: axPromptedKey) {
            permissionService.requestAccessibility()
            defaults.set(true, forKey: axPromptedKey)
            print("⚠️ JarvisOS needs Accessibility permission for Option+Space shortcut. Grant it in System Settings → Privacy & Security → Accessibility.")
        } else {
            print("ℹ️ Accessibility permission not granted yet. Option+Space may not work globally.")
        }

        // Shared handler for Option+Space toggle
        let handleToggle: @Sendable () -> Void = { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.viewModel.state == .closed {
                    self.viewModel.reopenFromClosed()
                } else {
                    self.viewModel.close()
                }
            }
        }

        // Register hotkey monitors (global needs Accessibility permission to work)
        func registerGlobalHotkey() -> Any? {
            NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { event in
                let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                guard event.keyCode == 49, flags == .option else { return }
                handleToggle()
            }
        }

        if AXIsProcessTrusted() {
            globalKeyMonitor = registerGlobalHotkey()
        } else {
            // Periodically re-check and register when permission is granted
            Task { [weak self] in
                for _ in 0..<60 {  // Check for up to ~2 minutes
                    try? await Task.sleep(for: .seconds(2))
                    guard let self else { return }
                    if AXIsProcessTrusted() {
                        self.globalKeyMonitor = registerGlobalHotkey()
                        permissionService.checkAccessibility()
                        break
                    }
                }
            }
        }

        // Local Option+Space (when app IS focused — always works)
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard event.keyCode == 49, flags == .option else { return event }
            handleToggle()
            return nil
        }

        // ── Click-outside-to-close ──────────────────────────
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard !self.shouldSuppressOutsideClickClose() else { return }
                self.viewModel.clickedOutside()
            }
        }

        // ── Mouse-moved monitor for reliable hover-exit in expanded mode ──
        globalMouseMovedMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkMouseInsideNotch()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        KeyboardShortcutManager.shared.stopMonitoring()
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        if let settingsObserver {
            NotificationCenter.default.removeObserver(settingsObserver)
        }
        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
        }
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
        }
        if let globalMouseMovedMonitor {
            NSEvent.removeMonitor(globalMouseMovedMonitor)
        }
        mouseExitCloseTask?.cancel()
        toolTierCollapseTask?.cancel()
        backendBootstrapTask?.cancel()
        backendStatusCancellable?.cancel()
        streamingBridgeCancellable?.cancel()
        workingTextCancellable?.cancel()
        workingPhaseCancellable?.cancel()
        workingHITLCancellable?.cancel()
        connectionBridgeCancellable?.cancel()
        nonThinkingBridgeCancellable?.cancel()
        toolTierCancellable?.cancel()
        SettingsWindowController.shared.onVisibilityChange = nil
        displayMonitorTimer?.invalidate()
        displayMonitorTimer = nil
        viewModel.cancelHoverTasks()
        backendManager.stop()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Graceful shutdown: close notch, stop backend, then terminate
        viewModel.close()
        backendManager.stop()
        return .terminateNow
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // MARK: - Menu bar

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem?.button {
            button.image = NSImage(systemSymbolName: "brain.head.profile.fill", accessibilityDescription: "JarvisOS")
            button.image?.size = NSSize(width: 18, height: 18)
            button.image?.isTemplate = true
        }
        let menu = NSMenu()
        menu.addItem(withTitle: "Open Jarvis", action: #selector(menuToggleJarvis), keyEquivalent: " ")
        menu.items.last?.keyEquivalentModifierMask = .option
        menu.addItem(.separator())

        let statusMenuItem = NSMenuItem(title: "Backend: Starting…", action: nil, keyEquivalent: "")
        statusMenuItem.tag = 100  // For updating later
        menu.addItem(statusMenuItem)

        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(menuOpenSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit JarvisOS", action: #selector(menuQuit), keyEquivalent: "q")

        statusItem?.menu = menu
    }

    private func updateMenuBarTitle() {
        guard let menu = statusItem?.menu,
              let statusMenuItem = menu.item(withTag: 100) else { return }
        switch backendManager.status {
        case .running:
            statusMenuItem.title = "Backend: Running"
            statusMenuItem.image = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 8, weight: .regular))
            statusMenuItem.image?.isTemplate = false
        case .starting:
            statusMenuItem.title = "Backend: Starting…"
            statusMenuItem.image = nil
        case .stopped:
            statusMenuItem.title = "Backend: Stopped"
            statusMenuItem.image = nil
        case .error(let msg):
            statusMenuItem.title = "Backend: Error — \(msg.prefix(40))"
            statusMenuItem.image = nil
        }
    }

    @objc private func menuToggleJarvis() {
        if viewModel.state == .closed {
            viewModel.reopenFromClosed()
        } else {
            viewModel.close()
        }
    }

    @objc private func menuOpenSettings() {
        SettingsWindowController.shared.showSettings(chatViewModel: chatViewModel, backendManager: backendManager)
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    private func createWindowIfNeeded() {
        guard notchWindow == nil else { return }

        let rect = NSRect(origin: .zero, size: viewModel.windowSize)
        let styleMask: NSWindow.StyleMask = [.borderless, .nonactivatingPanel, .utilityWindow, .hudWindow]
        let window = NotchWindow(
            contentRect: rect,
            styleMask: styleMask,
            backing: .buffered,
            defer: false
        )

        window.contentView = NSHostingView(
            rootView: NotchView()
                .environmentObject(viewModel)
                .environmentObject(chatViewModel)
                .environmentObject(backendManager)
        )

        window.orderFrontRegardless()
        notchWindow = window
    }

    private func positionWindow() {
        let targetScreen = resolvePreferredScreen()
        positionWindow(on: targetScreen)
    }

    private func positionWindow(on screen: NSScreen?) {
        guard let window = notchWindow else { return }
        let selectedScreen = screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let selectedScreen else { return }

        displayService.moveToScreen(selectedScreen)
        window.reposition(on: selectedScreen, viewModel: viewModel)

        currentScreenID = screenID(for: selectedScreen)
        if let currentScreenID {
            defaults.set(currentScreenID, forKey: preferredScreenKey)
        }
    }

    private func startDisplayMonitor() {
        displayMonitorTimer?.invalidate()
        // Use a longer interval — screen relocation only matters when notch is closed/working
        // and doesn't need sub-second responsiveness.
        displayMonitorTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.viewModel.state == .closed || self.viewModel.state == .working {
                    self.relocateToMouseScreenIfNeeded()
                }
            }
        }
    }

    private func relocateToMouseScreenIfNeeded() {
        let target = displayService.screenWithMouse()
        let targetID = screenID(for: target)
        guard targetID != currentScreenID else { return }
        positionWindow(on: target)
    }

    private func resolvePreferredScreen() -> NSScreen? {
        if let saved = defaults.string(forKey: preferredScreenKey),
           let screen = screen(withID: saved) {
            return screen
        }
        return screenContainingMousePointer() ?? NSScreen.main ?? NSScreen.screens.first
    }

    private func screenContainingMousePointer() -> NSScreen? {
        let location = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(location) }
    }

    private func screenID(for screen: NSScreen) -> String? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        guard let number = screen.deviceDescription[key] as? NSNumber else { return nil }
        return number.stringValue
    }

    private func screen(withID id: String) -> NSScreen? {
        NSScreen.screens.first { screen in
            screenID(for: screen) == id
        }
    }

    // MARK: - Onboarding

    private func showOnboarding() {
        let onboardingView = OnboardingView(
            onComplete: { [weak self] in
                guard let self else { return }
                self.defaults.set(true, forKey: self.onboardingCompleteKey)
                self.onboardingWindow?.close()
                self.onboardingWindow = nil
            }
        )

        let hostingView = NSHostingView(rootView: onboardingView)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 560),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.contentView = hostingView
        window.title = "Welcome to JarvisOS"
        window.center()
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        onboardingWindow = window
    }

    /// Reliable hover-exit: if mouse is outside the notch window while open/expanded, auto-close.
    private func checkMouseInsideNotch() {
        guard viewModel.state == .open || viewModel.state == .expanded else {
            mouseExitCloseTask?.cancel()
            mouseExitCloseTask = nil
            return
        }
        guard !viewModel.shouldSuspendAutoClose else {
            mouseExitCloseTask?.cancel()
            mouseExitCloseTask = nil
            return
        }
        guard let window = notchWindow else { return }

        let mouseLocation = NSEvent.mouseLocation
        // Use the notch content frame (centered in window, sized to notchSize)
        let windowFrame = window.frame
        let notchWidth = viewModel.notchSize.width
        let notchHeight = viewModel.notchSize.height
        let notchX = windowFrame.origin.x + (windowFrame.width - notchWidth) / 2
        let notchY = windowFrame.origin.y + windowFrame.height - notchHeight
        let notchFrame = NSRect(x: notchX, y: notchY, width: notchWidth, height: notchHeight)
        // Add a small margin so it doesn't trigger at the exact boundary
        let inflated = notchFrame.insetBy(dx: -12, dy: -12)

        if inflated.contains(mouseLocation) {
            // Mouse is inside — cancel any pending close
            mouseExitCloseTask?.cancel()
            mouseExitCloseTask = nil
        } else if mouseExitCloseTask == nil {
            // Mouse moved outside — schedule close after short delay
            mouseExitCloseTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(0.4))
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self else { return }
                    guard self.viewModel.state == .open || self.viewModel.state == .expanded else { return }
                    guard !self.viewModel.shouldSuspendAutoClose else { return }
                    if self.viewModel.isAIProcessing {
                        self.viewModel.enterWorkingState(statusText: self.viewModel.workingStatusText)
                    } else {
                        self.viewModel.close()
                    }
                    self.mouseExitCloseTask = nil
                }
            }
        }
    }

    private func shouldSuppressOutsideClickClose() -> Bool {
        if viewModel.hasProtectedInteraction {
            return true
        }
        if NSApp.modalWindow != nil {
            return true
        }
        if NSApp.windows.contains(where: { ($0 is NSOpenPanel || $0 is NSSavePanel) && $0.isVisible }) {
            return true
        }
        return false
    }
}
