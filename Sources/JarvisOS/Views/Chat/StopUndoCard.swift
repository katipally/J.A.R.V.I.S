import SwiftUI

/// Shown when the user stops the agent mid-execution, offering to undo file changes.
struct StopUndoCard: View {
    let modifiedFiles: [String]
    var onUndoAll: (() -> Void)?
    var onKeepChanges: (() -> Void)?

    @State private var isExpanded: Bool = true

    // MARK: Body

    var body: some View {
        VStack(alignment: .leading, spacing: JarvisSpacing.md) {
            header
            if isExpanded {
                VStack(alignment: .leading, spacing: JarvisSpacing.sm) {
                    fileList
                    actionButtons
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(JarvisSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(JarvisColors.surface)
        )
        .overlay(alignment: .leading) {
            // Amber left accent bar
            RoundedRectangle(cornerRadius: 2)
                .fill(JarvisColors.warning)
                .frame(width: 3)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .animation(JarvisAnimation.standard, value: isExpanded)
    }

    // MARK: - Header

    private var header: some View {
        Button {
            withAnimation(JarvisAnimation.quick) { isExpanded.toggle() }
        } label: {
            HStack(spacing: JarvisSpacing.sm) {
                Image(systemName: "stop.circle")
                    .font(JarvisTypography.subheadlineMedium)
                    .foregroundStyle(JarvisColors.warning)

                Text("Agent stopped")
                    .font(JarvisTypography.headline)
                    .foregroundStyle(JarvisColors.textPrimary)

                Spacer()

                if !modifiedFiles.isEmpty {
                    Text("\(modifiedFiles.count) file\(modifiedFiles.count == 1 ? "" : "s") modified")
                        .font(JarvisTypography.caption)
                        .foregroundStyle(JarvisColors.textTertiary)
                }

                Image(systemName: "chevron.right")
                    .font(JarvisTypography.micro)
                    .foregroundStyle(JarvisColors.textTertiary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - File List

    private var fileList: some View {
        VStack(alignment: .leading, spacing: JarvisSpacing.xxs) {
            ForEach(modifiedFiles, id: \.self) { file in
                HStack(spacing: JarvisSpacing.xs) {
                    Image(systemName: "doc.text")
                        .font(JarvisTypography.micro)
                        .foregroundStyle(JarvisColors.textTertiary)
                    Text(file)
                        .font(JarvisTypography.codeSmall)
                        .foregroundStyle(JarvisColors.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
        .padding(JarvisSpacing.sm)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(JarvisColors.surface)
        )
    }

    // MARK: - Action Buttons

    private var actionButtons: some View {
        HStack(spacing: JarvisSpacing.sm) {
            Button {
                onUndoAll?()
            } label: {
                Label("Undo All Changes", systemImage: "arrow.uturn.backward")
                    .font(JarvisTypography.caption)
            }
            .buttonStyle(.borderedProminent)
            .tint(JarvisColors.warning)
            .controlSize(.small)

            Button {
                onKeepChanges?()
            } label: {
                Text("Keep Changes")
                    .font(JarvisTypography.caption)
            }
            .buttonStyle(.bordered)
            .tint(JarvisColors.textTertiary)
            .controlSize(.small)
        }
    }
}
