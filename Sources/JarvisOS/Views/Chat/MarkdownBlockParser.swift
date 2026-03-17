import Foundation

/// Thread-safe markdown block parser with caching.
/// Extracted from `MarkdownTextView` so parsing can run on background threads
/// without inheriting `@MainActor` isolation from `View`. (fixes 9.4)
enum MarkdownBlockParser {

    private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var cache: [String: [MarkdownBlock]] = [:]
    private static let cacheLimit = 100

    /// Parse markdown content into blocks, returning cached results when available.
    /// Thread-safe — may be called from any thread.
    static func parse(_ content: String) async -> [MarkdownBlock] {
        // All lock-guarded work must happen in a synchronous context
        let text = content
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let result = synchronousParse(text)
                continuation.resume(returning: result)
            }
        }
    }

    /// Synchronous parse with cache — safe from any non-async context.
    private static func synchronousParse(_ content: String) -> [MarkdownBlock] {
        cacheLock.lock()
        if let cached = cache[content] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let (blocks, _) = parseBlocks(content)

        cacheLock.lock()
        if cache.count > cacheLimit {
            cache.removeAll(keepingCapacity: true)
        }
        cache[content] = blocks
        cacheLock.unlock()

        return blocks
    }

    // MARK: - Incremental Parsing

    /// State for incremental parsing — caches parsed blocks so only the trailing
    /// block is re-parsed when content is appended (the common streaming case).
    struct IncrementalParseState: Sendable, Equatable {
        let blocks: [MarkdownBlock]
        let content: String
        /// Line index (in `content`) where the last parsed block begins.
        let lastBlockStartLine: Int
    }

    /// Parse incrementally, reusing previously parsed blocks when content is only appended.
    /// Runs on a background thread to avoid blocking the main actor.
    static func parseIncremental(_ content: String, previous: IncrementalParseState?) async -> IncrementalParseState {
        let prev = previous
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let result = synchronousParseIncremental(content, previous: prev)
                continuation.resume(returning: result)
            }
        }
    }

    private static func synchronousParseIncremental(_ content: String, previous: IncrementalParseState?) -> IncrementalParseState {
        // Full reparse when there is no prior state, content is not an append, or content is identical.
        guard let prev = previous,
              !prev.blocks.isEmpty,
              content.hasPrefix(prev.content),
              content != prev.content else {
            let (blocks, lastStart) = parseBlocks(content)
            return IncrementalParseState(blocks: blocks, content: content, lastBlockStartLine: lastStart)
        }

        // Content was appended — reuse all blocks before the last one and only re-parse
        // from the line where the last block started.
        let reusable = Array(prev.blocks.dropLast())
        let lines = content.components(separatedBy: "\n")
        let startLine = min(prev.lastBlockStartLine, lines.count)
        let tailContent = lines[startLine...].joined(separator: "\n")
        let (tailBlocks, tailLastStart) = parseBlocks(tailContent)

        return IncrementalParseState(
            blocks: reusable + tailBlocks,
            content: content,
            lastBlockStartLine: startLine + tailLastStart
        )
    }

    // MARK: - Parser

    /// Returns parsed blocks together with the line index where the last block begins,
    /// enabling incremental re-parsing of only the trailing portion.
    private static func parseBlocks(_ content: String) -> (blocks: [MarkdownBlock], lastBlockStartLine: Int) {
        var blocks: [MarkdownBlock] = []
        let lines = content.components(separatedBy: "\n")
        var i = 0
        var lastBlockStart = 0

        while i < lines.count {
            let blockStart = i
            let line = lines[i]

            // Block math $$...$$
            if line.trimmingCharacters(in: .whitespaces) == "$$" || line.hasPrefix("$$") && line.dropFirst(2).trimmingCharacters(in: .whitespaces).isEmpty {
                var mathLines: [String] = []
                i += 1
                while i < lines.count && !lines[i].hasPrefix("$$") {
                    mathLines.append(lines[i])
                    i += 1
                }
                blocks.append(.mathBlock(mathLines.joined(separator: "\n")))
                lastBlockStart = blockStart
                i += 1
                continue
            }

            // Inline $$...$$ on same line: $$expr$$
            if line.hasPrefix("$$") && line.hasSuffix("$$") && line.count > 4 {
                let inner = String(line.dropFirst(2).dropLast(2))
                blocks.append(.mathBlock(inner))
                lastBlockStart = blockStart
                i += 1
                continue
            }

            // Code block (with mermaid diagram detection)
            if line.hasPrefix("```") {
                let lang = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                i += 1
                while i < lines.count && !lines[i].hasPrefix("```") {
                    codeLines.append(lines[i])
                    i += 1
                }
                let code = codeLines.joined(separator: "\n")
                if lang.lowercased() == "mermaid" {
                    blocks.append(.mermaidBlock(code))
                } else {
                    blocks.append(.codeBlock(lang.isEmpty ? nil : lang, code))
                }
                lastBlockStart = blockStart
                i += 1
                continue
            }

            // Heading
            if line.hasPrefix("#") {
                let level = line.prefix(while: { $0 == "#" }).count
                let text = String(line.dropFirst(level)).trimmingCharacters(in: .whitespaces)
                if level <= 6 && !text.isEmpty {
                    blocks.append(.heading(level, text))
                    lastBlockStart = blockStart
                    i += 1
                    continue
                }
            }

            // Horizontal rule (at least 3 of the same character: ---, ***, ___)
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)
            if trimmedLine.count >= 3,
               let firstChar = trimmedLine.first,
               (firstChar == "-" || firstChar == "*" || firstChar == "_"),
               trimmedLine.allSatisfy({ $0 == firstChar || $0 == " " }),
               !line.hasPrefix("- ") && !line.hasPrefix("* ") {
                blocks.append(.horizontalRule)
                lastBlockStart = blockStart
                i += 1
                continue
            }

            // Table (| Header | ... with separator row)
            if trimmedLine.hasPrefix("|"), i + 1 < lines.count {
                let nextTrimmed = lines[i + 1].trimmingCharacters(in: .whitespaces)
                if nextTrimmed.contains("---") && nextTrimmed.contains("|") {
                    let headers = parseTableRow(line)
                    i += 2
                    var rows: [[String]] = []
                    while i < lines.count {
                        let rowTrimmed = lines[i].trimmingCharacters(in: .whitespaces)
                        guard rowTrimmed.hasPrefix("|") || rowTrimmed.contains(" | ") else { break }
                        rows.append(parseTableRow(lines[i]))
                        i += 1
                    }
                    blocks.append(.table(headers: headers, rows: rows))
                    lastBlockStart = blockStart
                    continue
                }
            }

            // Blockquote
            if line.hasPrefix("> ") {
                var quoteLines: [String] = []
                while i < lines.count && lines[i].hasPrefix("> ") {
                    quoteLines.append(String(lines[i].dropFirst(2)))
                    i += 1
                }
                blocks.append(.blockquote(quoteLines.joined(separator: "\n")))
                lastBlockStart = blockStart
                continue
            }

            // Bullet list
            if line.hasPrefix("- ") || line.hasPrefix("* ") {
                var items: [String] = []
                while i < lines.count && (lines[i].hasPrefix("- ") || lines[i].hasPrefix("* ")) {
                    items.append(String(lines[i].dropFirst(2)))
                    i += 1
                }
                blocks.append(.bulletList(items))
                lastBlockStart = blockStart
                continue
            }

            // Numbered list
            let numberPattern = /^\d+\.\s/
            if line.firstMatch(of: numberPattern) != nil {
                var items: [String] = []
                while i < lines.count, let match = lines[i].firstMatch(of: numberPattern) {
                    items.append(String(lines[i][match.range.upperBound...]))
                    i += 1
                }
                blocks.append(.numberedList(items))
                lastBlockStart = blockStart
                continue
            }

            // Empty line
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                i += 1
                continue
            }

            // Paragraph: collect consecutive non-empty, non-special lines
            var paraLines: [String] = [line]
            i += 1
            while i < lines.count {
                let next = lines[i]
                if next.isEmpty || next.hasPrefix("#") || next.hasPrefix("```") ||
                   next.hasPrefix("- ") || next.hasPrefix("* ") || next.hasPrefix("> ") ||
                   next.trimmingCharacters(in: .whitespaces).hasPrefix("|") ||
                   next.firstMatch(of: numberPattern) != nil {
                    break
                }
                paraLines.append(next)
                i += 1
            }
            blocks.append(.paragraph(paraLines.joined(separator: "\n")))
            lastBlockStart = blockStart
        }

        return (blocks, lastBlockStart)
    }

    private static func parseTableRow(_ line: String) -> [String] {
        line.components(separatedBy: "|")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

// MARK: - Block type (shared between parser and view)

enum MarkdownBlock: Equatable, Sendable {
    case paragraph(String)
    case heading(Int, String)
    case codeBlock(String?, String)
    case mermaidBlock(String)
    case bulletList([String])
    case numberedList([String])
    case blockquote(String)
    case table(headers: [String], rows: [[String]])
    case horizontalRule
    case mathBlock(String)
}
