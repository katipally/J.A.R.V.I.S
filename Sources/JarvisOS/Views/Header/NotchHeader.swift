import SwiftUI

/// 3-column header: left tabs | center camera buffer | right actions.
/// Mirrors boring.notch pattern: left/right sections flanking the physical camera notch.
struct NotchHeader: View {
    @EnvironmentObject private var vm: NotchViewModel
    @EnvironmentObject private var chatVM: ChatViewModel
    @EnvironmentObject private var backendManager: BackendManager
    @Namespace private var tabNamespace

    private var isExpanded: Bool { vm.state == .expanded }
    private var rowHeight: CGFloat { max(vm.closedNotchSize.height, 32) }

    var body: some View {
        HStack(spacing: 0) {
            // Left: Tab bar
            leftTabs
                .frame(maxWidth: .infinity, alignment: .leading)

            // Center: camera buffer (same width as the closed notch)
            Rectangle()
                .fill(.black)
                .frame(width: vm.closedNotchSize.width, height: rowHeight)
                .mask {
                    NotchShape(topCornerRadius: 6, bottomCornerRadius: 14)
                }

            // Right: actions
            rightActions
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: rowHeight)
        .padding(.horizontal, isExpanded ? JarvisSpacing.md : JarvisSpacing.sm)
        .padding(.top, 0)
    }

    // MARK: - Left tabs

    @ViewBuilder
    private var leftTabs: some View {
        HStack(spacing: JarvisSpacing.xxs) {
            ForEach(NotchTab.allCases) { tab in
                TabButton(
                    tab: tab,
                    isSelected: vm.activeTab == tab,
                    namespace: tabNamespace,
                    badgeCount: 0
                ) {
                    vm.selectTab(tab)
                }
            }
        }
    }

    // MARK: - Right actions

    @ViewBuilder
    private var rightActions: some View {
        HStack(spacing: JarvisSpacing.xxs) {
            // Backend status indicator
            BackendStatusDot(status: backendManager.status)

            // New chat
            HeaderActionButton(icon: "plus.bubble", helpText: "New Chat") {
                Task { await chatVM.newConversation() }
            }

            // Settings
            HeaderActionButton(icon: "gearshape", helpText: "Settings") {
                NotificationCenter.default.post(name: .openSettingsWindow, object: nil)
            }

            // Close / collapse
            if vm.state != .closed {
                HeaderActionButton(icon: "chevron.up", helpText: "Close", size: 10) {
                    vm.close()
                }
            }
        }
    }
}

private struct HeaderActivityPill: View {
    let text: String
    @State private var animatePulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: JarvisSpacing.xs) {
            Circle()
                .fill(.cyan.opacity(0.9))
                .frame(width: 5, height: 5)
                .scaleEffect(reduceMotion ? 1.0 : (animatePulse ? 1.2 : 0.85))
                .opacity(reduceMotion ? 0.8 : (animatePulse ? 1 : 0.6))
                .animation(
                    reduceMotion ? .none : .easeInOut(duration: 0.8).repeatForever(autoreverses: true),
                    value: animatePulse
                )
            Text(text)
                .font(JarvisTypography.captionMedium)
                .foregroundStyle(JarvisColors.textSecondary)
        }
        .padding(.horizontal, JarvisSpacing.sm)
        .padding(.vertical, JarvisSpacing.xxs)
        .background(
            Capsule()
                .fill(JarvisColors.border)
                .overlay(Capsule().strokeBorder(JarvisColors.border, lineWidth: 0.5))
        )
        .onAppear { animatePulse = !reduceMotion }
        .onDisappear { animatePulse = false }
        .onChange(of: reduceMotion) { _, newValue in
            animatePulse = !newValue
        }
        .transition(.move(edge: .trailing).combined(with: .opacity))
    }
}

// MARK: - Header action button with hover effect

struct HeaderActionButton: View {
    let icon: String
    var helpText: String = ""
    var size: CGFloat = 12
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(isHovering ? JarvisColors.textPrimary : JarvisColors.textSecondary)
                .frame(width: 24, height: 24)
                .background(
                    Circle()
                        .fill(JarvisColors.border.opacity(isHovering ? 1 : 0))
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(helpText)
        .accessibilityLabel(helpText)
        .animation(JarvisAnimation.micro, value: isHovering)
    }
}

// MARK: - Tab button with glass capsule indicator

struct TabButton: View {
    let tab: NotchTab
    let isSelected: Bool
    var namespace: Namespace.ID
    var badgeCount: Int = 0
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: JarvisSpacing.xs) {
                Image(systemName: tab.icon)
                    .font(JarvisTypography.footnoteMedium)

                if isSelected {
                    Text(tab.rawValue)
                        .font(JarvisTypography.footnoteMedium)
                        .lineLimit(1)
                        .transition(.asymmetric(
                            insertion: .push(from: .leading).combined(with: .opacity),
                            removal: .push(from: .trailing).combined(with: .opacity)
                        ))
                }
            }
            .foregroundStyle(isSelected ? JarvisColors.textPrimary : (isHovering ? JarvisColors.textSecondary : JarvisColors.textTertiary))
            .padding(.horizontal, isSelected ? JarvisSpacing.md : JarvisSpacing.sm)
            .padding(.vertical, JarvisSpacing.xxs)
            .background {
                if isSelected {
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [JarvisColors.border, JarvisColors.border],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(JarvisColors.border, lineWidth: 0.5)
                        )
                        .matchedGeometryEffect(id: "tab_indicator", in: namespace)
                } else if isHovering {
                    Capsule()
                        .fill(JarvisColors.separator)
                }
            }
            .contentShape(Capsule())
            .overlay(alignment: .topTrailing) {
                if badgeCount > 0 {
                    Text("\(badgeCount)")
                        .font(JarvisTypography.micro)
                        .foregroundStyle(JarvisColors.textPrimary)
                        .padding(3)
                        .background(Circle().fill(JarvisColors.error))
                        .offset(x: 4, y: -4)
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(JarvisAnimation.micro) {
                isHovering = hovering
            }
        }
        .accessibilityLabel("\(tab.rawValue) tab")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Backend status indicator

struct BackendStatusDot: View {
    let status: BackendManager.Status
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var color: Color {
        switch status {
        case .running:  return JarvisColors.success
        case .starting: return JarvisColors.warning
        case .stopped:  return JarvisColors.textTertiary
        case .error:    return JarvisColors.error
        }
    }

    private var helpText: String {
        switch status {
        case .running:         return "Backend running"
        case .starting:        return "Backend starting…"
        case .stopped:         return "Backend stopped"
        case .error(let msg):  return "Backend error: \(msg)"
        }
    }

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .overlay(
                Circle()
                    .fill(color.opacity(status == .starting ? 0.5 : 0))
                    .frame(width: 12, height: 12)
                    .opacity(status == .starting ? 1 : 0)
                    .animation(
                        reduceMotion ? .none : .easeInOut(duration: 0.8).repeatForever(autoreverses: true),
                        value: status == .starting
                    )
            )
            .help(helpText)
            .accessibilityLabel(helpText)
            .padding(.horizontal, JarvisSpacing.xxs)
    }
}

// MARK: - Model quick-switch

struct ModelPickerButton: View {
    @ObservedObject private var settings = SettingsManager.shared
    @State private var isHovering = false

    private var shortModelName: String {
        let name = settings.activeModel
        // Truncate long model names
        if name.count > 12 {
            return String(name.prefix(10)) + "…"
        }
        return name
    }

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "cpu")
                .font(JarvisTypography.micro)
            Text(shortModelName)
                .font(JarvisTypography.codeMicro)
                .lineLimit(1)
        }
        .foregroundStyle(isHovering ? JarvisColors.textSecondary : JarvisColors.textTertiary)
        .padding(.horizontal, JarvisSpacing.xs)
        .padding(.vertical, JarvisSpacing.xxxs)
        .background(
            Capsule()
                .fill(isHovering ? JarvisColors.border : JarvisColors.separator)
        )
        .onHover { isHovering = $0 }
        .help("Current model: \(settings.activeModel)")
    }
}
