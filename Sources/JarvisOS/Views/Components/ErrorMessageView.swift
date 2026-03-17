import SwiftUI

/// Inline error card displayed in the chat timeline when something fails.
struct ErrorMessageView: View {
    let errorMessage: String
    let errorDetail: String?
    var onRetry: (() -> Void)?
    var onRetryDifferentModel: (() -> Void)?
    var onCopyError: (() -> Void)?
    var onDismiss: (() -> Void)?
    @State private var showDetail: Bool = false
    @State private var isHovered: Bool = false

    // Legacy convenience initializer for existing call-sites.
    init(
        error: String,
        suggestion: String? = nil,
        retryAction: (() -> Void)? = nil,
        actionTitle: String? = nil,
        customAction: (() -> Void)? = nil
    ) {
        self.errorMessage = error
        self.errorDetail = suggestion
        self.onRetry = retryAction
        self.onRetryDifferentModel = (actionTitle != nil) ? customAction : nil
        self.onCopyError = nil
        self.onDismiss = nil
    }

    init(
        errorMessage: String,
        errorDetail: String? = nil,
        onRetry: (() -> Void)? = nil,
        onRetryDifferentModel: (() -> Void)? = nil,
        onCopyError: (() -> Void)? = nil,
        onDismiss: (() -> Void)? = nil
    ) {
        self.errorMessage = errorMessage
        self.errorDetail = errorDetail
        self.onRetry = onRetry
        self.onRetryDifferentModel = onRetryDifferentModel
        self.onCopyError = onCopyError
        self.onDismiss = onDismiss
    }

    var body: some View {
        VStack(alignment: .leading, spacing: JarvisSpacing.sm) {
            // Row 1 – icon + message + expand chevron
            HStack(spacing: JarvisSpacing.xs) {
                Image(systemName: "xmark.circle.fill")
                    .font(JarvisTypography.subheadlineMedium)
                    .foregroundStyle(JarvisColors.error)

                Text(errorMessage)
                    .font(JarvisTypography.caption)
                    .foregroundStyle(JarvisColors.textPrimary)
                    .lineLimit(2)

                Spacer(minLength: 0)

                if errorDetail != nil {
                    Button {
                        withAnimation(JarvisAnimation.quick) {
                            showDetail.toggle()
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(JarvisTypography.micro)
                            .foregroundStyle(JarvisColors.textTertiary)
                            .rotationEffect(.degrees(showDetail ? 90 : 0))
                            .animation(JarvisAnimation.quick, value: showDetail)
                    }
                    .buttonStyle(.plain)
                }
            }

            // Row 2 – expandable detail
            if showDetail, let detail = errorDetail, !detail.isEmpty {
                ScrollView {
                    Text(detail)
                        .font(JarvisTypography.codeSmall)
                        .foregroundStyle(JarvisColors.textSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 150)
                .padding(JarvisSpacing.sm)
                .background(JarvisColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // Row 3 – action buttons
            HStack(spacing: JarvisSpacing.xs) {
                if let onRetry {
                    ErrorActionButton(
                        label: "Retry",
                        icon: "arrow.clockwise",
                        style: .primary,
                        action: onRetry
                    )
                }

                if let onRetryDifferentModel {
                    ErrorActionButton(
                        label: "Try Different Model",
                        icon: nil,
                        style: .secondary,
                        action: onRetryDifferentModel
                    )
                }

                Spacer(minLength: 0)

                if let onCopyError {
                    ErrorIconButton(icon: "doc.on.doc", action: onCopyError)
                }

                if let onDismiss {
                    ErrorIconButton(icon: "xmark", action: onDismiss)
                }
            }
        }
        .padding(JarvisSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(JarvisColors.surface)
        )
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(
                topLeadingRadius: 8,
                bottomLeadingRadius: 8,
                bottomTrailingRadius: 0,
                topTrailingRadius: 0
            )
            .fill(JarvisColors.error)
            .frame(width: 3)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(JarvisColors.border, lineWidth: 1)
        )
    }
}

// MARK: - Error Action Button (compact capsule)

private struct ErrorActionButton: View {
    enum Style { case primary, secondary }

    let label: String
    let icon: String?
    let style: Style
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon {
                    Image(systemName: icon)
                        .font(JarvisTypography.captionMedium)
                }
                Text(label)
                    .font(JarvisTypography.footnoteMedium)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(backgroundFill)
            .foregroundStyle(foregroundColor)
            .clipShape(Capsule())
            .animation(JarvisAnimation.micro, value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }

    private var backgroundFill: Color {
        switch style {
        case .primary:
            return isHovered ? JarvisColors.accent.opacity(0.25) : JarvisColors.accent.opacity(0.15)
        case .secondary:
            return isHovered ? JarvisColors.border : JarvisColors.separator
        }
    }

    private var foregroundColor: Color {
        switch style {
        case .primary: return .blue
        case .secondary: return JarvisColors.textSecondary
        }
    }
}

// MARK: - Error Icon-Only Button

private struct ErrorIconButton: View {
    let icon: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(JarvisTypography.captionMedium)
                .foregroundStyle(JarvisColors.textTertiary)
                .frame(width: 24, height: 24)
                .background(isHovered ? JarvisColors.border : .clear)
                .clipShape(Circle())
                .animation(JarvisAnimation.micro, value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
