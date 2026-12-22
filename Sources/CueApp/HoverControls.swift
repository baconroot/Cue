import SwiftUI

enum CueTheme {
    /// Cue's signature Apple Blue matching the app icon, calibrated for light and dark glass.
    static func accent(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.19, green: 0.56, blue: 1.00)
            : Color(red: 0.11, green: 0.48, blue: 0.95)
    }

    static func accentHover(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.27, green: 0.62, blue: 1.00)
            : Color(red: 0.08, green: 0.42, blue: 0.89)
    }
}

/// Consistent `< 返回` / `< 列表` header button with subtle hover background.
struct HoverBackButton: View {
    let title: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
            }
            .foregroundStyle(hovering ? .primary : .secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(hovering ? Color.primary.opacity(0.08) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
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
    var size: CGFloat = 28
    var iconSize: CGFloat = 13
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    private var foregroundColor: Color {
        if isDestructive {
            return hovering ? .red : .secondary
        }
        if isActive {
            return CueTheme.accent(for: colorScheme)
        }
        return hovering ? .primary : .secondary
    }

    private var backgroundColor: Color {
        if isDestructive {
            return hovering ? Color.red.opacity(0.14) : Color.clear
        }
        if isActive {
            return CueTheme.accent(for: colorScheme).opacity(hovering ? 0.20 : 0.13)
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
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(backgroundColor)
                )
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.11), value: hovering)
        .help(helpText)
    }
}

/// Secondary pill button (Import/Export, permissions, empty-state CTA) with tactile hover state.
struct HoverPillButton: View {
    let title: String
    var isActive: Bool = false
    var fontSize: CGFloat = 12.5
    var horizontalPadding: CGFloat = 10
    var tracking: CGFloat = 0
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: fontSize, weight: .medium))
                .tracking(tracking)
                .foregroundStyle(isActive ? Color.white : Color.primary)
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, 5.5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            isActive
                                ? (hovering ? CueTheme.accentHover(for: colorScheme) : CueTheme.accent(for: colorScheme))
                                : Color.primary.opacity(hovering ? 0.13 : 0.065)
                        )
                )
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.11), value: hovering)
    }
}

/// Compact selectable chip used in the group filter bar and editor group selector.
struct GroupChipButton: View {
    let title: String
    var isSelected: Bool = false
    var isSubtle: Bool = false
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    private var foregroundColor: Color {
        if isSelected {
            return .white
        }
        if isSubtle {
            return hovering ? .primary : .secondary
        }
        return hovering ? .primary : .primary.opacity(0.84)
    }

    private var backgroundColor: Color {
        if isSelected {
            return hovering ? CueTheme.accentHover(for: colorScheme) : CueTheme.accent(for: colorScheme)
        }
        if isSubtle {
            return hovering ? Color.primary.opacity(0.09) : Color.clear
        }
        return Color.primary.opacity(hovering ? 0.11 : 0.055)
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: isSelected ? .medium : .regular))
                .foregroundStyle(foregroundColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                        .fill(backgroundColor)
                )
                .contentShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.11), value: hovering)
    }
}

/// Interactive shortcut recorder pill: click to record a new key combo, Esc or click again to cancel.
struct HoverHotkeyRecorder: View {
    let displayString: String
    let isRecording: Bool
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    var body: some View {
        let accent = CueTheme.accent(for: colorScheme)

        Button(action: action) {
            Text(isRecording ? "按下组合键…" : displayString)
                .font(.system(size: 13, weight: .medium))
                .tracking(isRecording ? 0 : 0.4)
                .foregroundStyle(isRecording ? accent : (hovering ? Color.primary : Color.primary.opacity(0.88)))
                .frame(minWidth: 96)
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            isRecording
                                ? accent.opacity(0.11)
                                : Color.primary.opacity(hovering ? 0.11 : 0.06)
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(
                            isRecording
                                ? accent.opacity(0.65)
                                : Color.primary.opacity(hovering ? 0.25 : 0.12),
                            lineWidth: isRecording ? 1.15 : 0.85
                        )
                )
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.11), value: hovering)
        .help(isRecording ? "按下新快捷键，或按 Esc 取消" : "点击自定义快捷键")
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
                .font(.system(size: 12, weight: .medium))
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
