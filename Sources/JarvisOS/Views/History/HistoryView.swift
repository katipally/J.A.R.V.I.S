import SwiftUI

/// Conversation history list inside the notch.
struct HistoryView: View {
    @EnvironmentObject private var chatVM: ChatViewModel
    @EnvironmentObject private var vm: NotchViewModel
    @State private var searchText = ""

    private var filteredConversations: [Conversation] {
        let base: [Conversation]
        if searchText.isEmpty {
            base = chatVM.conversations
        } else {
            base = chatVM.conversations.filter {
                $0.title.localizedCaseInsensitiveContains(searchText)
            }
        }
        // Sort: pinned first, then by updatedAt
        return base.sorted { a, b in
            if a.isPinned != b.isPinned { return a.isPinned }
            return a.updatedAt > b.updatedAt
        }
    }

    private var pinnedConversations: [Conversation] {
        filteredConversations.filter(\.isPinned)
    }

    private var unpinnedConversations: [Conversation] {
        filteredConversations.filter { !$0.isPinned && !$0.isArchived }
    }

    private var archivedConversations: [Conversation] {
        filteredConversations.filter(\.isArchived)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Search bar
            HStack(spacing: JarvisSpacing.sm) {
                Image(systemName: "magnifyingglass")
                    .font(JarvisTypography.footnoteMedium)
                    .foregroundStyle(JarvisColors.textTertiary)
                TextField("Search conversations…", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(JarvisTypography.caption)
                    .foregroundStyle(JarvisColors.textPrimary)

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(JarvisTypography.footnote)
                            .foregroundStyle(JarvisColors.textTertiary)
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, JarvisSpacing.md)
            .padding(.vertical, JarvisSpacing.sm)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(JarvisColors.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(JarvisColors.border, lineWidth: 0.5)
                    )
            )
            .accessibilityLabel("Search conversations")
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, JarvisSpacing.xxs)

            // Conversation list
            if filteredConversations.isEmpty {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: searchText.isEmpty ? "bubble.left.and.bubble.right" : "magnifyingglass")
                        .font(JarvisTypography.display)
                        .foregroundStyle(JarvisColors.textTertiary.opacity(0.4))
                    Text(searchText.isEmpty ? "No conversations yet" : "No results")
                        .font(JarvisTypography.caption)
                        .foregroundStyle(JarvisColors.textTertiary)
                    if searchText.isEmpty {
                        Text("Start a new chat to begin")
                            .font(JarvisTypography.timestamp)
                            .foregroundStyle(JarvisColors.textTertiary.opacity(0.5))
                    }
                }
                Spacer()
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                        // Pinned section
                        if !pinnedConversations.isEmpty {
                            Section {
                                ForEach(pinnedConversations) { conv in
                                    conversationRow(conv)
                                }
                            } header: {
                                sectionHeader("Pinned")
                            }
                        }

                        // All (non-archived) section
                        if !unpinnedConversations.isEmpty {
                            Section {
                                ForEach(unpinnedConversations) { conv in
                                    conversationRow(conv)
                                }
                            } header: {
                                sectionHeader("All")
                            }
                        }

                        // Archived section removed in MVP

                        // Loading indicator removed in MVP (simple pagination)
                    }
                    .padding(.horizontal, JarvisSpacing.sm)
                    .padding(.vertical, JarvisSpacing.xs)
                }
            }
        }
        .animation(JarvisAnimation.quick, value: searchText)
        .task { await chatVM.loadConversations() }
        .toolbar {
            ToolbarItem {
                Button {
                    Task { await chatVM.loadConversations() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(JarvisTypography.footnoteMedium)
                        .foregroundStyle(JarvisColors.textTertiary)
                }
                .buttonStyle(.plain)
                .help("Refresh conversations")
                .accessibilityLabel("Refresh conversations")
            }
        }
        .overlay {
            if chatVM.isLoadingConversation {
                ZStack {
                    JarvisColors.surface
                    VStack(spacing: JarvisSpacing.sm) {
                        ProgressView()
                            .scaleEffect(0.8)
                        Text("Loading…")
                            .font(JarvisTypography.caption)
                            .foregroundStyle(JarvisColors.textTertiary)
                    }
                }
                .transition(.opacity)
            }
        }
    }

    // MARK: - Helpers

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(JarvisTypography.phaseLabel)
            .foregroundStyle(JarvisColors.textTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, JarvisSpacing.xxs)
            .background(JarvisColors.background.opacity(0.3))
    }

    private func conversationRow(_ conv: Conversation) -> some View {
        ConversationRow(
            conversation: conv,
            isSelected: chatVM.currentConversation?.id == conv.id,
            isPinned: conv.isPinned,
            isProcessing: false
        )
        .onTapGesture {
            Task { @MainActor in
                await chatVM.selectConversation(conv)
                vm.selectTab(.chat)
            }
        }
        .contextMenu {
            Button {
                NotificationCenter.default.post(
                    name: .startRenamingConversation,
                    object: conv.id
                )
            } label: {
                Label("Rename", systemImage: "pencil")
            }
            Divider()
            Button("Delete", role: .destructive) {
                Task { await chatVM.deleteConversation(conv) }
            }
        }
    }
}

// MARK: - Row

struct ConversationRow: View {
    let conversation: Conversation
    let isSelected: Bool
    let isPinned: Bool
    let isProcessing: Bool
    @State private var isHovering = false
    @State private var isRenaming = false
    @State private var renameText = ""
    @EnvironmentObject private var chatVM: ChatViewModel

    var body: some View {
        HStack(spacing: JarvisSpacing.md) {
            // Icon with selection indicator
            ZStack {
                Circle()
                    .fill(isSelected ? JarvisColors.accent.opacity(0.15) : JarvisColors.surface)
                    .frame(width: 28, height: 28)
                if isProcessing {
                    ProgressView()
                        .controlSize(.mini)
                } else if conversation.isArchived {
                    Image(systemName: "archivebox.fill")
                        .font(JarvisTypography.smallCaption)
                        .foregroundStyle(JarvisColors.textTertiary)
                } else {
                    Image(systemName: isPinned ? "pin.fill" : "bubble.left.fill")
                        .font(JarvisTypography.smallCaption)
                        .foregroundStyle(isSelected ? JarvisColors.accent : isPinned ? JarvisColors.warning.opacity(0.7) : JarvisColors.textTertiary)
                }
            }

            VStack(alignment: .leading, spacing: JarvisSpacing.xxxs) {
                if isRenaming {
                    TextField("Conversation name", text: $renameText)
                        .textFieldStyle(.plain)
                        .font(JarvisTypography.caption)
                        .foregroundStyle(JarvisColors.textPrimary)
                        .onSubmit {
                            let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmed.isEmpty {
                                Task { await chatVM.renameConversation(conversation, to: trimmed) }
                            }
                            isRenaming = false
                        }
                        .onExitCommand { isRenaming = false }
                } else {
                    Text(conversation.title)
                        .font(isSelected ? JarvisTypography.headline : JarvisTypography.caption)
                        .foregroundStyle(isSelected ? JarvisColors.textPrimary : JarvisColors.textPrimary.opacity(0.85))
                        .lineLimit(1)
                }

                if let model = conversation.modelName {
                    Text(model)
                        .font(JarvisTypography.timestamp)
                        .foregroundStyle(JarvisColors.textTertiary)
                }
            }

            Spacer()

            if isHovering && !isRenaming {
                Button {
                    renameText = conversation.title
                    isRenaming = true
                } label: {
                    Image(systemName: "pencil")
                        .font(JarvisTypography.micro)
                        .foregroundStyle(JarvisColors.textTertiary)
                }
                .buttonStyle(.plain)
                .transition(.opacity)
            }

            Text(conversation.updatedAt, style: .relative)
                .font(JarvisTypography.timestamp)
                .foregroundStyle(JarvisColors.textTertiary.opacity(0.6))
        }
        .padding(.horizontal, JarvisSpacing.md)
        .padding(.vertical, JarvisSpacing.sm)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(
                    isSelected ? JarvisColors.surface
                    : isHovering ? JarvisColors.separator
                    : .clear
                )
        )
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .animation(JarvisAnimation.micro, value: isHovering)
        .accessibilityLabel("\(conversation.title)\(isSelected ? ", selected" : "")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onReceive(NotificationCenter.default.publisher(for: .startRenamingConversation)) { notification in
            if let convId = notification.object as? String, convId == conversation.id {
                renameText = conversation.title
                isRenaming = true
            }
        }
    }
}
