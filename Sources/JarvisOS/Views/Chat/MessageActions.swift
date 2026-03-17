import SwiftUI

/// Hover-visible action buttons for messages.
enum MessageActionType: CaseIterable {
    case copy, edit

    var icon: String {
        switch self {
        case .copy:       return "doc.on.doc"
        case .edit:       return "pencil"
        }
    }

    var label: String {
        switch self {
        case .copy:       return "Copy"
        case .edit:       return "Edit"
        }
    }
}

struct MessageActions: View {
    let message: Message
    let actions: [MessageActionType]

    @EnvironmentObject private var chatVM: ChatViewModel
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 1) {
            ForEach(actions, id: \.self) { action in
                ActionButton(action: action) {
                    performAction(action)
                }
            }
        }
        .padding(.horizontal, JarvisSpacing.xxs)
        .padding(.vertical, JarvisSpacing.xxxs)
        .background(
            Capsule()
                .fill(JarvisColors.surface)
                .overlay(
                    Capsule()
                        .strokeBorder(JarvisColors.border, lineWidth: 0.5)
                )
        )
        .opacity(isHovered ? 1 : 0)
        .animation(JarvisAnimation.micro, value: isHovered)
        .onHover { isHovered = $0 }
    }

    private func performAction(_ action: MessageActionType) {
        switch action {
        case .copy:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(message.content, forType: .string)
        case .edit:
            chatVM.editingMessageId = message.id
            chatVM.inputText = message.content
        }
    }
}

// MARK: - Individual action button with hover

private struct ActionButton: View {
    let action: MessageActionType
    let perform: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: perform) {
            Image(systemName: action.icon)
                .font(JarvisTypography.captionMedium)
                .foregroundStyle(isHovering ? JarvisColors.textPrimary : JarvisColors.textSecondary)
                .frame(width: 26, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(JarvisColors.border.opacity(isHovering ? 1 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(action.label)
        .accessibilityLabel(action.label)
        .animation(JarvisAnimation.micro, value: isHovering)
    }
}
