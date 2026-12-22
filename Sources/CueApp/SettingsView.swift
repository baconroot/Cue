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
                    Circle()
                        .fill(notice.kind == .warning ? Color.orange.opacity(0.85) : Color.secondary)
                        .frame(width: 6, height: 6)
                    Text(notice.message)
                        .font(.system(size: 11.5))
                        .foregroundStyle(notice.kind == .warning ? .orange : .secondary)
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
            HoverBackButton(title: "返回") {
                model.returnToPicker()
            }

            Spacer()

            Text("设置")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)

            Spacer()

            Text("Esc")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.tertiary)
                .frame(width: 48, alignment: .trailing)
        }
        .padding(.leading, 7)
        .padding(.trailing, 14)
        .frame(height: 44)
    }

    private var hotkeySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("快捷键")

            hotkeyRow(
                title: "全局呼出",
                subtitle: "随时呼出或收起 Cue 浮窗",
                action: .togglePanel,
                currentSpec: model.settings.hotkey,
                defaultSpec: .optionSpace
            )

            hotkeyRow(
                title: "划词快速收藏",
                subtitle: "选中文字后按下，起个标题即可存入",
                action: .captureSelection,
                currentSpec: model.settings.captureHotkey,
                defaultSpec: .optionShiftC
            )
        }
    }

    private func hotkeyRow(
        title: String,
        subtitle: String,
        action: HotkeyAction,
        currentSpec: HotkeySpec,
        defaultSpec: HotkeySpec
    ) -> some View {
        let isRecordingThis = model.recordingHotkeyTarget == action

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1.5) {
                    Text(title)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                if !isRecordingThis && currentSpec != defaultSpec {
                    HoverIconButton(
                        systemName: "arrow.counterclockwise",
                        helpText: "恢复默认 (\(defaultSpec.displayString))",
                        size: 24,
                        iconSize: 11
                    ) {
                        model.updateHotkey(defaultSpec, for: action)
                    }
                }

                HoverHotkeyRecorder(
                    displayString: currentSpec.displayString,
                    isRecording: isRecordingThis
                ) {
                    if isRecordingThis {
                        model.stopHotkeyRecordingIfNeeded()
                    } else {
                        model.beginHotkeyRecording(for: action)
                    }
                }
            }

            if model.failedHotkeyActions.contains(action) {
                Text("当前快捷键可能与其他应用冲突，请点击重新录入。")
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
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("系统权限")

            HStack {
                HStack(spacing: 7) {
                    Circle()
                        .fill(model.isAccessibilityTrusted ? Color.green.opacity(0.85) : Color.orange.opacity(0.85))
                        .frame(width: 7, height: 7)
                    Text(
                        model.isAccessibilityTrusted
                            ? "辅助功能已授权（支持自动填入与划词收藏）"
                            : "辅助功能未授权（自动填入和划词收藏不可用）"
                    )
                        .font(.system(size: 12.5))
                        .foregroundStyle(.primary)
                }

                Spacer()

                if !model.isAccessibilityTrusted {
                    subtleButton("开启权限") {
                        model.requestAccessibilityPermission()
                    }
                    if model.canConfigureLaunchAtLogin {
                        subtleButton("重启应用") {
                            model.relaunchApplication()
                        }
                    }
                }
            }

            if !model.isAccessibilityTrusted {
                Text("若列表里已开启仍未生效，请先选中 Cue 点「−」删除后重新添加，再重启应用。")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var dataSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("数据")

            HStack(spacing: 8) {
                subtleButton("导入 JSON") { model.importPrompts() }
                subtleButton("导出 JSON") { model.exportPrompts() }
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
        HoverPillButton(title: title, action: action)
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
    @State private var hovering = false

    private let trackWidth: CGFloat = 34
    private let trackHeight: CGFloat = 20
    private let knobSize: CGFloat = 16

    private var trackColor: Color {
        if isOn {
            colorScheme == .dark
                ? Color.white.opacity(hovering ? 0.96 : 0.88)
                : Color.black.opacity(hovering ? 0.92 : 0.82)
        } else {
            colorScheme == .dark
                ? Color.white.opacity(hovering ? 0.26 : 0.18)
                : Color.black.opacity(hovering ? 0.22 : 0.15)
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
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.11), value: hovering)
        .accessibilityLabel(isOn ? "已开启" : "已关闭")
        .accessibilityAddTraits(.isButton)
    }
}
