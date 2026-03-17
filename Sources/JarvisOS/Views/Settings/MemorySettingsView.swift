import SwiftUI

/// Memory settings — not available in MVP.
struct MemorySettingsView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Memory")
                        .font(JarvisTypography.sectionHeader)
                        .foregroundStyle(JarvisColors.textPrimary)
                    Text("Persistent memory is not yet available in this version.")
                        .font(JarvisTypography.caption)
                        .foregroundStyle(JarvisColors.textTertiary)
                }

                SettingsCard {
                    HStack(spacing: JarvisSpacing.sm) {
                        Image(systemName: "brain.filled.head.profile")
                            .font(.title3)
                            .foregroundStyle(JarvisColors.textTertiary)
                        Text("Coming soon — the agent will learn from your preferences and past interactions.")
                            .font(JarvisTypography.caption)
                            .foregroundStyle(JarvisColors.textSecondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            .padding(20)
        }
    }
}
