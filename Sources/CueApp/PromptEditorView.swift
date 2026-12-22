import CueCore
import SwiftUI

struct PromptEditorView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var draft: EditorDraft
    @State private var titleFocusToken: Int = 1
    @State private var contentFocusToken: Int = 0
    @State private var savedConfirmation: Bool = false
    @State private var saveButtonHovering: Bool = false
    @State private var newGroupText: String = ""

    init(model: AppModel, initialDraft: EditorDraft) {
        self.model = model
        self._draft = State(initialValue: initialDraft)
    }

    private var editorGroupOptions: [String] {
        var list = model.availableGroups
        if let current = PromptItem.normalizedGroup(draft.group), !list.contains(current) {
            list.append(current)
        }
        return list
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider

            VStack(alignment: .leading, spacing: 11) {
                TitleTextField(
                    text: $draft.title,
                    placeholder: titlePlaceholder,
                    focusToken: titleFocusToken,
                    onSubmit: { commandPressed in
                        handleTitleSubmit(commandPressed: commandPressed)
                    },
                    onTab: {
                        contentFocusToken &+= 1
                    },
                    onCancel: {
                        model.handleEscape()
                    }
                )
                .frame(height: 24)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                )

                groupSelectorRow

                PromptContentEditor(
                    text: $draft.content,
                    placeholder: "输入 Prompt 正文…",
                    focusToken: contentFocusToken,
                    onCommitShortcut: save
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                )

                if let helperCaption {
                    Text(helperCaption)
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(16)

            hairlineDivider
            bottomBar
        }
        .onChange(of: model.focusEditorTitleToken) { _, _ in
            titleFocusToken &+= 1
        }
    }

    private var groupSelectorRow: some View {
        HStack(spacing: 8) {
            Text("分组")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    GroupChipButton(
                        title: "不分组",
                        isSelected: draft.group == nil
                    ) {
                        draft.group = nil
                    }

                    ForEach(editorGroupOptions, id: \.self) { group in
                        GroupChipButton(
                            title: group,
                            isSelected: draft.group == group
                        ) {
                            draft.group = (draft.group == group) ? nil : group
                        }
                    }

                    if model.isAddingGroupInEditor {
                        InlineGroupTextField(
                            text: $newGroupText,
                            placeholder: "输入分组名",
                            onCommit: {
                                if let created = PromptItem.normalizedGroup(newGroupText) {
                                    draft.group = created
                                }
                                newGroupText = ""
                                model.isAddingGroupInEditor = false
                            },
                            onCancel: {
                                newGroupText = ""
                                model.isAddingGroupInEditor = false
                            }
                        )
                        .frame(width: 108, height: 20)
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
                    } else {
                        GroupChipButton(
                            title: "+ 新分组",
                            isSelected: false,
                            isSubtle: true
                        ) {
                            newGroupText = ""
                            model.isAddingGroupInEditor = true
                        }
                    }
                }
            }
        }
        .frame(height: 30)
    }

    private var titlePlaceholder: String {
        if draft.openedFromCapture && !draft.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "起个标题，回车即可存入 Cue"
        }
        return "标题，例如：代码审查"
    }

    private var helperCaption: String? {
        if draft.openedFromCapture && !draft.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "已填入选中文字，写完标题按 ↵ 即可保存，也可按 Tab 修改正文"
        }
        return nil
    }

    private var headerTitle: String {
        if !draft.isNew {
            return "编辑 Prompt"
        }
        return draft.openedFromCapture ? "收藏选中内容" : "新建 Prompt"
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            HoverBackButton(title: draft.openedFromCapture ? "列表" : "返回") {
                model.returnToPicker()
            }

            Spacer()

            Text(headerTitle)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.primary)

            Spacer()

            HStack(spacing: 4) {
                HoverIconButton(
                    systemName: draft.isPinned ? "pin.fill" : "pin",
                    helpText: draft.isPinned ? "取消置顶" : "置顶显示",
                    isActive: draft.isPinned
                ) {
                    draft.isPinned.toggle()
                }

                if let editingID = draft.editingID {
                    HoverIconButton(
                        systemName: "trash",
                        helpText: "删除这条 Prompt",
                        isDestructive: true
                    ) {
                        model.deletePrompt(id: editingID)
                    }
                }
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 12)
        .frame(height: 48)
    }

    private var bottomBar: some View {
        HStack {
            if savedConfirmation {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.green)
                    Text("已存入 Cue")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            } else if let notice = model.notice {
                Text(notice.message)
                    .font(.system(size: 12.5))
                    .foregroundStyle(notice.kind == .warning ? .orange : .secondary)
            } else {
                Text(draft.openedFromCapture ? "↵ 保存  ·  Esc 关闭" : "Esc 取消")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.tertiary)
            }

            Spacer()

            Button(action: save) {
                let enabled = canSave && !savedConfirmation
                HStack(spacing: 6) {
                    Text(savedConfirmation ? "已保存" : "保存")
                        .font(.system(size: 13.5, weight: .medium))
                    if !savedConfirmation {
                        Text(draft.openedFromCapture && canSave ? "↵" : "⌘↵")
                            .font(.system(size: 11.5, design: .monospaced))
                            .opacity(0.82)
                    }
                }
                .foregroundStyle(enabled ? Color.white : Color.primary.opacity(0.4))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            enabled
                                ? (saveButtonHovering ? CueTheme.accentHover(for: colorScheme) : CueTheme.accent(for: colorScheme))
                                : Color.primary.opacity(0.12)
                        )
                )
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!canSave || savedConfirmation)
            .onHover { saveButtonHovering = $0 }
            .animation(.easeOut(duration: 0.11), value: saveButtonHovering)
        }
        .padding(.horizontal, 16)
        .frame(height: 50)
        .background(Color.primary.opacity(0.02))
    }

    private var canSave: Bool {
        !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !draft.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func handleTitleSubmit(commandPressed: Bool) {
        guard !savedConfirmation else { return }
        if commandPressed || canSave {
            save()
            return
        }
        let hasTitle = !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hasTitle {
            contentFocusToken &+= 1
        } else {
            save()
        }
    }

    private func save() {
        guard !savedConfirmation else { return }
        if model.saveDraft(draft), draft.openedFromCapture {
            savedConfirmation = true
        }
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 0.75)
    }
}
