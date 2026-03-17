import SwiftUI

// MARK: - Hover Highlight

struct JarvisHoverModifier: ViewModifier {
    var action: ((Bool) -> Void)?
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .background(isHovered ? JarvisColors.separator : .clear)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .animation(JarvisAnimation.micro, value: isHovered)
            .onHover { hovering in
                isHovered = hovering
                action?(hovering)
            }
    }
}

// MARK: - View Convenience Extensions

extension View {
    func jarvisHover(action: ((Bool) -> Void)? = nil) -> some View {
        modifier(JarvisHoverModifier(action: action))
    }
}
