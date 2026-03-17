import AppKit
import Combine
import Foundation
import SwiftUI

// MARK: - Tab & State enums

enum NotchTab: String, CaseIterable, Identifiable {
    case chat     = "Chat"
    case voice    = "Voice"
    case history  = "History"
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .chat:    return "bubble.left.fill"
        case .voice:   return "waveform"
        case .history: return "clock.arrow.circlepath"
        }
    }
}

struct WorkingProgress: Equatable {
    let completed: Int
    let total: Int
}

enum WorkingTier: Sendable {
    case compact   // Just status text + stream preview
    case expanded  // Shows tool cards below
}

// MARK: - NotchViewModel

@MainActor
final class NotchViewModel: ObservableObject {
    enum InteractionReason: String, Hashable {
        case filePicker
        case settingsWindow
        case externalModal
    }

    enum State: Equatable {
        case closed, working, open, expanded

        var persistedValue: String {
            switch self {
            case .closed: return "closed"
            case .working: return "working"
            case .open: return "open"
            case .expanded: return "expanded"
            }
        }

        init?(persistedValue: String) {
            switch persistedValue {
            case "closed": self = .closed
            case "working": self = .working
            case "open": self = .open
            case "expanded": self = .expanded
            default: return nil
            }
        }
    }

    @Published private(set) var state: State = .closed
    @Published private(set) var notchSize: CGSize
    @Published private(set) var closedNotchSize: CGSize
    @Published var activeTab: NotchTab = .chat

    // Working state
    @Published var workingStatusText: String = ""
    @Published var showCompletionGlow: Bool = false
    /// Set by ChatViewModel when AI is processing/streaming.
    @Published var isAIProcessing: Bool = false
    /// True when the model has started sending real events (thinking/tokens/tools).
    @Published var hasReceivedFirstEvent: Bool = false
    @Published var workingPhase: String = ""
    @Published var workingPhaseLabel: String = ""
    @Published var workingToolName: String? = nil
    @Published var workingStreamPreview: String = ""
    @Published var tickerWords: [String] = []
    @Published var workingProgress: WorkingProgress? = nil
    @Published var workingHITLRequest: HITLRequest? = nil
    @Published var isBackendConnected: Bool = false
    @Published var hitlContentHeight: CGFloat = 0
    @Published var workingTier: WorkingTier = .compact
    private var completionGlowTask: Task<Void, Never>?
    private var streamPreviewDebounceTask: Task<Void, Never>?
    private var lastStreamPreviewUpdate: Date = .distantPast

    // Sizing constants
    let openNotchSize   = CGSize(width: 640, height: 190)
    let expandedNotchSize = CGSize(width: 640, height: 500)
    private let shadowPadding: CGFloat = 20

    private var hoverOpenTask: Task<Void, Never>?
    private var hoverCloseTask: Task<Void, Never>?
    private var protectedReleaseTasks: [InteractionReason: Task<Void, Never>] = [:]
    private var preferredOpenState: State = .expanded

    /// When true, suppress hover-exit auto-close (e.g. user is typing or streaming).
    @Published var isUserInteracting: Bool = false
    @Published private(set) var protectedInteractions: Set<InteractionReason> = []

    var hasProtectedInteraction: Bool { !protectedInteractions.isEmpty }
    var shouldSuspendAutoClose: Bool { isUserInteracting || hasProtectedInteraction }

    private let defaults = UserDefaults.standard
    private let stateKey = "jarvis.notch.state"
    private let tabKey = "jarvis.notch.activeTab"
    private let preferredOpenStateKey = "jarvis.notch.preferredOpenState"

    /// Window must be large enough for the biggest possible state + shadow.
    var windowSize: CGSize {
        CGSize(width: expandedNotchSize.width,
               height: expandedNotchSize.height + shadowPadding)
    }

    /// Working state size: adapts for compact (centered text) vs expanded (tool cards).
    var workingNotchSize: CGSize {
        let tierHeight: CGFloat
        switch workingTier {
        case .compact:
            tierHeight = closedNotchSize.height + 44
        case .expanded:
            tierHeight = closedNotchSize.height + 120
        }
        let hitlExtra: CGFloat = workingHITLRequest != nil ? max(hitlContentHeight, 45) : 0
        return CGSize(width: max(closedNotchSize.width + 100, 340),
                      height: tierHeight + hitlExtra)
    }

    /// Size of the currently active state.
    var currentTargetSize: CGSize {
        switch state {
        case .closed:   return closedNotchSize
        case .working:  return workingNotchSize
        case .open:     return openNotchSize
        case .expanded: return expandedNotchSize
        }
    }

    init(screen: NSScreen? = NSScreen.main) {
        let closedSize = Self.computeClosedNotchSize(for: screen)
        closedNotchSize = closedSize
        notchSize = closedSize

        if let savedTab = defaults.string(forKey: tabKey),
           let tab = NotchTab(rawValue: savedTab) {
            activeTab = tab
        }
        if let savedPreferred = defaults.string(forKey: preferredOpenStateKey),
           let state = State(persistedValue: savedPreferred),
           state != .closed {
            preferredOpenState = state
        }

        let restoredState = defaults.string(forKey: stateKey)
            .flatMap(State.init(persistedValue:)) ?? .closed
        state = restoredState
        notchSize = size(for: restoredState)
    }

    // MARK: - State transitions

    func refreshClosedSize(for screen: NSScreen?) {
        let updatedSize = Self.computeClosedNotchSize(for: screen)
        closedNotchSize = updatedSize
        if state == .closed {
            withAnimation(JarvisAnimation.gentle) {
                notchSize = updatedSize
            }
        }
    }

    func open() {
        cancelHoverTasks()
        withAnimation(JarvisAnimation.standard) {
            state = .open
            notchSize = openNotchSize
        }
        preferredOpenState = .open
        persistState()
    }

    func expand() {
        cancelHoverTasks()
        withAnimation(JarvisAnimation.standard) {
            state = .expanded
            notchSize = expandedNotchSize
        }
        preferredOpenState = .expanded
        persistState()
    }

    func close() {
        cancelHoverTasks()
        if state != .closed && state != .working {
            switch activeTab {
            case .chat, .history:
                preferredOpenState = .expanded
            case .voice:
                preferredOpenState = state
            }
        }
        clearWorkingDisplay()
        withAnimation(JarvisAnimation.standard) {
            state = .closed
            notchSize = closedNotchSize
        }
        persistState()
    }

    /// Transition to the working state (shows status text below camera).
    func enterWorkingState(statusText: String = "") {
        cancelHoverTasks()
        if state != .closed && state != .working {
            switch activeTab {
            case .chat, .history:
                preferredOpenState = .expanded
            case .voice:
                preferredOpenState = state
            }
        }
        workingStatusText = statusText
        showCompletionGlow = false
        workingTier = .compact
        completionGlowTask?.cancel()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
            state = .working
            notchSize = workingNotchSize
        }
        persistState()
    }

    // MARK: - Phase icon

    /// Emoji icon for the current working phase, used in centered working state.
    var phaseIcon: String {
        switch workingPhase.lowercased() {
        case "planning", "thinking": return "🧠"
        case "searching": return "🔍"
        case "executing", "writing": return "✨"
        case "verifying": return "✅"
        case "responding": return "💬"
        case "summarizing": return "📝"
        default: return "⚡"
        }
    }

    // MARK: - Working tier transitions

    func expandWorkingTier() {
        withAnimation(JarvisAnimation.snappy) {
            workingTier = .expanded
            if state == .working { notchSize = workingNotchSize }
        }
    }

    func collapseWorkingTier() {
        withAnimation(JarvisAnimation.snappy) {
            workingTier = .compact
            if state == .working { notchSize = workingNotchSize }
        }
    }

    /// Update the status text shown in working state.
    func updateWorkingStatus(_ text: String) {
        workingStatusText = text
    }

    func updateWorkingPhase(_ phase: String, label: String) {
        withAnimation(.easeInOut(duration: 0.5)) {
            workingPhase = phase
            workingPhaseLabel = label
        }
    }

    func updateWorkingTool(_ toolName: String?) {
        withAnimation(JarvisAnimation.quick) {
            workingToolName = toolName
        }
        if toolName != nil && workingTier == .compact {
            expandWorkingTier()
        } else if toolName == nil && workingTier == .expanded {
            collapseWorkingTier()
        }
    }

    func updateWorkingStreamPreview(_ text: String) {
        let now = Date()
        let minInterval: TimeInterval = workingTier == .compact ? 0.5 : 0.1
        guard now.timeIntervalSince(lastStreamPreviewUpdate) >= minInterval else { return }
        lastStreamPreviewUpdate = now
        let charLimit = workingTier == .compact ? 30 : 60
        workingStreamPreview = String(text.suffix(charLimit))
    }

    func updateTickerWords(_ text: String) {
        let wordCount = workingTier == .compact ? 3 : 5
        let words = text.split(whereSeparator: { $0.isWhitespace || $0.isNewline })
            .suffix(wordCount)
            .map(String.init)
        if words != tickerWords {
            tickerWords = words
        }
    }

    func updateWorkingProgress(completed: Int, total: Int) {
        workingProgress = WorkingProgress(completed: completed, total: total)
    }

    func showWorkingHITL(_ request: HITLRequest) {
        withAnimation(JarvisAnimation.quick) {
            workingHITLRequest = request
            if state == .working {
                notchSize = workingNotchSize
            }
        }
    }

    func clearWorkingHITL() {
        withAnimation(JarvisAnimation.quick) {
            workingHITLRequest = nil
            if state == .working {
                notchSize = workingNotchSize
            }
        }
    }

    /// Mark working state as complete — show green checkmark, hold 1.5s, then close.
    func triggerCompletionGlow() {
        guard state == .working else { return }
        withAnimation(JarvisAnimation.quick) {
            showCompletionGlow = true
            workingStatusText = "Done"
        }
        completionGlowTask?.cancel()
        completionGlowTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            guard let self else { return }
            withAnimation(JarvisAnimation.standard) {
                self.clearWorkingDisplay()
                self.state = .closed
                self.notchSize = self.closedNotchSize
            }
            self.persistState()
        }
    }

    /// Clear all rich working state properties.
    func clearWorkingDisplay() {
        workingPhase = ""
        workingPhaseLabel = ""
        workingToolName = nil
        workingStreamPreview = ""
        tickerWords = []
        workingProgress = nil
        workingHITLRequest = nil
        workingStatusText = ""
        showCompletionGlow = false
        workingTier = .compact
        hasReceivedFirstEvent = false
        streamPreviewDebounceTask?.cancel()
    }

    /// Show error briefly (1.5s) then close.
    func showWorkingError(_ message: String) {
        withAnimation(JarvisAnimation.quick) {
            workingStatusText = message
            showCompletionGlow = false
        }
        completionGlowTask?.cancel()
        completionGlowTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            guard let self else { return }
            withAnimation(JarvisAnimation.standard) {
                self.clearWorkingDisplay()
                self.state = .closed
                self.notchSize = self.closedNotchSize
            }
            self.persistState()
        }
    }

    func reopenFromClosed() {
        guard state == .closed || state == .working else { return }
        completionGlowTask?.cancel()
        showCompletionGlow = false
        clearWorkingDisplay()
        switch preferredOpenState {
        case .open:
            open()
        case .expanded:
            expand()
        case .closed, .working:
            open()
        }
    }

    /// Auto-expand when switching to a tab that needs more space.
    func selectTab(_ tab: NotchTab) {
        withAnimation(JarvisAnimation.quick) {
            activeTab = tab
        }
        defaults.set(tab.rawValue, forKey: tabKey)
        switch tab {
        case .chat, .history:
            if state != .expanded { expand() }
        case .voice:
            if state == .closed { open() }
        }
    }

    // MARK: - Hover

    func hoverEntered(delay: TimeInterval = 0.3) {
        hoverCloseTask?.cancel()
        guard state == .closed || state == .working else { return }
        hoverOpenTask?.cancel()
        hoverOpenTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.reopenFromClosed()
        }
    }

    func hoverExited(delay: TimeInterval = 0.2) {
        hoverOpenTask?.cancel()
        guard state != .closed && state != .working else { return }
        // Don't auto-close while file picker is active
        guard !protectedInteractions.contains(.filePicker) else { return }
        hoverCloseTask?.cancel()
        hoverCloseTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            guard let self else { return }
            if self.isAIProcessing {
                self.enterWorkingState(statusText: self.workingStatusText)
            } else {
                self.close()
            }
        }
    }

    /// Called when user clicks outside the notch window — always close immediately.
    func clickedOutside() {
        guard state != .closed && state != .working else { return }
        guard !hasProtectedInteraction else { return }
        if isAIProcessing {
            enterWorkingState(statusText: workingStatusText)
        } else {
            close()
        }
    }

    func beginProtectedInteraction(_ reason: InteractionReason) {
        protectedReleaseTasks[reason]?.cancel()
        protectedReleaseTasks[reason] = nil
        protectedInteractions.insert(reason)
        hoverCloseTask?.cancel()
    }

    func endProtectedInteraction(_ reason: InteractionReason, delay: TimeInterval = 0) {
        protectedReleaseTasks[reason]?.cancel()
        protectedReleaseTasks[reason] = nil
        guard delay > 0 else {
            protectedInteractions.remove(reason)
            return
        }
        protectedReleaseTasks[reason] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self else { return }
                self.protectedInteractions.remove(reason)
                self.protectedReleaseTasks[reason] = nil
            }
        }
    }

    func cancelHoverTasks() {
        hoverOpenTask?.cancel()
        hoverCloseTask?.cancel()
    }

    deinit {
        hoverOpenTask?.cancel()
        hoverCloseTask?.cancel()
        completionGlowTask?.cancel()
        streamPreviewDebounceTask?.cancel()
        for task in protectedReleaseTasks.values {
            task.cancel()
        }
    }

    private func size(for state: State) -> CGSize {
        switch state {
        case .closed: return closedNotchSize
        case .working: return workingNotchSize
        case .open: return openNotchSize
        case .expanded: return expandedNotchSize
        }
    }

    private func persistState() {
        defaults.set(state.persistedValue, forKey: stateKey)
        defaults.set(preferredOpenState.persistedValue, forKey: preferredOpenStateKey)
        defaults.set(activeTab.rawValue, forKey: tabKey)
    }

    // MARK: - Closed notch geometry

    static func computeClosedNotchSize(for screen: NSScreen?) -> CGSize {
        guard let screen else { return CGSize(width: 185, height: 32) }

        var notchWidth: CGFloat = 185
        var notchHeight: CGFloat = 32

        if #available(macOS 12.0, *),
           let left = screen.auxiliaryTopLeftArea?.width,
           let right = screen.auxiliaryTopRightArea?.width {
            notchWidth = screen.frame.width - left - right + 4
        }

        if screen.safeAreaInsets.top > 0 {
            notchHeight = screen.safeAreaInsets.top
        } else {
            notchHeight = max(30, screen.frame.maxY - screen.visibleFrame.maxY)
        }

        return CGSize(width: notchWidth, height: notchHeight)
    }
}
