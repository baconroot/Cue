import AppKit
import CueCore
import SwiftUI

struct CueRootView: View {
    @Bindable var model: AppModel

    var body: some View {
        Group {
            switch model.mode {
            case .picker:
                PickerView(model: model)
            case .editor(let draft):
                PromptEditorView(model: model, initialDraft: draft)
                    .id(draft.draftID)
            case .settings:
                SettingsView(model: model)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .circular))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .circular)
                .strokeBorder(Color.primary.opacity(0.11), lineWidth: 0.75)
        )
    }
}

struct PickerView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            hairlineDivider
            promptListArea
            hairlineDivider
            footerBar
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.secondary)

            SearchTextField(
                text: $model.searchQuery,
                placeholder: "搜索 Prompt…",
                focusToken: model.focusSearchToken,
                onMoveUp: { model.moveSelection(delta: -1) },
                onMoveDown: { model.moveSelection(delta: 1) },
                onSubmit: { shiftPressed in
                    if model.filteredPrompts.isEmpty,
                       !model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        model.openNewPromptEditor(prefillTitle: model.searchQuery)
                    } else {
                        model.activateSelectedPrompt(copyOnly: shiftPressed)
                    }
                },
                onCancel: { model.hidePanel() }
            )
            .frame(height: 24)

            if !model.searchQuery.isEmpty {
                HoverIconButton(
                    systemName: "xmark.circle.fill",
                    helpText: "清空搜索",
                    size: 24,
                    iconSize: 13
                ) {
                    model.searchQuery = ""
                }
            }

            HStack(spacing: 2) {
                HoverIconButton(systemName: "plus", helpText: "新建 Prompt (⌘N)", size: 28, iconSize: 13) {
                    model.openNewPromptEditor(prefillTitle: model.searchQuery)
                }
                HoverIconButton(systemName: "gearshape", helpText: "设置 (⌘,)", size: 28, iconSize: 13) {
                    model.openSettings()
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 50)
    }

    @ViewBuilder
    private var promptListArea: some View {
        let items = model.filteredPrompts

        if items.isEmpty {
            emptyState
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            PromptRowView(
                                item: item,
                                shortcutIndex: index < 9 ? index + 1 : nil,
                                isSelected: model.selectedPrompt?.id == item.id,
                                isHovered: model.hoveredPromptID == item.id,
                                onSelect: {
                                    let shiftPressed = NSEvent.modifierFlags.contains(.shift)
                                    model.activatePrompt(item, copyOnly: shiftPressed)
                                },
                                onCopyOnly: {
                                    model.activatePrompt(item, copyOnly: true)
                                },
                                onEdit: {
                                    model.openEditor(for: item)
                                },
                                onTogglePin: {
                                    model.togglePin(for: item.id)
                                },
                                onDelete: {
                                    model.deletePrompt(id: item.id)
                                }
                            )
                            .id(item.id)
                            .onHover { hovering in
                                if hovering {
                                    model.hoveredPromptID = item.id
                                    model.selectedPromptID = item.id
                                } else if model.hoveredPromptID == item.id {
                                    model.hoveredPromptID = nil
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 6)
                }
                .onChange(of: model.selectedPromptID) { _, newID in
                    guard let newID else { return }
                    proxy.scrollTo(newID, anchor: .center)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Text(model.prompts.isEmpty ? "还没有收藏任何 Prompt" : "没有找到匹配的 Prompt")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)

            let query = model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            HoverPillButton(
                title: query.isEmpty ? "新建第一条 Prompt" : "新建「\(query)」",
                fontSize: 12,
                horizontalPadding: 10
            ) {
                model.openNewPromptEditor(prefillTitle: model.searchQuery)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 96)
        .padding(.vertical, 6)
    }

    private var footerBar: some View {
        HStack(spacing: 8) {
            if let notice = model.notice {
                HStack(spacing: 6) {
                    Circle()
                        .fill(notice.kind == .warning ? Color.orange.opacity(0.85) : Color.secondary)
                        .frame(width: 6, height: 6)
                    Text(notice.message)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else if model.settings.autoPaste && !model.isAccessibilityTrusted {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.orange.opacity(0.8))
                        .frame(width: 6, height: 6)
                    Text("未开启辅助功能，点击暂为复制")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    HoverLinkButton(title: "去授权") {
                        model.requestAccessibilityPermission()
                    }
                }
            } else {
                Text("点击或 ↵ 填入  ·  ⇧ 仅复制  ·  ⌘E 编辑")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Text(model.settings.hotkey.displayString)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14)
        .frame(height: 32)
        .background(Color.primary.opacity(0.02))
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 0.75)
    }
}

private struct PromptRowView: View {
    let item: PromptItem
    let shortcutIndex: Int?
    let isSelected: Bool
    let isHovered: Bool
    let onSelect: () -> Void
    let onCopyOnly: () -> Void
    let onEdit: () -> Void
    let onTogglePin: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 5) {
                    if item.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                    }
                    Text(item.title)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }

                Text(item.previewLine)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if isHovered {
                HStack(spacing: 2) {
                    HoverIconButton(
                        systemName: item.isPinned ? "pin.slash" : "pin",
                        helpText: item.isPinned ? "取消置顶" : "置顶",
                        size: 24,
                        iconSize: 11.5
                    ) {
                        onTogglePin()
                    }
                    HoverIconButton(
                        systemName: "pencil",
                        helpText: "编辑 (⌘E)",
                        size: 24,
                        iconSize: 11.5
                    ) {
                        onEdit()
                    }
                }
            } else if let shortcutIndex {
                Text("⌘\(shortcutIndex)")
                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 50)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(rowBackground)
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onTapGesture {
            onSelect()
        }
        .contextMenu {
            Button("填入到当前输入框") { onSelect() }
            Button("仅复制到剪贴板") { onCopyOnly() }
            Divider()
            Button("编辑…") { onEdit() }
            Button(item.isPinned ? "取消置顶" : "置顶") { onTogglePin() }
            Divider()
            Button("删除", role: .destructive) { onDelete() }
        }
    }

    private var rowBackground: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(
                isSelected
                    ? Color.primary.opacity(0.08)
                    : (isHovered ? Color.primary.opacity(0.04) : Color.clear)
            )
    }
}
