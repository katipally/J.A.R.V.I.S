import SwiftUI
import AppKit

/// Live backend log viewer in Settings with level filters, search highlighting, and copy support.
struct LogsSettingsView: View {
    @ObservedObject var backendManager: BackendManager
    @State private var autoScroll = true
    @State private var searchText = ""
    @State private var selectedLevel: LogEntry.LogLevel = .all
    @State private var currentMatchIndex = 0

    // MARK: - Filtered & searched entries

    private var levelFiltered: [LogEntry] {
        if selectedLevel == .all { return backendManager.logEntries }
        return backendManager.logEntries.filter { $0.level == selectedLevel }
    }

    private var filteredEntries: [LogEntry] {
        if searchText.isEmpty { return levelFiltered }
        return levelFiltered.filter { $0.text.localizedCaseInsensitiveContains(searchText) }
    }

    /// Indices within `filteredEntries` whose text contains the search term.
    private var matchIndices: [Int] {
        guard !searchText.isEmpty else { return [] }
        return filteredEntries.enumerated().compactMap { idx, entry in
            entry.text.localizedCaseInsensitiveContains(searchText) ? idx : nil
        }
    }

    // MARK: - Body

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerBar
            filterAndSearchBar
            logContent
            emptyState
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 12) {
            Text("Backend Logs")
                .font(JarvisTypography.sectionHeader)
                .foregroundStyle(JarvisColors.textPrimary)

            Spacer()

            Toggle("Auto-scroll", isOn: $autoScroll)
                .toggleStyle(.checkbox)
                .font(JarvisTypography.footnote)
                .foregroundStyle(JarvisColors.textSecondary)

            Button {
                copyFilteredLogs()
            } label: {
                Label("Copy All", systemImage: "doc.on.doc")
                    .font(JarvisTypography.footnote)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(JarvisColors.textSecondary)
            .help("Copy all visible log lines to clipboard")

            Button {
                backendManager.logEntries.removeAll()
            } label: {
                Label("Clear", systemImage: "trash")
                    .font(JarvisTypography.footnote)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(JarvisColors.textSecondary)
        }
    }

    // MARK: - Filter tabs + search

    private var filterAndSearchBar: some View {
        HStack(spacing: 12) {
            // Log level segmented picker
            Picker("Level", selection: $selectedLevel) {
                ForEach(LogEntry.LogLevel.allCases) { level in
                    Text(level.rawValue).tag(level)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 320)
            .onChange(of: selectedLevel) { _, _ in
                currentMatchIndex = 0
            }

            Spacer()

            // Search field with match count
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(JarvisColors.textTertiary)
                    .font(JarvisTypography.footnote)
                TextField("Search logs…", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(JarvisTypography.toolName)
                    .foregroundStyle(JarvisColors.textPrimary)
                    .onChange(of: searchText) { _, _ in
                        currentMatchIndex = 0
                    }

                if !searchText.isEmpty {
                    matchNavigator
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(JarvisColors.textTertiary)
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(JarvisColors.separator)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .frame(maxWidth: 320)
        }
    }

    /// Previous/next match navigation + count badge.
    private var matchNavigator: some View {
        HStack(spacing: 4) {
            let count = matchIndices.count
            Text(count > 0 ? "\(min(currentMatchIndex + 1, count))/\(count)" : "0/0")
                .font(JarvisTypography.codeMicro)
                .foregroundStyle(JarvisColors.textTertiary)
                .monospacedDigit()

            Button {
                guard !matchIndices.isEmpty else { return }
                currentMatchIndex = (currentMatchIndex - 1 + matchIndices.count) % matchIndices.count
            } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 10, weight: .semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(JarvisColors.textSecondary)
            .disabled(matchIndices.isEmpty)

            Button {
                guard !matchIndices.isEmpty else { return }
                currentMatchIndex = (currentMatchIndex + 1) % matchIndices.count
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(JarvisColors.textSecondary)
            .disabled(matchIndices.isEmpty)
        }
    }

    // MARK: - Log content

    private var logContent: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(filteredEntries.enumerated()), id: \.element.id) { idx, entry in
                        logRow(entry: entry, index: idx)
                            .id(entry.id)
                    }
                }
                .padding(10)
            }
            .background(JarvisColors.surfaceSecondary)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(JarvisColors.border)
            )
            .onChange(of: filteredEntries.count) { _, count in
                if autoScroll, let last = filteredEntries.last {
                    withAnimation(JarvisAnimation.micro) {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
            .onChange(of: currentMatchIndex) { _, newIdx in
                guard !matchIndices.isEmpty,
                      newIdx < matchIndices.count else { return }
                let targetIdx = matchIndices[newIdx]
                guard targetIdx < filteredEntries.count else { return }
                withAnimation(JarvisAnimation.micro) {
                    proxy.scrollTo(filteredEntries[targetIdx].id, anchor: .center)
                }
            }
        }
    }

    // MARK: - Single log row

    @ViewBuilder
    private func logRow(entry: LogEntry, index: Int) -> some View {
        let isCurrentMatch = !matchIndices.isEmpty
            && currentMatchIndex < matchIndices.count
            && matchIndices[currentMatchIndex] == index

        HStack(alignment: .top, spacing: 8) {
            // Timestamp
            Text(entry.formattedTimestamp)
                .font(JarvisTypography.codeMicro)
                .foregroundStyle(JarvisColors.textTertiary)
                .frame(width: 75, alignment: .leading)

            // Level badge
            Text(entry.level.rawValue)
                .font(JarvisTypography.codeMicro)
                .fontWeight(.semibold)
                .foregroundStyle(levelColor(entry.level))
                .frame(width: 40, alignment: .leading)

            // Log text (with search highlighting)
            if !searchText.isEmpty {
                highlightedText(entry.text, highlight: searchText, baseColor: levelColor(entry.level))
                    .font(JarvisTypography.codeFootnote)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(entry.text)
                    .font(JarvisTypography.codeFootnote)
                    .foregroundStyle(levelColor(entry.level))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 2)
        .padding(.horizontal, 4)
        .background(
            isCurrentMatch
                ? JarvisColors.accent.opacity(0.12)
                : Color.clear
        )
        .clipShape(RoundedRectangle(cornerRadius: 3))
    }

    // MARK: - Empty state

    @ViewBuilder
    private var emptyState: some View {
        if backendManager.logEntries.isEmpty {
            Text("No log output yet. Start the backend to see logs.")
                .font(JarvisTypography.caption)
                .foregroundStyle(JarvisColors.textTertiary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 20)
        }
    }

    // MARK: - Helpers

    private func levelColor(_ level: LogEntry.LogLevel) -> Color {
        switch level {
        case .all:   return JarvisColors.textSecondary
        case .error: return JarvisColors.error.opacity(0.9)
        case .warn:  return JarvisColors.warning.opacity(0.85)
        case .info:  return JarvisColors.accent.opacity(0.8)
        case .debug: return JarvisColors.textTertiary
        }
    }

    /// Build an `AttributedString` with search matches highlighted in yellow.
    private func highlightedText(_ source: String, highlight: String, baseColor: Color) -> Text {
        guard !highlight.isEmpty else {
            return Text(source).foregroundStyle(baseColor)
        }

        var attributed = AttributedString(source)
        attributed.foregroundColor = baseColor

        var searchStart = attributed.startIndex
        let lowerHighlight = highlight.lowercased()

        while searchStart < attributed.endIndex {
            let remainingRange = searchStart..<attributed.endIndex
            let plainSlice = String(attributed[remainingRange].characters).lowercased()
            guard let foundRange = plainSlice.range(of: lowerHighlight) else { break }

            let dist = plainSlice.distance(from: plainSlice.startIndex, to: foundRange.lowerBound)
            let len = plainSlice.distance(from: foundRange.lowerBound, to: foundRange.upperBound)
            let attrStart = attributed.index(searchStart, offsetByCharacters: dist)
            let attrEnd = attributed.index(attrStart, offsetByCharacters: len)

            attributed[attrStart..<attrEnd].backgroundColor = .yellow.opacity(0.75)
            attributed[attrStart..<attrEnd].foregroundColor = .black
            attributed[attrStart..<attrEnd].font = JarvisTypography.codeFootnote.bold()

            searchStart = attrEnd
        }

        return Text(attributed)
    }

    private func copyFilteredLogs() {
        let text = filteredEntries
            .map { "[\($0.formattedTimestamp)] \($0.level.rawValue) \($0.text)" }
            .joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
