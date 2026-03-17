import SwiftUI
import UniformTypeIdentifiers

/// Export format options.
enum ExportFormat: String, CaseIterable, Identifiable, Sendable {
    case markdown
    case json
    case text
    case pdf

    var id: String { rawValue }

    var label: String {
        switch self {
        case .markdown: return "Markdown"
        case .json: return "JSON"
        case .text: return "Plain Text"
        case .pdf: return "PDF"
        }
    }

    var icon: String {
        switch self {
        case .markdown: return "doc.richtext"
        case .json: return "curlybraces"
        case .text: return "doc.text"
        case .pdf: return "doc.fill"
        }
    }

    var fileExtension: String {
        switch self {
        case .markdown: return "md"
        case .json: return "json"
        case .text: return "txt"
        case .pdf: return "pdf"
        }
    }

    var utType: UTType {
        switch self {
        case .markdown: return .plainText
        case .json: return .json
        case .text: return .plainText
        case .pdf: return .pdf
        }
    }

    var isBinary: Bool { self == .pdf }
}

/// Sheet for exporting a conversation.
struct ExportSheet: View {
    let conversationId: String
    let conversationTitle: String
    let onDismiss: () -> Void

    @State private var selectedFormat: ExportFormat = .markdown
    @State private var isExporting = false
    @State private var exportError: String?
    @State private var exportedContent: String?

    var body: some View {
        VStack(spacing: 20) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: JarvisSpacing.xxs) {
                    Text("Export Conversation")
                        .font(JarvisTypography.headline)
                    Text(conversationTitle)
                        .font(JarvisTypography.caption)
                        .foregroundStyle(JarvisColors.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(JarvisTypography.title)
                        .foregroundStyle(JarvisColors.textSecondary)
                }
                .buttonStyle(.plain)
            }

            // Format selection
            HStack(spacing: JarvisSpacing.sm) {
                ForEach(ExportFormat.allCases) { format in
                    formatButton(format)
                }
            }

            // Export button
            if let error = exportError {
                Text(error)
                    .font(JarvisTypography.caption)
                    .foregroundStyle(JarvisColors.error)
            }

            Button {
                Task { await exportConversation() }
            } label: {
                HStack(spacing: JarvisSpacing.sm) {
                    if isExporting {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "square.and.arrow.up")
                    }
                    Text(isExporting ? "Exporting..." : "Export as \(selectedFormat.label)")
                        .font(JarvisTypography.body)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, JarvisSpacing.md)
                .background(JarvisColors.accent)
                .foregroundStyle(JarvisColors.textPrimary)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .disabled(isExporting)
        }
        .padding(JarvisSpacing.xl)
        .frame(width: 340)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func formatButton(_ format: ExportFormat) -> some View {
        let isSelected = selectedFormat == format
        return Button {
            selectedFormat = format
        } label: {
            VStack(spacing: JarvisSpacing.xs) {
                Image(systemName: format.icon)
                    .font(JarvisTypography.sectionHeader)
                Text(format.label)
                    .font(JarvisTypography.caption)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, JarvisSpacing.md)
            .background(isSelected ? JarvisColors.accent.opacity(0.15) : JarvisColors.surface)
            .foregroundStyle(isSelected ? JarvisColors.accent : JarvisColors.textSecondary)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? JarvisColors.accent.opacity(0.5) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func exportConversation() async {
        isExporting = true
        exportError = nil

        do {
            let url = BackendConfig.baseURL
                .appendingPathComponent("export/\(conversationId)")
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
            components.queryItems = [URLQueryItem(name: "format", value: selectedFormat.rawValue)]

            let (data, _) = try await URLSession.shared.data(from: components.url!)

            if selectedFormat.isBinary {
                await saveBinaryToFile(data: data)
            } else {
                exportedContent = String(data: data, encoding: .utf8)
                if let content = exportedContent {
                    await saveToFile(content: content)
                }
            }
        } catch {
            exportError = error.localizedDescription
        }

        isExporting = false
    }

    @MainActor
    private func saveToFile(content: String) async {
        let panel = NSSavePanel()
        panel.title = "Export Conversation"
        panel.nameFieldStringValue = "\(sanitizeFilename(conversationTitle)).\(selectedFormat.fileExtension)"
        panel.allowedContentTypes = [selectedFormat.utType]
        panel.canCreateDirectories = true

        let response = panel.runModal()
        if response == .OK, let url = panel.url {
            do {
                try content.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                exportError = "Failed to save: \(error.localizedDescription)"
            }
        }
    }

    @MainActor
    private func saveBinaryToFile(data: Data) async {
        let panel = NSSavePanel()
        panel.title = "Export Conversation"
        panel.nameFieldStringValue = "\(sanitizeFilename(conversationTitle)).\(selectedFormat.fileExtension)"
        panel.allowedContentTypes = [selectedFormat.utType]
        panel.canCreateDirectories = true

        let response = panel.runModal()
        if response == .OK, let url = panel.url {
            do {
                try data.write(to: url, options: .atomic)
            } catch {
                exportError = "Failed to save: \(error.localizedDescription)"
            }
        }
    }

    private func sanitizeFilename(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        return name
            .components(separatedBy: invalid)
            .joined(separator: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
