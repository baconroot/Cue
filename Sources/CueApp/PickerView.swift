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
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .circular))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .circular)
                .strokeBorder(Color.primary.opacity(0.11), lineWidth: 0.75)
        )
    }
}

struct PickerView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var inlineGroupText: String = ""

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            hairlineDivider
            groupFilterBar
            hairlineDivider
            promptListArea
            hairlineDivider
            footerBar
        }
    }

    private var searchBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.secondary)

            SearchTextField(
                text: $model.searchQuery,
                placeholder: "搜索 Prompt…",
                focusToken: model.focusSearchToken,
                onMoveUp: { model.moveSelection(delta: -1) },
                onMoveDown: { model.moveSelection(delta: 1) },
                onTab: { shiftPressed in
                    model.cycleGroupFilter(delta: shiftPressed ? -1 : 1)
                },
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
            .frame(height: 30)

            if !model.searchQuery.isEmpty {
                HoverIconButton(
                    systemName: "xmark.circle.fill",
                    helpText: "清空搜索",
                    size: 28,
                    iconSize: 15
                ) {
                    model.searchQuery = ""
                }
            }

            HStack(spacing: 3) {
                HoverIconButton(systemName: "plus", helpText: "新建 Prompt (⌘N)", size: 32, iconSize: 15) {
                    model.openNewPromptEditor(prefillTitle: model.searchQuery)
                }
                HoverIconButton(systemName: "gearshape", helpText: "设置 (⌘,)", size: 32, iconSize: 15) {
                    model.openSettings()
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 60)
    }

    private var groupFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(model.groupFilterTabs, id: \.self) { tab in
                    groupTabView(for: tab)
                }

                if case .creating = model.inlineGroupAction {
                    inlineGroupInputPill(placeholder: "新分组名称，回车确认", selectAll: false) {
                        model.createGroup(inlineGroupText)
                        inlineGroupText = ""
                    }
                } else {
                    GroupChipButton(
                        title: model.availableGroups.isEmpty ? "+ 新建分组" : "+",
                        isSelected: false,
                        isSubtle: true
                    ) {
                        inlineGroupText = ""
                        model.beginCreatingGroup()
                    }
                    .help("新建分组")
                }
            }
            .padding(.horizontal, 14)
        }
        .frame(height: 38)
        .background(Color.primary.opacity(0.015))
    }

    @ViewBuilder
    private func groupTabView(for tab: GroupFilter) -> some View {
        switch tab {
        case .all:
            GroupChipButton(
                title: "全部",
                isSelected: model.activeGroupFilter == .all
            ) {
                model.selectGroupFilter(.all)
            }

        case .named(let name):
            if case .renaming(let oldName) = model.inlineGroupAction, oldName == name {
                inlineGroupInputPill(placeholder: "分组名称", selectAll: true) {
                    model.renameGroup(from: oldName, to: inlineGroupText)
                    inlineGroupText = ""
                }
            } else {
                GroupChipButton(
                    title: name,
                    isSelected: model.activeGroupFilter == .named(name)
                ) {
                    model.selectGroupFilter(.named(name))
                }
                .contextMenu {
                    Button("重命名分组…") {
                        inlineGroupText = name
                        model.beginRenamingGroup(name)
                    }
                    Button("解散分组", role: .destructive) {
                        model.deleteGroup(name)
                    }
                }
            }

        case .ungrouped:
            GroupChipButton(
                title: "未分组",
                isSelected: model.activeGroupFilter == .ungrouped
            ) {
                model.selectGroupFilter(.ungrouped)
            }
        }
    }

    private func inlineGroupInputPill(
        placeholder: String,
        selectAll: Bool,
        onCommit: @escaping () -> Void
    ) -> some View {
        InlineGroupTextField(
            text: $inlineGroupText,
            placeholder: placeholder,
            selectAllOnFocus: selectAll,
            onCommit: onCommit,
            onCancel: {
                inlineGroupText = ""
                model.cancelInlineGroupAction()
            }
        )
        .frame(width: 138, height: 20)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                .fill(CueTheme.accent(for: colorScheme).opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                .strokeBorder(CueTheme.accent(for: colorScheme).opacity(0.6), lineWidth: 1.0)
        )
    }

    @ViewBuilder
    private var promptListArea: some View {
        let items = model.filteredPrompts
        let showGroupTags = model.activeGroupFilter == .all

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
                                showGroupTag: showGroupTags,
                                availableGroups: model.availableGroups,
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
                                onAssignGroup: { group in
                                    model.assignGroup(group, to: item.id)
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
                    .padding(.horizontal, 8)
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
        VStack(spacing: 10) {
            Text(emptyStateMessage)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)

            let query = model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            HoverPillButton(
                title: emptyStateButtonTitle(query: query),
                fontSize: 13,
                horizontalPadding: 12
            ) {
                model.openNewPromptEditor(prefillTitle: model.searchQuery)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 114)
        .padding(.vertical, 8)
    }

    private var emptyStateMessage: String {
        if model.prompts.isEmpty {
            return "还没有收藏任何 Prompt"
        }
        if !model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "没有找到匹配的 Prompt"
        }
        if case .named(let groupName) = model.activeGroupFilter {
            return "「\(groupName)」分组下还没有 Prompt"
        }
        return "当前分组下没有 Prompt"
    }

    private func emptyStateButtonTitle(query: String) -> String {
        if !query.isEmpty {
            return "新建「\(query)」"
        }
        if case .named(let groupName) = model.activeGroupFilter {
            return "在「\(groupName)」中新建 Prompt"
        }
        return "新建 Prompt"
    }

    private var footerBar: some View {
        HStack(spacing: 8) {
            if let notice = model.notice {
                HStack(spacing: 6) {
                    Circle()
                        .fill(notice.kind == .warning ? Color.orange.opacity(0.85) : Color.secondary)
                        .frame(width: 6.5, height: 6.5)
                    Text(notice.message)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else if model.settings.autoPaste && !model.isAccessibilityTrusted {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.orange.opacity(0.8))
                        .frame(width: 6.5, height: 6.5)
                    Text("未开启辅助功能，点击暂为复制")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    HoverLinkButton(title: "去授权") {
                        model.requestAccessibilityPermission()
                    }
                }
            } else {
                Text(
                    model.groupFilterTabs.count > 1
                        ? "点击或 ↵ 填入  ·  Tab 切分组  ·  ⇧ 仅复制  ·  ⌘E 编辑"
                        : "点击或 ↵ 填入  ·  ⇧ 仅复制  ·  ⌘E 编辑"
                )
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Text(model.settings.hotkey.displayString)
                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .frame(height: 34)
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
    let showGroupTag: Bool
    let availableGroups: [String]
    let isSelected: Bool
    let isHovered: Bool
    let onSelect: () -> Void
    let onCopyOnly: () -> Void
    let onEdit: () -> Void
    let onTogglePin: () -> Void
    let onAssignGroup: (String?) -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if item.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                    }
                    Text(item.title)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if showGroupTag, let group = item.group {
                        Text(group)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(
                                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                    .fill(Color.primary.opacity(0.065))
                            )
                            .lineLimit(1)
                    }
                }

                Text(item.previewLine)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 10)

            if isHovered {
                HStack(spacing: 3) {
                    HoverIconButton(
                        systemName: item.isPinned ? "pin.slash" : "pin",
                        helpText: item.isPinned ? "取消置顶" : "置顶",
                        size: 28,
                        iconSize: 12.5
                    ) {
                        onTogglePin()
                    }
                    HoverIconButton(
                        systemName: "pencil",
                        helpText: "编辑 (⌘E)",
                        size: 28,
                        iconSize: 12.5
                    ) {
                        onEdit()
                    }
                }
            } else if let shortcutIndex {
                Text("⌘\(shortcutIndex)")
                    .font(.system(size: 12, weight: .regular, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 58)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(rowBackground)
        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .onTapGesture {
            onSelect()
        }
        .contextMenu {
            Button("填入到当前输入框") { onSelect() }
            Button("仅复制到剪贴板") { onCopyOnly() }
            Divider()
            Button("编辑…") { onEdit() }
            Button(item.isPinned ? "取消置顶" : "置顶") { onTogglePin() }
            if !availableGroups.isEmpty || item.group != nil {
                Menu("移动到分组") {
                    ForEach(availableGroups, id: \.self) { group in
                        Button {
                            onAssignGroup(group)
                        } label: {
                            if item.group == group {
                                Label(group, systemImage: "checkmark")
                            } else {
                                Text(group)
                            }
                        }
                    }
                    if item.group != nil {
                        Divider()
                        Button("移出分组") {
                            onAssignGroup(nil)
                        }
                    }
                }
            }
            Divider()
            Button("删除", role: .destructive) { onDelete() }
        }
    }

    private var rowBackground: some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(
                isSelected
                    ? Color.primary.opacity(0.08)
                    : (isHovered ? Color.primary.opacity(0.04) : Color.clear)
            )
    }
}
