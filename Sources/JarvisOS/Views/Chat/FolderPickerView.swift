import AppKit
import SwiftUI

/// Folder-first empty state — shown when no directory is selected.
/// Minimal design: large folder icon + "Select Directory" button.
struct FolderPickerView: View {
    @EnvironmentObject private var chatVM: ChatViewModel

    var body: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "folder.badge.questionmark")
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(JarvisColors.textTertiary)
                .symbolRenderingMode(.hierarchical)

            VStack(spacing: 6) {
                Text("Select a directory to start")
                    .font(JarvisTypography.headline)
                    .foregroundStyle(JarvisColors.textPrimary)

                Text("Jarvis needs a working directory to read, write, and manage files.")
                    .font(JarvisTypography.footnote)
                    .foregroundStyle(JarvisColors.textTertiary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
            }

            Button {
                pickDirectory()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "folder")
                        .font(.system(size: 13, weight: .medium))
                    Text("Choose Directory")
                        .font(JarvisTypography.footnoteMedium)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(JarvisColors.accent)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func pickDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Select"
        panel.message = "Choose the working directory for this conversation"
        panel.level = NSWindow.Level(.init(Int32(NSWindow.Level.mainMenu.rawValue) + 4))
        if panel.runModal() == .OK, let url = panel.url {
            chatVM.selectedDirectory = url.path
        }
    }
}
