import CueCore
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel
    @State private var launchAtLogin: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    hotkeySection
                    behaviorSection
                    permissionSection
                    dataSection
                }
                .padding(16)
            }

            if let notice = model.notice {
                hairlineDivider
                HStack(spacing: 6) {
                    Text(notice.message)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .frame(height: 30)
                .background(Color.primary.opacity(0.02))
            }
        }
        .onAppear {
            model.refreshAccessibilityStatus()
            launchAtLogin = model.launchAtLoginEnabled
        }
    }

    private var headerBar: some View {
        HStack {
            Button {
                model.returnToPicker()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text("返回")
                        .font(.system(size: 12.5, weight: .medium))
                }
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)

            Spacer()

            Text("设置")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)

            Spacer()

            Text("Esc")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.tertiary)
                .frame(width: 42, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
    }

    private var hotkeySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("全局呼出快捷键")

            HStack(spacing: 6) {
                ForEach(HotkeySpec.presets, id: \.spec) { preset in
                    let active = !model.isRecordingHotkey && model.settings.hotkey == preset.spec
                    Button {
                        model.updateHotkey(preset.spec)
                    } label: {
                        Text(preset.label)
                            .font(.system(size: 12, weight: .medium))
                            .tracking(0.4)
                            .foregroundStyle(active ? Color(nsColor: .controlBackgroundColor) : .primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(active ? Color.primary.opacity(0.86) : Color.primary.opacity(0.06))
                            )
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 4)

                Button {
                    if model.isRecordingHotkey {
                        model.stopHotkeyRecordingIfNeeded()
                    } else {
                        model.beginHotkeyRecording()
                    }
                } label: {
                    Text(model.isRecordingHotkey ? "请按下组合键…" : "自定义 (\(model.settings.hotkey.displayString))")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(model.isRecordingHotkey ? .primary : .secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(
                                    model.isRecordingHotkey ? Color.primary.opacity(0.45) : Color.primary.opacity(0.14),
                                    lineWidth: 0.9
                                )
                        )
                }
                .buttonStyle(.plain)
            }

            if model.hotkeyRegistrationFailed {
                Text("当前快捷键可能与其他应用冲突，请换一个组合键。")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }
        }
    }

    private var behaviorSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("填入与启动")

            settingsToggleRow(
                title: "选中后自动填入原输入框",
                subtitle: "关闭后点击仅复制到剪贴板",
                isOn: Binding(
                    get: { model.settings.autoPaste },
                    set: { model.setAutoPaste($0) }
                )
            )

            if model.settings.autoPaste {
                settingsToggleRow(
                    title: "填入后自动还原原剪贴板",
                    subtitle: "保留你之前的文本或截图内容",
                    isOn: Binding(
                        get: { model.settings.restoreClipboard },
                        set: { model.setRestoreClipboard($0) }
                    )
                )
            }

            if model.canConfigureLaunchAtLogin {
                settingsToggleRow(
                    title: "开机自动启动",
                    subtitle: "常驻菜单栏，随时呼出",
                    isOn: Binding(
                        get: { launchAtLogin },
                        set: { newValue in
                            launchAtLogin = newValue
                            model.setLaunchAtLogin(newValue)
                            launchAtLogin = model.launchAtLoginEnabled
                        }
                    )
                )
            }
        }
    }

    private var permissionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("系统权限")

            HStack {
                HStack(spacing: 7) {
                    Circle()
                        .fill(model.isAccessibilityTrusted ? Color.green.opacity(0.85) : Color.orange.opacity(0.85))
                        .frame(width: 7, height: 7)
                    Text(model.isAccessibilityTrusted ? "辅助功能已授权（支持自动填入）" : "辅助功能未授权（当前仅复制）")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.primary)
                }

                Spacer()

                if !model.isAccessibilityTrusted {
                    subtleButton("开启权限") {
                        model.requestAccessibilityPermission()
                    }
                }
                subtleButton("刷新") {
                    model.refreshAccessibilityStatus()
                }
            }
        }
    }

    private var dataSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("本地数据（内置存储）")

            HStack(spacing: 8) {
                subtleButton("导入 JSON") { model.importPrompts() }
                subtleButton("导出 JSON") { model.exportPrompts() }
                subtleButton("在访达中显示") { model.revealDataDirectory() }
                Spacer()
                Text("共 \(model.prompts.count) 条")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.secondary)
    }

    private func settingsToggleRow(
        title: String,
        subtitle: String,
        isOn: Binding<Bool>
    ) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            CueSwitch(isOn: isOn)
        }
    }

    private func subtleButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.065))
                )
        }
        .buttonStyle(.plain)
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 0.75)
    }
}

/// Custom tactile switch that avoids macOS 26 Liquid Glass knob clipping inside non-activating NSPanels.
private struct CueSwitch: View {
    @Binding var isOn: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let trackWidth: CGFloat = 34
    private let trackHeight: CGFloat = 20
    private let knobSize: CGFloat = 16

    private var trackColor: Color {
        if isOn {
            colorScheme == .dark ? Color.white.opacity(0.88) : Color.black.opacity(0.82)
        } else {
            colorScheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.15)
        }
    }

    private var knobColor: Color {
        if isOn && colorScheme == .dark {
            Color(white: 0.13)
        } else {
            Color.white
        }
    }

    var body: some View {
        Button {
            if reduceMotion {
                isOn.toggle()
            } else {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                    isOn.toggle()
                }
            }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule(style: .continuous)
                    .fill(trackColor)
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                    )

                Circle()
                    .fill(knobColor)
                    .frame(width: knobSize, height: knobSize)
                    .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.2), radius: 1.5, x: 0, y: 0.75)
                    .padding(2)
            }
            .frame(width: trackWidth, height: trackHeight)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isOn ? "已开启" : "已关闭")
        .accessibilityAddTraits(.isButton)
    }
}
