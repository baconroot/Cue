import CueCore
import SwiftUI

struct PromptEditorView: View {
    @Bindable var model: AppModel
    @State private var draft: EditorDraft
    @FocusState private var titleFocused: Bool

    init(model: AppModel, initialDraft: EditorDraft) {
        self.model = model
        self._draft = State(initialValue: initialDraft)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider

            VStack(alignment: .leading, spacing: 10) {
                TextField("标题，例如：代码审查", text: $draft.title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.045))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                    )
                    .focused($titleFocused)

                PromptContentEditor(
                    text: $draft.content,
                    placeholder: "输入 Prompt 正文…\n支持使用 {{clipboard}} 自动插入当前剪贴板内容",
                    onCommitShortcut: save
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                )

                Text("提示：正文里写 {{clipboard}} 会在填入时自动替换为当前剪贴板文本")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .padding(14)

            hairlineDivider
            bottomBar
        }
        .onAppear {
            DispatchQueue.main.async {
                titleFocused = true
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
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

            Text(draft.isNew ? "新建 Prompt" : "编辑 Prompt")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)

            Spacer()

            HStack(spacing: 4) {
                Button {
                    draft.isPinned.toggle()
                } label: {
                    Image(systemName: draft.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 12))
                        .foregroundStyle(draft.isPinned ? .primary : .secondary)
                        .frame(width: 26, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(draft.isPinned ? Color.primary.opacity(0.09) : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .help(draft.isPinned ? "取消置顶" : "置顶显示")

                if let editingID = draft.editingID {
                    Button {
                        model.deletePrompt(id: editingID)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain)
                    .help("删除这条 Prompt")
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
    }

    private var bottomBar: some View {
        HStack {
            if let notice = model.notice {
                Text(notice.message)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.orange)
            } else {
                Text("Esc 取消")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
            }

            Spacer()

            Button(action: save) {
                HStack(spacing: 6) {
                    Text("保存")
                        .font(.system(size: 12.5, weight: .medium))
                    Text("⌘↵")
                        .font(.system(size: 10.5, design: .monospaced))
                        .opacity(0.75)
                }
                .foregroundStyle(Color(nsColor: .controlBackgroundColor))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(canSave ? 0.88 : 0.28))
                )
            }
            .buttonStyle(.plain)
            .disabled(!canSave)
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(Color.primary.opacity(0.02))
    }

    private var canSave: Bool {
        !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !draft.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func save() {
        _ = model.saveDraft(draft)
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 0.75)
    }
}
