import SwiftUI

/// Voice mode — under construction placeholder.
struct VoiceView: View {
    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Text("🚧")
                .font(JarvisTypography.hero)
            Text("Voice Mode")
                .font(JarvisTypography.headline)
                .foregroundStyle(JarvisColors.textPrimary)
            Text("Coming Soon")
                .font(JarvisTypography.caption)
                .foregroundStyle(JarvisColors.textTertiary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
