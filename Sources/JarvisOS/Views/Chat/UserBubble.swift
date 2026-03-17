import SwiftUI

/// Right-aligned user message bubble.
struct UserBubble: View {
    let message: Message
    @EnvironmentObject private var chatVM: ChatViewModel
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top) {
            Spacer(minLength: 60)

            VStack(alignment: .trailing, spacing: JarvisSpacing.xs) {
                Text(message.content)
                    .font(JarvisTypography.body)
                    .foregroundStyle(.white)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        LinearGradient(
                            colors: [Color(red: 0.0, green: 0.48, blue: 1.0),
                                     Color(red: 0.0, green: 0.38, blue: 0.85)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                // Branch navigator (disabled in MVP)

                HStack(spacing: 0) {
                    Spacer()
                    MessageActions(message: message, actions: [.copy, .edit])
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .transition(.asymmetric(
            insertion: .opacity.combined(with: .move(edge: .bottom)),
            removal: .opacity
        ))
        .scaleEffect(appeared ? 1.0 : 0.95, anchor: .trailing)
        .opacity(appeared ? 1.0 : 0)
        .onAppear {
            withAnimation(reduceMotion ? nil : JarvisAnimation.quick) {
                appeared = true
            }
        }
    }
}
