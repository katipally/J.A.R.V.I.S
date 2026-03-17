import SwiftUI

/// Renders markdown content with code blocks, inline formatting, headings, and LaTeX math.
struct MarkdownTextView: View {
    let content: String
    /// When true, mermaid blocks render as plain code blocks (incomplete during streaming).
    var isStreaming: Bool = false

    /// Incremental parse state — caches previously parsed blocks to avoid
    /// full re-parse on each token during streaming.
    @State private var parseState: MarkdownBlockParser.IncrementalParseState?

    private var blocks: [MarkdownBlock] {
        parseState?.blocks ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if blocks.isEmpty && !content.isEmpty {
                // Fallback: show raw text while async parse is in flight.
                // This prevents a blank view when .task(id:) keeps restarting
                // during rapid streaming updates.
                inlineMarkdownText(content)
                    .textSelection(.enabled)
            } else {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    blockView(block)
                }
            }
        }
        .task(id: content) {
            let text = content
            let prev = parseState
            let newState = await MarkdownBlockParser.parseIncremental(text, previous: prev)
            if !Task.isCancelled {
                parseState = newState
            }
        }
    }

    @ViewBuilder
    private func blockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case .paragraph(let text):
            inlineMarkdownText(text)
                .textSelection(.enabled)

        case .mathBlock(let latex):
            MathBlockView(latex: latex)

        case .heading(let level, let text):
            Text(text)
                .font(.system(size: headingSize(level), weight: .bold))
                .foregroundStyle(JarvisColors.textPrimary)
                .padding(.top, 4)

        case .codeBlock(let lang, let code):
            CodeBlockView(language: lang, code: code)

        case .mermaidBlock(let code):
            MermaidDiagramContainer(code: code, isStreaming: isStreaming)

        case .bulletList(let items):
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("•")
                            .foregroundStyle(JarvisColors.textSecondary)
                        inlineMarkdownText(item)
                    }
                }
            }
            .padding(.leading, 8)

        case .numberedList(let items):
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(i + 1).")
                            .foregroundStyle(JarvisColors.textSecondary)
                            .font(JarvisTypography.codeBlock)
                        inlineMarkdownText(item)
                    }
                }
            }
            .padding(.leading, 8)

        case .blockquote(let text):
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(
                        LinearGradient(
                            colors: [JarvisColors.accent.opacity(0.4), JarvisColors.accent.opacity(0.15)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 3)
                Text(text)
                    .font(JarvisTypography.bodyLarge)
                    .foregroundStyle(JarvisColors.textSecondary)
                    .italic()
            }
            .padding(.vertical, 4)

        case .horizontalRule:
            Divider()
                .padding(.vertical, 4)

        case .table(let headers, let rows):
            MarkdownTableView(headers: headers, rows: rows)
        }
    }

    @ViewBuilder
    private func inlineMarkdownText(_ text: String) -> some View {
        let processed = processInlineMath(text)
        if let attributed = try? AttributedString(markdown: processed, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            Text(styleInlineCode(attributed))
                .font(JarvisTypography.body)
                .foregroundStyle(JarvisColors.textPrimary)
                .tint(JarvisColors.accent)
        } else {
            Text(processed)
                .font(JarvisTypography.body)
                .foregroundStyle(JarvisColors.textPrimary)
        }
    }

    /// Style inline code spans with monospace font and subtle background.
    private func styleInlineCode(_ source: AttributedString) -> AttributedString {
        var result = source
        for run in result.runs {
            if let intent = run.inlinePresentationIntent, intent.contains(.code) {
                result[run.range].font = JarvisTypography.codeSmall
                result[run.range].foregroundColor = JarvisColors.textPrimary
                result[run.range].backgroundColor = JarvisColors.border
            }
        }
        return result
    }

    /// Replace inline $...$ math with rendered Unicode.
    /// Skips dollar signs followed by digits (currency like $100).
    private func processInlineMath(_ text: String) -> String {
        var result = ""
        var remaining = text
        while let start = remaining.range(of: "$") {
            result += remaining[remaining.startIndex ..< start.lowerBound]
            let afterDollar = remaining[start.upperBound...]
            // Skip currency patterns: $100, $50.00 etc.
            if let firstChar = afterDollar.first, firstChar.isNumber {
                result += "$"
                remaining = String(afterDollar)
                continue
            }
            guard let end = afterDollar.range(of: "$") else {
                result += remaining[start.lowerBound...]
                return result
            }
            let mathContent = String(afterDollar[afterDollar.startIndex ..< end.lowerBound])
            if mathContent.isEmpty {
                result += "$"
                remaining = String(afterDollar)
            } else {
                let rendered = LatexRenderer.render(mathContent)
                result += rendered
                remaining = String(afterDollar[end.upperBound...])
            }
        }
        result += remaining
        return result
    }

    private func headingSize(_ level: Int) -> CGFloat {
        switch level {
        case 1: return 18
        case 2: return 16
        case 3: return 14
        default: return 13
        }
    }
}

// MARK: - Code block

struct CodeBlockView: View {
    let language: String?
    let code: String
    @State private var isCopied = false
    @State private var copyHover = false
    @State private var isBlockHovered = false
    @State private var isExpanded = false

    private var lines: [String] { code.components(separatedBy: "\n") }
    private var lineCount: Int { lines.count }
    private var isCollapsible: Bool { lineCount > 20 }
    private var showLineNumbers: Bool { lineCount > 5 }

    private var visibleCode: String {
        if isCollapsible && !isExpanded {
            return lines.prefix(10).joined(separator: "\n")
        }
        return code
    }

    private var visibleLineCount: Int {
        isCollapsible && !isExpanded ? min(10, lineCount) : lineCount
    }

    private var lineNumberText: String {
        (1...visibleLineCount).map(String.init).joined(separator: "\n")
    }

    private var gutterWidth: CGFloat { lineCount > 99 ? 36 : 24 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                // Code area with optional line numbers
                HStack(alignment: .top, spacing: 0) {
                    if showLineNumbers {
                        Text(lineNumberText)
                            .font(JarvisTypography.codeBlock)
                            .foregroundStyle(JarvisColors.textTertiary.opacity(0.5))
                            .multilineTextAlignment(.trailing)
                            .frame(width: gutterWidth, alignment: .trailing)
                            .padding(.leading, JarvisSpacing.md)
                            .padding(.vertical, JarvisSpacing.md)

                        Rectangle()
                            .fill(JarvisColors.separator)
                            .frame(width: 1)
                            .padding(.vertical, JarvisSpacing.sm)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(SyntaxHighlighter.highlight(visibleCode, language: language))
                            .font(JarvisTypography.codeBlock)
                            .textSelection(.enabled)
                            .padding(.horizontal, JarvisSpacing.md)
                            .padding(.vertical, JarvisSpacing.md)
                    }
                }

                // Top-right overlay: language label + copy button
                HStack(spacing: JarvisSpacing.xs) {
                    if let lang = language, !lang.isEmpty {
                        Text(lang)
                            .font(JarvisTypography.codeSmall)
                            .foregroundStyle(JarvisColors.textTertiary)
                            .padding(.horizontal, JarvisSpacing.sm)
                            .padding(.vertical, JarvisSpacing.xxs)
                            .background(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(JarvisColors.surface)
                            )
                    }

                    if isBlockHovered || isCopied {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(code, forType: .string)
                            withAnimation(JarvisAnimation.micro) { isCopied = true }
                            Task {
                                try? await Task.sleep(for: .seconds(1.5))
                                withAnimation(JarvisAnimation.micro) { isCopied = false }
                            }
                        } label: {
                            Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                                .font(JarvisTypography.footnote)
                                .contentTransition(.symbolEffect(.replace))
                                .foregroundStyle(
                                    isCopied ? JarvisColors.success.opacity(0.8) :
                                        (copyHover ? JarvisColors.textPrimary : JarvisColors.textTertiary)
                                )
                                .padding(JarvisSpacing.xxs)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(copyHover ? JarvisColors.border : .clear)
                                )
                        }
                        .buttonStyle(.plain)
                        .onHover { copyHover = $0 }
                        .animation(JarvisAnimation.micro, value: copyHover)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    }
                }
                .padding(JarvisSpacing.sm)
                .animation(JarvisAnimation.micro, value: isBlockHovered)
            }

            // Collapsible toggle for long blocks
            if isCollapsible {
                Rectangle()
                    .fill(JarvisColors.separator)
                    .frame(height: 0.5)

                Button {
                    withAnimation(JarvisAnimation.snappy) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: JarvisSpacing.xxs) {
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(JarvisTypography.micro)
                        Text(isExpanded ? "Show less" : "Show more (\(lineCount - 10) more lines)")
                            .font(JarvisTypography.caption)
                    }
                    .foregroundStyle(JarvisColors.accent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, JarvisSpacing.sm)
                }
                .buttonStyle(.plain)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(JarvisColors.surfaceSecondary)
        )
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onHover { isBlockHovered = $0 }
    }
}

// MARK: - Table view

struct MarkdownTableView: View {
    let headers: [String]
    let rows: [[String]]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                // Header row
                HStack(spacing: 0) {
                    ForEach(Array(headers.enumerated()), id: \.offset) { _, header in
                        Text(header)
                            .font(JarvisTypography.body.bold())
                            .foregroundStyle(JarvisColors.textPrimary)
                            .padding(.horizontal, JarvisSpacing.sm)
                            .padding(.vertical, JarvisSpacing.xxs + 2)
                            .frame(minWidth: 100, alignment: .leading)
                    }
                }

                Rectangle()
                    .fill(JarvisColors.separator)
                    .frame(height: 1)

                // Data rows
                ForEach(Array(rows.enumerated()), id: \.offset) { rowIdx, row in
                    HStack(spacing: 0) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                            Text(cell)
                                .font(JarvisTypography.body)
                                .foregroundStyle(JarvisColors.textSecondary)
                                .padding(.horizontal, JarvisSpacing.sm)
                                .padding(.vertical, JarvisSpacing.xxs)
                                .frame(minWidth: 100, alignment: .leading)
                        }
                    }
                    .background(rowIdx % 2 == 1 ? JarvisColors.surface.opacity(0.3) : Color.clear)
                }
            }
            .textSelection(.enabled)
        }
    }
}

// MARK: - Math block view

struct MathBlockView: View {
    let latex: String
    @State private var isCopied = false

    private var rendered: String { LatexRenderer.render(latex) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                HStack(spacing: 5) {
                    Circle()
                        .fill(JarvisColors.accent.opacity(0.7))
                        .frame(width: 6, height: 6)
                    Text("math")
                        .font(JarvisTypography.timestamp)
                        .foregroundStyle(JarvisColors.textTertiary)
                }
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(latex, forType: .string)
                    withAnimation(JarvisAnimation.micro) { isCopied = true }
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        withAnimation(JarvisAnimation.micro) { isCopied = false }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(JarvisTypography.micro)
                            .contentTransition(.symbolEffect(.replace))
                        Text(isCopied ? "Copied!" : "Copy")
                            .font(JarvisTypography.captionMedium)
                    }
                    .foregroundStyle(isCopied ? JarvisColors.success.opacity(0.8) : JarvisColors.textTertiary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(.clear))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(LinearGradient(colors: [JarvisColors.accent.opacity(0.06), .clear], startPoint: .leading, endPoint: .trailing))

            Rectangle()
                .fill(JarvisColors.separator)
                .frame(height: 0.5)

            // Rendered math
            Text(rendered)
                .font(JarvisTypography.codeBlock)
                .foregroundStyle(JarvisColors.textPrimary)
                .textSelection(.enabled)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
        }
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(JarvisColors.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(JarvisColors.accent.opacity(0.12), lineWidth: 0.5)
                )
        )
    }
}

// MARK: - Syntax Highlighter

/// Lightweight syntax highlighter producing an `AttributedString` with basic token coloring.
enum SyntaxHighlighter {

    private static let keywords: Set<String> = [
        "func", "let", "var", "if", "else", "for", "while", "return", "import", "struct",
        "class", "enum", "switch", "case", "default", "break", "continue", "guard", "self",
        "true", "false", "nil", "null", "async", "await", "try", "catch", "throw", "throws",
        "public", "private", "internal", "static", "final", "override", "protocol", "extension",
        "typealias", "where", "in", "as", "is", "some", "any",
        "def", "from", "with", "yield", "lambda", "pass", "raise", "except", "finally",
        "and", "or", "not", "None", "True", "False", "elif", "print",
        "const", "function", "new", "this", "typeof", "instanceof", "export", "require",
        "undefined", "void", "type", "interface", "implements", "extends",
        "fn", "mod", "use", "pub", "crate", "impl", "trait", "mut", "ref", "move",
        "match", "loop", "unsafe", "extern",
        "package", "range", "defer", "go", "chan", "select", "map",
    ]

    static func highlight(_ code: String, language: String?) -> AttributedString {
        var result = AttributedString()
        let lines = code.split(separator: "\n", omittingEmptySubsequences: false)
        let baseColor = JarvisColors.textPrimary // JarvisColors.textPrimary

        for (lineIdx, line) in lines.enumerated() {
            result.append(highlightLine(String(line), baseColor: baseColor))
            if lineIdx < lines.count - 1 {
                result.append(AttributedString("\n"))
            }
        }
        return result
    }

    private static func highlightLine(_ line: String, baseColor: Color) -> AttributedString {
        let trimmed = line.trimmingCharacters(in: .whitespaces)

        // Single-line comments
        if trimmed.hasPrefix("//") || trimmed.hasPrefix("#") {
            var s = AttributedString(line)
            s.foregroundColor = JarvisColors.textTertiary // JarvisColors.textTertiary
            return s
        }

        var result = AttributedString()
        let scanner = Scanner(string: line)
        scanner.charactersToBeSkipped = nil

        while !scanner.isAtEnd {
            if let ws = scanner.scanCharacters(from: .whitespaces) {
                var s = AttributedString(ws)
                s.foregroundColor = baseColor
                result.append(s)
                continue
            }

            // String literals (double-quote)
            if scanner.scanString("\"") != nil {
                var content = "\""
                var escaped = false
                while !scanner.isAtEnd {
                    guard let ch = scanner.scanCharacter() else { break }
                    content.append(ch)
                    if escaped { escaped = false; continue }
                    if ch == "\\" { escaped = true; continue }
                    if ch == "\"" { break }
                }
                var s = AttributedString(content)
                s.foregroundColor = JarvisColors.phaseVerifying // #6BD28A
                result.append(s)
                continue
            }

            // String literals (single-quote)
            if scanner.scanString("'") != nil {
                var content = "'"
                var escaped = false
                while !scanner.isAtEnd {
                    guard let ch = scanner.scanCharacter() else { break }
                    content.append(ch)
                    if escaped { escaped = false; continue }
                    if ch == "\\" { escaped = true; continue }
                    if ch == "'" { break }
                }
                var s = AttributedString(content)
                s.foregroundColor = JarvisColors.phaseVerifying // #6BD28A
                result.append(s)
                continue
            }

            // Numbers
            if let num = scanner.scanCharacters(from: CharacterSet.decimalDigits.union(CharacterSet(charactersIn: "."))) {
                var s = AttributedString(num)
                s.foregroundColor = JarvisColors.phaseExecuting // #D4A853
                result.append(s)
                continue
            }

            // Words (identifiers / keywords / types)
            if let word = scanner.scanCharacters(from: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_@"))) {
                var s = AttributedString(word)
                if keywords.contains(word) || word.first == "@" {
                    s.foregroundColor = JarvisColors.phasePlanning // blue accent
                } else if let first = word.first, first.isUppercase {
                    s.foregroundColor = JarvisColors.phaseSearching // teal #6BC5D2
                } else {
                    s.foregroundColor = baseColor
                }
                result.append(s)
                continue
            }

            // Other characters
            if let ch = scanner.scanCharacter() {
                var s = AttributedString(String(ch))
                s.foregroundColor = baseColor
                result.append(s)
            }
        }

        return result
    }
}

// MARK: - Message Metadata View

/// Subtle metadata shown below AI messages.
struct MessageMetadataView: View {
    let model: String?
    let tokenCount: Int?
    let responseTime: TimeInterval?

    var body: some View {
        HStack(spacing: 8) {
            if let model {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(JarvisTypography.micro)
                        .foregroundStyle(JarvisColors.accent.opacity(0.7))
                    Text(model)
                        .font(JarvisTypography.captionMedium)
                        .foregroundStyle(JarvisColors.textSecondary)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(JarvisColors.separator)
                        .overlay(Capsule().strokeBorder(JarvisColors.border, lineWidth: 0.5))
                )
            }

            if let tokenCount {
                Text("\(tokenCount) tok")
                    .font(JarvisTypography.micro)
                    .foregroundStyle(JarvisColors.textTertiary)
            }

            if let responseTime {
                Text(String(format: "%.1fs", responseTime))
                    .font(JarvisTypography.micro)
                    .foregroundStyle(JarvisColors.textTertiary)
            }
        }
    }
}