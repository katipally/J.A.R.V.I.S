import SwiftUI

/// Empty state view shown when no messages exist in the chat.
/// Displays a greeting, capability grid, recent conversations, and quick actions.
struct EmptyStateView: View {
    var onQuickAction: ((String) -> Void)?
    var onOpenConversation: ((String) -> Void)?

    let recentConversations: [(id: String, title: String, date: Date)]

    // MARK: - Body

    var body: some View {
        ScrollView {
            VStack(spacing: JarvisSpacing.xl) {
                greetingSection
                capabilityGrid
                if !recentConversations.isEmpty {
                    recentSection
                }
                quickActionsRow
            }
            .padding(JarvisSpacing.lg)
            .frame(maxWidth: 560)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Greeting

    private var greetingSection: some View {
        VStack(spacing: JarvisSpacing.xs) {
            Text("What can I help with?")
                .font(JarvisTypography.title)
                .foregroundStyle(JarvisColors.textPrimary)

            Text(timeBasedGreeting)
                .font(JarvisTypography.caption)
                .foregroundStyle(JarvisColors.textTertiary)
        }
        .padding(.top, JarvisSpacing.xxl)
    }

    private var timeBasedGreeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        switch hour {
        case 5..<12:  return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<22: return "Good evening"
        default:      return "Good night"
        }
    }

    // MARK: - Capability Grid

    private var capabilityGrid: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: JarvisSpacing.sm),
                GridItem(.flexible(), spacing: JarvisSpacing.sm)
            ],
            spacing: JarvisSpacing.sm
        ) {
            ForEach(Capability.all) { cap in
                CapabilityCard(capability: cap) {
                    onQuickAction?(cap.title)
                }
            }
        }
    }

    // MARK: - Recent Conversations

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: JarvisSpacing.sm) {
            Text("Recent")
                .font(JarvisTypography.caption)
                .foregroundStyle(JarvisColors.textTertiary)
                .padding(.leading, JarvisSpacing.xxs)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: JarvisSpacing.sm) {
                    ForEach(recentConversations, id: \.id) { convo in
                        RecentConversationPill(title: convo.title, date: convo.date) {
                            onOpenConversation?(convo.id)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Quick Actions

    private static let quickPrompts = [
        "What's the weather?",
        "Summarize my inbox",
        "What's on my calendar?"
    ]

    private var quickActionsRow: some View {
        HStack(spacing: JarvisSpacing.sm) {
            ForEach(Self.quickPrompts, id: \.self) { prompt in
                QuickActionPill(title: prompt) {
                    onQuickAction?(prompt)
                }
            }
        }
        .padding(.bottom, JarvisSpacing.lg)
    }
}

// MARK: - Capability Model

private struct Capability: Identifiable {
    let id: String
    let icon: String
    let title: String
    let description: String

    static let all: [Capability] = [
        .init(id: "search",   icon: "magnifyingglass",       title: "Search the web",  description: "Find information, news, and answers"),
        .init(id: "files",    icon: "folder",                title: "Manage files",     description: "Read, write, and organize files"),
        .init(id: "code",     icon: "chevron.left.forwardslash.chevron.right", title: "Write code", description: "Create, debug, and explain code"),
        .init(id: "email",    icon: "envelope",              title: "Manage email",     description: "Read and compose emails"),
        .init(id: "schedule", icon: "calendar",              title: "Schedule",         description: "Create events and reminders"),
        .init(id: "automate", icon: "gearshape.2",           title: "Automate",         description: "Run scripts and system commands")
    ]
}

// MARK: - Capability Card

private struct CapabilityCard: View {
    let capability: Capability
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: JarvisSpacing.md) {
                Image(systemName: capability.icon)
                    .font(JarvisTypography.body)
                    .foregroundStyle(JarvisColors.textSecondary)
                    .frame(width: 24, height: 24)

                VStack(alignment: .leading, spacing: JarvisSpacing.xxxs) {
                    Text(capability.title)
                        .font(JarvisTypography.headline)
                        .foregroundStyle(JarvisColors.textPrimary)

                    Text(capability.description)
                        .font(JarvisTypography.caption)
                        .foregroundStyle(JarvisColors.textTertiary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(JarvisSpacing.md)
            .background(isHovering ? JarvisColors.surface.opacity(1.3) : JarvisColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(JarvisColors.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
    }
}

// MARK: - Recent Conversation Pill

private struct RecentConversationPill: View {
    let title: String
    let date: Date
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: JarvisSpacing.xs) {
                Image(systemName: "bubble.left")
                    .font(JarvisTypography.smallCaption)
                    .foregroundStyle(JarvisColors.textTertiary)

                Text(title)
                    .font(JarvisTypography.caption)
                    .foregroundStyle(JarvisColors.textSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, JarvisSpacing.md)
            .padding(.vertical, JarvisSpacing.xs)
            .background(isHovering ? JarvisColors.surface.opacity(1.3) : JarvisColors.surfaceSecondary)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(JarvisColors.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
    }
}

// MARK: - Quick Action Pill

private struct QuickActionPill: View {
    let title: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(JarvisTypography.caption)
                .foregroundStyle(JarvisColors.textSecondary)
                .padding(.horizontal, JarvisSpacing.md)
                .padding(.vertical, JarvisSpacing.xs)
                .background(isHovering ? JarvisColors.surface.opacity(1.3) : JarvisColors.surfaceSecondary)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(isHovering ? JarvisColors.textTertiary : JarvisColors.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
    }
}

// MARK: - Default Initializer

extension EmptyStateView {
    /// Convenience initializer with no recent conversations
    init(
        onQuickAction: ((String) -> Void)? = nil,
        onOpenConversation: ((String) -> Void)? = nil
    ) {
        self.onQuickAction = onQuickAction
        self.onOpenConversation = onOpenConversation
        self.recentConversations = []
    }
}
