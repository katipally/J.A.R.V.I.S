import SwiftUI

// MARK: - Streaming Markdown View

/// Lightweight markdown renderer optimised for streaming content (~30fps).
/// Supports: bold, italic, inline code, links, fenced code blocks, headings, line breaks.
struct StreamingMarkdownView: View {
    let content: String

    var body: some View {
        VStack(alignment: .leading, spacing: JarvisSpacing.xxs) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                blockView(for: block)
            }
        }
    }

    // MARK: - Block Model

    private enum MarkdownBlock {
        case heading(level: Int, text: String)
        case codeBlock(language: String?, code: String)
        case paragraph(String)
    }

    // MARK: - Parse into Blocks

    private var blocks: [MarkdownBlock] {
        parseBlocks(content)
    }

    private func parseBlocks(_ text: String) -> [MarkdownBlock] {
        var result: [MarkdownBlock] = []
        let lines = text.components(separatedBy: "\n")
        var i = 0

        while i < lines.count {
            let line = lines[i]

            // Fenced code block
            if line.hasPrefix("```") {
                let lang = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                i += 1
                while i < lines.count && !lines[i].hasPrefix("```") {
                    codeLines.append(lines[i])
                    i += 1
                }
                // Skip closing fence if present
                if i < lines.count { i += 1 }
                result.append(.codeBlock(
                    language: lang.isEmpty ? nil : lang,
                    code: codeLines.joined(separator: "\n")
                ))
                continue
            }

            // Heading
            if let heading = parseHeading(line) {
                result.append(heading)
                i += 1
                continue
            }

            // Blank line — skip
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                i += 1
                continue
            }

            // Paragraph: collect consecutive non-blank, non-special lines
            var paraLines: [String] = [line]
            i += 1
            while i < lines.count {
                let next = lines[i]
                if next.hasPrefix("```") || parseHeading(next) != nil ||
                    next.trimmingCharacters(in: .whitespaces).isEmpty {
                    break
                }
                paraLines.append(next)
                i += 1
            }
            result.append(.paragraph(paraLines.joined(separator: "\n")))
        }

        return result
    }

    private func parseHeading(_ line: String) -> MarkdownBlock? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        var level = 0
        for ch in trimmed {
            if ch == "#" { level += 1 } else { break }
        }
        guard level >= 1, level <= 3,
              trimmed.count > level,
              trimmed[trimmed.index(trimmed.startIndex, offsetBy: level)] == " "
        else { return nil }
        let text = String(trimmed.dropFirst(level + 1))
        return .heading(level: level, text: text)
    }

    // MARK: - Block Views

    @ViewBuilder
    private func blockView(for block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(renderInline(text))
                .font(headingFont(level))
                .foregroundStyle(JarvisColors.textPrimary)
                .padding(.top, level == 1 ? JarvisSpacing.sm : JarvisSpacing.xxs)

        case .codeBlock(let language, let code):
            codeBlockView(language: language, code: code)

        case .paragraph(let text):
            Text(renderInline(text))
                .font(JarvisTypography.body)
                .foregroundStyle(JarvisColors.textPrimary)
                .textSelection(.enabled)
        }
    }

    @ViewBuilder
    private func codeBlockView(language: String?, code: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let lang = language, !lang.isEmpty {
                Text(lang)
                    .font(JarvisTypography.codeSmall)
                    .foregroundStyle(JarvisColors.textTertiary)
                    .padding(.horizontal, JarvisSpacing.sm)
                    .padding(.top, JarvisSpacing.xxs)
            }
            Text(code)
                .font(JarvisTypography.codeBlock)
                .foregroundStyle(JarvisColors.textPrimary)
                .textSelection(.enabled)
                .padding(JarvisSpacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(JarvisColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .padding(.vertical, JarvisSpacing.xxxs)
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1:  return JarvisTypography.sectionHeader
        case 2:  return JarvisTypography.subheadlineMedium
        default: return JarvisTypography.bodyLargeMedium
        }
    }

    // MARK: - Inline Rendering

    /// Parses inline markdown (bold, italic, code, links) into an AttributedString.
    private func renderInline(_ text: String) -> AttributedString {
        var result = AttributedString()
        let chars = Array(text.unicodeScalars)
        var i = chars.startIndex

        while i < chars.count {
            // Inline code: `...`
            if chars[i] == "`" {
                if let end = findClosing(chars, from: i + 1, char: "`") {
                    let code = String(String.UnicodeScalarView(chars[(i + 1)..<end]))
                    var attr = AttributedString(code)
                    attr.font = JarvisTypography.codeBlock
                    attr.backgroundColor = JarvisColors.surface.opacity(0.5)
                    result.append(attr)
                    i = end + 1
                    continue
                }
            }

            // Bold: **...**
            if i + 1 < chars.count && chars[i] == "*" && chars[i + 1] == "*" {
                if let end = findDoubleClosing(chars, from: i + 2, char: "*") {
                    let inner = String(String.UnicodeScalarView(chars[(i + 2)..<end]))
                    var attr = AttributedString(inner)
                    attr.font = JarvisTypography.body.bold()
                    result.append(attr)
                    i = end + 2
                    continue
                }
            }

            // Bold: __...__
            if i + 1 < chars.count && chars[i] == "_" && chars[i + 1] == "_" {
                if let end = findDoubleClosing(chars, from: i + 2, char: "_") {
                    let inner = String(String.UnicodeScalarView(chars[(i + 2)..<end]))
                    var attr = AttributedString(inner)
                    attr.font = JarvisTypography.body.bold()
                    result.append(attr)
                    i = end + 2
                    continue
                }
            }

            // Italic: *...*
            if chars[i] == "*" {
                if let end = findClosing(chars, from: i + 1, char: "*") {
                    let inner = String(String.UnicodeScalarView(chars[(i + 1)..<end]))
                    var attr = AttributedString(inner)
                    attr.font = JarvisTypography.body.italic()
                    result.append(attr)
                    i = end + 1
                    continue
                }
            }

            // Italic: _..._
            if chars[i] == "_" {
                if let end = findClosing(chars, from: i + 1, char: "_") {
                    let inner = String(String.UnicodeScalarView(chars[(i + 1)..<end]))
                    var attr = AttributedString(inner)
                    attr.font = JarvisTypography.body.italic()
                    result.append(attr)
                    i = end + 1
                    continue
                }
            }

            // Link: [text](url)
            if chars[i] == "[" {
                if let (linkText, url, endIdx) = parseLink(chars, from: i) {
                    var attr = AttributedString(linkText)
                    if let linkURL = URL(string: url) {
                        attr.link = linkURL
                        attr.foregroundColor = JarvisColors.phasePlanning
                    }
                    result.append(attr)
                    i = endIdx
                    continue
                }
            }

            // Plain character
            result.append(AttributedString(String(chars[i])))
            i += 1
        }

        return result
    }

    // MARK: - Helpers

    private func findClosing(_ chars: [Unicode.Scalar], from start: Int, char: Unicode.Scalar) -> Int? {
        var j = start
        while j < chars.count {
            if chars[j] == char { return j }
            j += 1
        }
        return nil
    }

    private func findDoubleClosing(_ chars: [Unicode.Scalar], from start: Int, char: Unicode.Scalar) -> Int? {
        var j = start
        while j + 1 < chars.count {
            if chars[j] == char && chars[j + 1] == char { return j }
            j += 1
        }
        return nil
    }

    private func parseLink(_ chars: [Unicode.Scalar], from start: Int) -> (String, String, Int)? {
        guard chars[start] == "[" else { return nil }
        // Find closing ]
        guard let bracketEnd = findClosing(chars, from: start + 1, char: "]") else { return nil }
        // Expect ( immediately after ]
        guard bracketEnd + 1 < chars.count && chars[bracketEnd + 1] == "(" else { return nil }
        // Find closing )
        guard let parenEnd = findClosing(chars, from: bracketEnd + 2, char: ")") else { return nil }

        let text = String(String.UnicodeScalarView(chars[(start + 1)..<bracketEnd]))
        let url = String(String.UnicodeScalarView(chars[(bracketEnd + 2)..<parenEnd]))
        return (text, url, parenEnd + 1)
    }
}
