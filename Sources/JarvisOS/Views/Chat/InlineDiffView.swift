import SwiftUI

// MARK: - Diff Line Model

struct DiffLine: Identifiable {
    let id = UUID()
    let text: String
    let type: DiffLineType

    enum DiffLineType {
        case header, hunk, addition, deletion, context

        var backgroundColor: Color {
            switch self {
            case .addition: return JarvisColors.success.opacity(0.08)
            case .deletion: return JarvisColors.error.opacity(0.08)
            case .hunk: return JarvisColors.surfaceSecondary.opacity(0.5)
            default: return .clear
            }
        }

        var textColor: Color {
            switch self {
            case .addition: return JarvisColors.success
            case .deletion: return JarvisColors.error
            case .hunk: return JarvisColors.accent
            case .header: return JarvisColors.textSecondary
            default: return JarvisColors.textPrimary
            }
        }
    }
}

// MARK: - Diff Line View

struct DiffLineView: View {
    let line: DiffLine

    var body: some View {
        Text(line.text)
            .font(JarvisTypography.codeMicro)
            .foregroundStyle(line.type.textColor)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 1)
            .background(line.type.backgroundColor)
    }
}

// MARK: - Inline Diff View

/// Displays a syntax-highlighted unified diff for file edits.
struct InlineDiffView: View {
    let diff: String
    let filePath: String?
    let language: String?

    // MARK: Body

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // File path header
            if let path = filePath {
                HStack(spacing: 6) {
                    Image(systemName: "doc.text")
                        .font(JarvisTypography.smallCaption)

                    Text(path)
                        .font(JarvisTypography.codeSmall)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer()

                    summaryLabel

                    copyButton
                }
                .foregroundStyle(JarvisColors.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(JarvisColors.surfaceSecondary)
            }

            // Diff lines
            ScrollView([.vertical, .horizontal], showsIndicators: true) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(diffLines) { line in
                        DiffLineView(line: line)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 300)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(JarvisColors.separator, lineWidth: 1)
        )
    }

    // MARK: - Subviews

    private var summaryLabel: some View {
        Text(summary)
            .font(JarvisTypography.smallCaption)
            .foregroundStyle(JarvisColors.textTertiary)
    }

    private var copyButton: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(diff, forType: .string)
        } label: {
            Image(systemName: "doc.on.doc")
                .font(JarvisTypography.smallCaption)
                .foregroundStyle(JarvisColors.textTertiary)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Parsing

    private var diffLines: [DiffLine] {
        diff.split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in
                let str = String(line)
                if str.hasPrefix("+++") || str.hasPrefix("---") {
                    return DiffLine(text: str, type: .header)
                } else if str.hasPrefix("@@") {
                    return DiffLine(text: str, type: .hunk)
                } else if str.hasPrefix("+") {
                    return DiffLine(text: str, type: .addition)
                } else if str.hasPrefix("-") {
                    return DiffLine(text: str, type: .deletion)
                } else {
                    return DiffLine(text: str, type: .context)
                }
            }
    }

    /// Summarizes additions and deletions from the diff.
    private var summary: String {
        let lines = diff.components(separatedBy: .newlines)
        let additions = lines.filter { $0.hasPrefix("+") && !$0.hasPrefix("+++") }.count
        let deletions = lines.filter { $0.hasPrefix("-") && !$0.hasPrefix("---") }.count
        var parts: [String] = []
        if additions > 0 { parts.append("+\(additions)") }
        if deletions > 0 { parts.append("-\(deletions)") }
        return parts.isEmpty ? "no changes" : parts.joined(separator: ", ")
    }
}
