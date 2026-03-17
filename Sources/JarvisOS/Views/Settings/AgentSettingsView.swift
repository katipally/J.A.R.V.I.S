import SwiftUI

/// Agent configuration — agents are built-in for MVP.
struct AgentSettingsView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Agents")
                        .font(JarvisTypography.sectionHeader)
                        .foregroundStyle(JarvisColors.textPrimary)
                    Text("Built-in agents handle different task categories. The orchestrator delegates work automatically.")
                        .font(JarvisTypography.caption)
                        .foregroundStyle(JarvisColors.textTertiary)
                }

                ForEach(builtInAgents, id: \.name) { agent in
                    SettingsCard {
                        HStack(spacing: JarvisSpacing.sm) {
                            Image(systemName: agent.icon)
                                .font(.title3)
                                .foregroundStyle(JarvisColors.accent)
                                .frame(width: 32, height: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(agent.name)
                                    .font(JarvisTypography.subheadlineMedium)
                                    .foregroundStyle(JarvisColors.textPrimary)
                                Text(agent.description)
                                    .font(JarvisTypography.caption)
                                    .foregroundStyle(JarvisColors.textTertiary)
                            }
                            Spacer()
                            Text("Active")
                                .font(JarvisTypography.smallCaption)
                                .foregroundStyle(JarvisColors.success)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(JarvisColors.success.opacity(0.1))
                                .clipShape(Capsule())
                        }
                    }
                }
            }
            .padding(20)
        }
    }

    private struct AgentInfo {
        let name: String
        let icon: String
        let description: String
    }

    private var builtInAgents: [AgentInfo] {
        [
            AgentInfo(name: "Orchestrator", icon: "brain", description: "Main agent — plans, reasons, and delegates tasks to subagents"),
            AgentInfo(name: "Coding Agent", icon: "chevron.left.forwardslash.chevron.right", description: "Filesystem, git, code analysis, and project tools"),
            AgentInfo(name: "macOS Agent", icon: "desktopcomputer", description: "Shell commands, AppleScript, system apps, GUI automation"),
            AgentInfo(name: "Web Research Agent", icon: "globe", description: "Web search, URL fetching, content extraction"),
        ]
    }
}
