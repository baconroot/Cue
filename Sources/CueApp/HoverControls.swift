import SwiftUI

/// Consistent `< 返回` / `< 列表` header button with subtle hover background.
struct HoverBackButton: View {
    let title: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 11.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
            }
            .foregroundStyle(hovering ? .primary : .secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(hovering ? Color.primary.opacity(0.08) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.11), value: hovering)
    }
}

/// Square icon button with crisp hover background (and soft red tint for destructive actions like Delete).
struct HoverIconButton: View {
    let systemName: String
    let helpText: String
    var isActive: Bool = false
    var isDestructive: Bool = false
    var size: CGFloat = 26
    var iconSize: CGFloat = 12
    let action: () -> Void
    @State private var hovering = false

    private var foregroundColor: Color {
        if isDestructive {
            return hovering ? .red : .secondary
        }
        if isActive || hovering {
            return .primary
        }
        return .secondary
    }

    private var backgroundColor: Color {
        if isDestructive {
            return hovering ? Color.red.opacity(0.14) : Color.clear
        }
        if isActive {
            return Color.primary.opacity(hovering ? 0.14 : 0.09)
        }
        return hovering ? Color.primary.opacity(0.08) : Color.clear
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: .medium))
                .foregroundStyle(foregroundColor)
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(backgroundColor)
                )
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.11), value: hovering)
        .help(helpText)
    }
}

/// Secondary pill button (presets, Import/Export, permissions, empty-state CTA) with tactile hover state.
struct HoverPillButton: View {
    let title: String
    var isActive: Bool = false
    var fontSize: CGFloat = 11.5
    var horizontalPadding: CGFloat = 9
    var tracking: CGFloat = 0
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: fontSize, weight: .medium))
                .tracking(tracking)
                .foregroundStyle(isActive ? Color(nsColor: .controlBackgroundColor) : .primary)
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            isActive
                                ? Color.primary.opacity(hovering ? 0.96 : 0.86)
                                : Color.primary.opacity(hovering ? 0.13 : 0.065)
                        )
                )
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.11), value: hovering)
    }
}

/// Outlined secondary button (e.g. custom shortcut recorder) with soft hover fill.
struct HoverOutlineButton: View {
    let title: String
    var isActive: Bool = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isActive || hovering ? .primary : .secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            isActive
                                ? Color.primary.opacity(0.08)
                                : (hovering ? Color.primary.opacity(0.065) : Color.clear)
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(
                            isActive
                                ? Color.primary.opacity(0.45)
                                : Color.primary.opacity(hovering ? 0.28 : 0.14),
                            lineWidth: 0.9
                        )
                )
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.11), value: hovering)
    }
}

/// Compact link-style action button (e.g. footer "去授权") with subtle pill hover background.
struct HoverLinkButton: View {
    let title: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary)
                .underline(!hovering)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(hovering ? Color.primary.opacity(0.09) : Color.clear)
                )
                .contentShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.11), value: hovering)
    }
}
