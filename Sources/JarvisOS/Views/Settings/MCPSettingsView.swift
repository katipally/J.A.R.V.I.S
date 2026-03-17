import SwiftUI

/// MCP server status display — servers are managed by the backend automatically.
struct MCPSettingsView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("MCP Tool Servers")
                        .font(JarvisTypography.sectionHeader)
                        .foregroundStyle(JarvisColors.textPrimary)
                    Text("MCP servers are managed automatically by the backend. All tools are available through the agent system.")
                        .font(JarvisTypography.caption)
                        .foregroundStyle(JarvisColors.textTertiary)
                }

                SettingsCard {
                    VStack(alignment: .leading, spacing: JarvisSpacing.sm) {
                        Label {
                            Text("Built-in Servers")
                                .font(JarvisTypography.subheadlineMedium)
                        } icon: {
                            Image(systemName: "server.rack")
                                .foregroundStyle(JarvisColors.accent)
                        }

                        ForEach(builtInServers, id: \.name) { server in
                            HStack(spacing: JarvisSpacing.sm) {
                                Image(systemName: server.icon)
                                    .font(JarvisTypography.footnote)
                                    .foregroundStyle(JarvisColors.accent)
                                    .frame(width: 20)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(server.name)
                                        .font(JarvisTypography.footnoteMedium)
                                        .foregroundStyle(JarvisColors.textPrimary)
                                    Text(server.description)
                                        .font(JarvisTypography.smallCaption)
                                        .foregroundStyle(JarvisColors.textTertiary)
                                }
                                Spacer()
                                Text("Auto")
                                    .font(JarvisTypography.smallCaption)
                                    .foregroundStyle(JarvisColors.success)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(JarvisColors.success.opacity(0.1))
                                    .clipShape(Capsule())
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .padding(20)
        }
    }

    private struct ServerInfo {
        let name: String
        let icon: String
        let description: String
    }

    private var builtInServers: [ServerInfo] {
        [
            ServerInfo(name: "Filesystem", icon: "folder", description: "File read, write, edit, search, glob"),
            ServerInfo(name: "macOS", icon: "desktopcomputer", description: "Shell, AppleScript, system apps, GUI automation"),
            ServerInfo(name: "Web & Coding", icon: "globe", description: "Web fetch, search, git, code analysis"),
            ServerInfo(name: "Screen", icon: "camera.viewfinder", description: "Screenshot, OCR, screen analysis"),
        ]
    }
}
