import AppKit
import SwiftUI

// MARK: - Inline File Token Attachment

/// NSTextAttachment that renders a file-reference chip inline.
private final class FileTokenAttachment: NSTextAttachment, @unchecked Sendable {
    let filePath: String

    init(filePath: String) {
        self.filePath = filePath
        super.init(data: nil, ofType: nil)
        self.image = Self.renderChipImage(for: filePath)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) { fatalError() }

    private static func renderChipImage(for path: String) -> NSImage {
        let name = (path as NSString).lastPathComponent
        let font = NSFont.systemFont(ofSize: 11, weight: .medium)
        let textSize = (name as NSString).size(withAttributes: [.font: font])
        let hPad: CGFloat = 7
        let iconW: CGFloat = 12
        let gap: CGFloat = 3
        let vPad: CGFloat = 3
        let w = hPad + iconW + gap + ceil(textSize.width) + hPad
        let h = ceil(textSize.height) + vPad * 2

        let img = NSImage(size: NSSize(width: w, height: h))
        img.lockFocus()

        let chipRect = NSRect(x: 0, y: 0, width: w, height: h)
        let bg = NSBezierPath(roundedRect: chipRect.insetBy(dx: 0.5, dy: 0.5), xRadius: 5, yRadius: 5)
        NSColor(calibratedRed: 0.22, green: 0.35, blue: 0.55, alpha: 1.0).setFill()
        bg.fill()
        NSColor(calibratedRed: 0.35, green: 0.50, blue: 0.70, alpha: 0.5).setStroke()
        bg.lineWidth = 0.5
        bg.stroke()

        let iconAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 9),
            .foregroundColor: NSColor.white.withAlphaComponent(0.7),
        ]
        ("📄" as NSString).draw(
            at: NSPoint(x: hPad - 1, y: (h - 12) / 2),
            withAttributes: iconAttrs
        )

        let textAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white.withAlphaComponent(0.9),
        ]
        (name as NSString).draw(
            at: NSPoint(x: hPad + iconW + gap, y: vPad - 1),
            withAttributes: textAttrs
        )

        img.unlockFocus()
        return img
    }
}

/// Info passed to the coordinator when a @mention is accepted.
private struct MentionReplacement {
    let query: String
    let filePath: String
}

/// Minimal input pill — text field, inline file chips, send/stop.
struct ChatInputBar: View {
    @EnvironmentObject private var chatVM: ChatViewModel
    @EnvironmentObject private var vm: NotchViewModel

    @State private var isComposerFocused = false
    @State private var textViewHeight: CGFloat = ChatInputBar.singleLineHeight
    @State private var composerResetToken: UUID = UUID()
    @State private var composerText: String = ""

    // @mention state
    @State private var showMentionPopup = false
    @State private var mentionQuery = ""
    @State private var mentionSelectedIndex = 0
    @State private var mentionStartIndex: String.Index?

    // Inline file token state
    @State private var pendingFileInserts: [String] = []
    @State private var fileInsertToken: UUID = UUID()
    @State private var mentionReplacement: MentionReplacement? = nil
    @State private var mentionReplaceToken: UUID = UUID()

    fileprivate static let composerFont = NSFont.systemFont(ofSize: 14)
    fileprivate static let singleLineHeight: CGFloat = {
        let font = composerFont
        return ceil(font.ascender - font.descender + font.leading) + 2
    }()
    fileprivate static let maxTextHeight: CGFloat = {
        let font = composerFont
        return ceil(font.ascender - font.descender + font.leading) * 5 + 2
    }()

    private var mentionResults: [String] {
        chatVM.mentionSearch(query: mentionQuery)
    }

    private var hasText: Bool {
        !composerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !chatVM.attachedFiles.isEmpty
    }

    var body: some View {
        VStack(spacing: 4) {
            // Editing indicator
            if chatVM.editingMessageId != nil {
                editingBanner
            }

            inputFieldRow
        }
        .animation(JarvisAnimation.micro, value: isComposerFocused)
        .animation(JarvisAnimation.quick, value: chatVM.attachedFiles.count)
        .padding(.horizontal, 3)
        .padding(.bottom, 1)
        .onAppear {
            composerText = chatVM.inputText
            composerResetToken = UUID()
        }
        .onChange(of: isComposerFocused) { _, focused in
            vm.isUserInteracting = focused || chatVM.isStreaming
        }
        .onChange(of: chatVM.isStreaming) { _, streaming in
            vm.isUserInteracting = isComposerFocused || streaming
        }
        .onChange(of: chatVM.inputText) { _, newValue in
            guard newValue != composerText else { return }
            composerText = newValue
            composerResetToken = UUID()
        }
        .onChange(of: composerText) { _, newText in
            detectMention(in: newText)
        }
        .onChange(of: chatVM.attachedFiles) { old, new in
            let added = new.filter { !old.contains($0) }
            if !added.isEmpty {
                pendingFileInserts = added
                fileInsertToken = UUID()
            }
        }
    }

    // MARK: - Editing Banner

    private var editingBanner: some View {
        HStack(spacing: 6) {
            Image(systemName: "pencil")
                .font(JarvisTypography.caption)
                .foregroundStyle(JarvisColors.accent)
            Text("Editing message")
                .font(JarvisTypography.caption)
                .foregroundStyle(JarvisColors.textSecondary)
            Spacer()
            Button {
                chatVM.editingMessageId = nil
                chatVM.inputText = ""
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(JarvisTypography.caption)
                    .foregroundStyle(JarvisColors.textTertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    // MARK: - Input Field Row

    private var inputFieldRow: some View {
        HStack(alignment: .bottom, spacing: 8) {
            fileAttachButton
                .frame(width: 28, height: 28)
            inputCapsule
            actionButton
                .frame(width: 28, height: 28)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 1)
    }

    // MARK: - File Attachment Button

    private var fileAttachButton: some View {
        Button {
            pickFiles()
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(JarvisColors.textTertiary)
        }
        .buttonStyle(ScalePressButtonStyle())
        .help("Attach files")
        .accessibilityLabel("Attach files")
        .disabled(chatVM.selectedDirectory == nil)
    }

    private func pickFiles() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Attach"
        panel.message = "Select files to reference in your message"
        panel.level = NSWindow.Level(.init(Int32(NSWindow.Level.mainMenu.rawValue) + 4))
        if let dir = chatVM.selectedDirectory {
            panel.directoryURL = URL(fileURLWithPath: dir)
        }
        if panel.runModal() == .OK {
            chatVM.attachFiles(panel.urls)
        }
    }

    // MARK: - Input Capsule

    private var inputCapsule: some View {
        textField
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(JarvisColors.surfaceSecondary)
            .clipShape(RoundedRectangle(cornerRadius: capsuleCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: capsuleCornerRadius, style: .continuous)
                    .strokeBorder(
                        isComposerFocused ? JarvisColors.accent.opacity(0.5) : JarvisColors.border,
                        lineWidth: 1
                    )
            )
            .shadow(color: isComposerFocused ? JarvisColors.accent.opacity(0.3) : .clear, radius: 2)
            .animation(JarvisAnimation.micro, value: isComposerFocused)
            .overlay(alignment: .topLeading) {
                if showMentionPopup && !mentionResults.isEmpty {
                    MentionPopupView(
                        results: mentionResults,
                        selectedIndex: mentionSelectedIndex,
                        onSelect: { selectMention($0) }
                    )
                    .offset(y: textViewHeight + 12)
                    .frame(maxWidth: 380)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .zIndex(100)
                }
            }
    }

    private var capsuleCornerRadius: CGFloat {
        textViewHeight > ChatInputBar.singleLineHeight ? 12 : 16
    }

    // MARK: - Text Field

    private var inputDisabled: Bool {
        chatVM.isStreaming || chatVM.selectedDirectory == nil
    }

    private var textField: some View {
        ZStack(alignment: .topLeading) {
            if composerText.isEmpty {
                Text(placeholderText)
                    .font(JarvisTypography.subheadline)
                    .foregroundStyle(JarvisColors.textTertiary)
                    .padding(.top, 1)
                    .padding(.leading, 4)
                    .allowsHitTesting(false)
            }
            ComposerTextView(
                text: $composerText,
                resetToken: composerResetToken,
                isDisabled: inputDisabled,
                filesToInsert: pendingFileInserts,
                fileInsertToken: fileInsertToken,
                mentionToReplace: mentionReplacement,
                mentionReplaceToken: mentionReplaceToken,
                onSubmit: {
                    sendMessage()
                    return true
                },
                onFocusChange: { focused in
                    isComposerFocused = focused
                },
                onHeightChange: { newHeight in
                    let clamped = min(max(newHeight, ChatInputBar.singleLineHeight), ChatInputBar.maxTextHeight)
                    textViewHeight = clamped
                },
                onFileDrop: { urls in
                    chatVM.attachFiles(urls)
                },
                onMentionKey: { event in
                    handleMentionKeyEvent(event)
                },
                onFileRemoved: { path in
                    chatVM.removeAttachedFile(path: path)
                }
            )
            .frame(height: textViewHeight)
            .animation(JarvisAnimation.quick, value: textViewHeight)
            .accessibilityLabel("Message input")
        }
    }

    private var placeholderText: String {
        if chatVM.selectedDirectory == nil {
            return "Select a directory to start…"
        } else if chatVM.isStreaming {
            return "Jarvis is responding…"
        } else {
            return "Message Jarvis…"
        }
    }

    // MARK: - Action Button (send / stop)

    private var actionButton: some View {
        Group {
            if chatVM.isStreaming {
                Button { chatVM.stopStreaming() } label: {
                    Image(systemName: "stop.circle.fill")
                        .font(JarvisTypography.display)
                        .foregroundStyle(JarvisColors.error)
                }
                .buttonStyle(ScalePressButtonStyle())
                .accessibilityLabel("Stop generating")
                .transition(.opacity)
            } else {
                Button { sendMessage() } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(JarvisTypography.display)
                        .foregroundStyle(hasText && !inputDisabled ? .blue : .secondary)
                }
                .buttonStyle(ScalePressButtonStyle())
                .disabled(!hasText || inputDisabled)
                .accessibilityLabel("Send message")
                .transition(.opacity)
            }
        }
        .animation(JarvisAnimation.micro, value: chatVM.isStreaming)
        .animation(JarvisAnimation.snappy, value: hasText)
    }

    // MARK: - Send

    private func sendMessage() {
        guard hasText else { return }
        chatVM.sendMessage(text: composerText)
        composerText = ""
        composerResetToken = UUID()
    }

    // MARK: - @Mention Detection

    private func detectMention(in text: String) {
        // Find the last @ that isn't preceded by a non-whitespace char
        guard let atRange = text.range(of: "@", options: .backwards) else {
            dismissMention()
            return
        }
        // Check that @ is at start or preceded by whitespace/newline
        if atRange.lowerBound != text.startIndex {
            let before = text[text.index(before: atRange.lowerBound)]
            if !before.isWhitespace && before != "\n" {
                dismissMention()
                return
            }
        }
        let afterAt = text[atRange.upperBound...]
        // If there's a space after the query, dismiss
        if afterAt.contains(" ") || afterAt.contains("\n") {
            dismissMention()
            return
        }
        let query = String(afterAt)
        mentionStartIndex = atRange.lowerBound
        mentionQuery = query
        mentionSelectedIndex = 0
        showMentionPopup = true
    }

    private func selectMention(_ path: String) {
        guard mentionStartIndex != nil else { return }
        // Replace @query with an inline file token via the coordinator
        if let dir = chatVM.selectedDirectory {
            let fullPath = dir + "/" + path
            mentionReplacement = MentionReplacement(query: mentionQuery, filePath: fullPath)
            mentionReplaceToken = UUID()
            chatVM.attachFiles([URL(fileURLWithPath: fullPath)])
        }
        dismissMention()
    }

    private func dismissMention() {
        showMentionPopup = false
        mentionQuery = ""
        mentionStartIndex = nil
        mentionSelectedIndex = 0
    }

    func handleMentionKeyEvent(_ event: NSEvent) -> Bool {
        guard showMentionPopup, !mentionResults.isEmpty else { return false }
        switch event.keyCode {
        case 125: // down
            mentionSelectedIndex = min(mentionSelectedIndex + 1, mentionResults.count - 1)
            return true
        case 126: // up
            mentionSelectedIndex = max(mentionSelectedIndex - 1, 0)
            return true
        case 36, 76: // return/enter
            selectMention(mentionResults[mentionSelectedIndex])
            return true
        case 53: // escape
            dismissMention()
            return true
        default:
            return false
        }
    }
}

// MARK: - Composer NSTextView (with inline file tokens + drag-and-drop)

private struct ComposerTextView: NSViewRepresentable {
    @Binding var text: String

    let resetToken: UUID
    let isDisabled: Bool

    // Inline file token insertion
    let filesToInsert: [String]
    let fileInsertToken: UUID
    let mentionToReplace: MentionReplacement?
    let mentionReplaceToken: UUID

    let onSubmit: () -> Bool
    let onFocusChange: (Bool) -> Void
    let onHeightChange: (CGFloat) -> Void
    let onFileDrop: ([URL]) -> Void
    let onMentionKey: (NSEvent) -> Bool
    let onFileRemoved: (String) -> Void

    fileprivate static let defaultAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 14),
        .foregroundColor: NSColor(JarvisColors.textPrimary),
    ]

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay

        let textView = InputNSTextView(frame: .zero)
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.isRichText = true
        textView.importsGraphics = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.font = NSFont.systemFont(ofSize: 14)
        textView.textColor = .white
        textView.insertionPointColor = .white
        textView.allowsUndo = true
        textView.textContainerInset = NSSize(width: 0, height: 1)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.minSize = NSSize(width: 0, height: ChatInputBar.singleLineHeight)
        textView.typingAttributes = Self.defaultAttributes
        textView.keyEventHandler = { [weak coordinator = context.coordinator] event in
            coordinator?.handleKeyEvent(event) ?? false
        }
        textView.focusChangeHandler = onFocusChange
        textView.fileDropHandler = { [weak coordinator = context.coordinator] urls in
            coordinator?.parent.onFileDrop(urls)
        }

        textView.registerForDraggedTypes([.fileURL])

        let initial = NSAttributedString(string: text, attributes: Self.defaultAttributes)
        textView.textStorage?.setAttributedString(initial)
        textView.setSelectedRange(NSRange(location: initial.length, length: 0))

        scrollView.documentView = textView
        context.coordinator.textView = textView
        context.coordinator.appliedResetToken = resetToken
        context.coordinator.lastFileInsertToken = fileInsertToken
        context.coordinator.lastMentionReplaceToken = mentionReplaceToken
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = context.coordinator.textView else { return }

        textView.isEditable = !isDisabled
        textView.isSelectable = !isDisabled
        textView.keyEventHandler = { [weak coordinator = context.coordinator] event in
            coordinator?.handleKeyEvent(event) ?? false
        }
        textView.focusChangeHandler = onFocusChange
        textView.fileDropHandler = { [weak coordinator = context.coordinator] urls in
            coordinator?.parent.onFileDrop(urls)
        }

        // Handle full reset (send / external text change)
        if context.coordinator.appliedResetToken != resetToken {
            context.coordinator.appliedResetToken = resetToken
            context.coordinator.withSuppressedUpdates {
                let attributed = NSAttributedString(string: text, attributes: Self.defaultAttributes)
                textView.textStorage?.setAttributedString(attributed)
                textView.setSelectedRange(NSRange(location: attributed.length, length: 0))
                textView.typingAttributes = Self.defaultAttributes
            }
            context.coordinator.knownTokenPaths = []
            context.coordinator.recalculateHeight()
        }

        // Handle @mention → inline token replacement (before generic insertion)
        if context.coordinator.lastMentionReplaceToken != mentionReplaceToken {
            context.coordinator.lastMentionReplaceToken = mentionReplaceToken
            if let mention = mentionToReplace {
                context.coordinator.replaceMentionWithToken(mention)
            }
        }

        // Handle pending file token insertions
        if context.coordinator.lastFileInsertToken != fileInsertToken {
            context.coordinator.lastFileInsertToken = fileInsertToken
            if !filesToInsert.isEmpty {
                context.coordinator.insertFileTokens(filesToInsert)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ComposerTextView
        weak var textView: InputNSTextView?
        var appliedResetToken: UUID?
        var lastFileInsertToken: UUID?
        var lastMentionReplaceToken: UUID?
        var knownTokenPaths: Set<String> = []

        private var suppressUpdates = false

        init(_ parent: ComposerTextView) {
            self.parent = parent
        }

        func withSuppressedUpdates(_ action: () -> Void) {
            suppressUpdates = true
            action()
            suppressUpdates = false
        }

        func handleKeyEvent(_ event: NSEvent) -> Bool {
            if parent.onMentionKey(event) {
                return true
            }
            switch event.keyCode {
            case 36, 76: // return / enter
                if event.modifierFlags.contains(.shift) {
                    return false
                }
                return parent.onSubmit()
            case 53: // escape
                return false
            default:
                return false
            }
        }

        // MARK: - File Token Insertion

        func insertFileTokens(_ paths: [String]) {
            guard let textView, let storage = textView.textStorage else { return }
            let newPaths = paths.filter { !knownTokenPaths.contains($0) }
            guard !newPaths.isEmpty else { return }

            withSuppressedUpdates {
                for path in newPaths {
                    let attachment = FileTokenAttachment(filePath: path)
                    let attrStr = NSAttributedString(attachment: attachment)
                    let insertAt = textView.selectedRange().location
                    storage.insert(attrStr, at: insertAt)
                    textView.setSelectedRange(NSRange(location: insertAt + 1, length: 0))
                    textView.typingAttributes = ComposerTextView.defaultAttributes
                    knownTokenPaths.insert(path)
                }
            }
            syncPlainText()
            recalculateHeight()
        }

        func replaceMentionWithToken(_ mention: MentionReplacement) {
            guard let textView, let storage = textView.textStorage else { return }
            guard !knownTokenPaths.contains(mention.filePath) else { return }

            let searchStr = "@" + mention.query
            let nsString = textView.string as NSString
            let range = nsString.range(of: searchStr, options: .backwards)
            guard range.location != NSNotFound else { return }

            withSuppressedUpdates {
                let attachment = FileTokenAttachment(filePath: mention.filePath)
                let attrStr = NSAttributedString(attachment: attachment)
                storage.replaceCharacters(in: range, with: attrStr)
                textView.setSelectedRange(NSRange(location: range.location + 1, length: 0))
                textView.typingAttributes = ComposerTextView.defaultAttributes
                knownTokenPaths.insert(mention.filePath)
            }
            syncPlainText()
            recalculateHeight()
        }

        // MARK: - Text / File Sync

        private func syncPlainText() {
            guard let textView else { return }
            let plainText = textView.string.replacingOccurrences(of: "\u{FFFC}", with: "")
            if parent.text != plainText {
                parent.text = plainText
            }
        }

        func textDidChange(_ notification: Notification) {
            guard !suppressUpdates, let textView, let storage = textView.textStorage else { return }

            // Sync plain text (strip attachment replacement characters)
            syncPlainText()

            // Detect removed tokens
            var currentPaths: Set<String> = []
            storage.enumerateAttribute(
                .attachment,
                in: NSRange(location: 0, length: storage.length)
            ) { value, _, _ in
                if let token = value as? FileTokenAttachment {
                    currentPaths.insert(token.filePath)
                }
            }
            let removed = knownTokenPaths.subtracting(currentPaths)
            knownTokenPaths = currentPaths
            for path in removed {
                parent.onFileRemoved(path)
            }

            // Ensure typing attributes stay normal after attachments
            textView.typingAttributes = ComposerTextView.defaultAttributes

            recalculateHeight()
        }

        func recalculateHeight() {
            guard let textView,
                  let layoutManager = textView.layoutManager,
                  let textContainer = textView.textContainer else { return }
            layoutManager.ensureLayout(for: textContainer)
            let usedHeight = layoutManager.usedRect(for: textContainer).height
            let inset = textView.textContainerInset.height * 2
            let newHeight = min(
                max(usedHeight + inset, ChatInputBar.singleLineHeight),
                ChatInputBar.maxTextHeight
            )
            DispatchQueue.main.async { [parent] in
                parent.onHeightChange(newHeight)
            }
        }
    }
}

@MainActor
private final class InputNSTextView: NSTextView {
    var keyEventHandler: ((NSEvent) -> Bool)?
    var focusChangeHandler: ((Bool) -> Void)?
    var fileDropHandler: (([URL]) -> Void)?

    override var focusRingType: NSFocusRingType {
        get { .none }
        set {}
    }

    override func keyDown(with event: NSEvent) {
        if keyEventHandler?(event) == true {
            return
        }
        super.keyDown(with: event)
    }

    override func becomeFirstResponder() -> Bool {
        let didBecome = super.becomeFirstResponder()
        if didBecome {
            focusChangeHandler?(true)
        }
        return didBecome
    }

    override func resignFirstResponder() -> Bool {
        let didResign = super.resignFirstResponder()
        if didResign {
            focusChangeHandler?(false)
        }
        return didResign
    }

    // MARK: - Drag and Drop

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        if sender.draggingPasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) {
            return .copy
        }
        return super.draggingEntered(sender)
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        if let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            fileDropHandler?(urls)
            return true
        }
        return super.performDragOperation(sender)
    }

    // MARK: - Paste as plain text (strip formatting)

    override func paste(_ sender: Any?) {
        pasteAsPlainText(sender)
    }
}

// MARK: - Scale Press Button Style

private struct ScalePressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1.0)
            .animation(JarvisAnimation.bouncy, value: configuration.isPressed)
    }
}
