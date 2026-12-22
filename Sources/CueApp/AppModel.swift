import AppKit
import CueCore
import Foundation
import Observation
import ServiceManagement
import UniformTypeIdentifiers
import os

private let appLogger = Logger(subsystem: "com.cue.promptlauncher", category: "AppModel")

struct EditorDraft: Equatable {
    let draftID: UUID
    let editingID: UUID?
    var title: String
    var content: String
    var group: String?
    var isPinned: Bool
    let openedFromCapture: Bool

    var isNew: Bool { editingID == nil }

    init(
        draftID: UUID = UUID(),
        editingID: UUID?,
        title: String,
        content: String,
        group: String? = nil,
        isPinned: Bool,
        openedFromCapture: Bool = false
    ) {
        self.draftID = draftID
        self.editingID = editingID
        self.title = title
        self.content = content
        self.group = PromptItem.normalizedGroup(group)
        self.isPinned = isPinned
        self.openedFromCapture = openedFromCapture
    }
}

enum InlineGroupAction: Equatable {
    case creating
    case renaming(oldName: String)
}

enum PanelMode: Equatable {
    case picker
    case editor(EditorDraft)
    case settings
}

struct InlineNotice: Equatable {
    enum Kind: Equatable {
        case info
        case warning
    }

    let message: String
    let kind: Kind
}

@Observable
final class AppModel {
    private(set) var prompts: [PromptItem] = []
    private(set) var settings: AppSettings
    var searchQuery: String = "" {
        didSet {
            reconcileSelection()
        }
    }
    var activeGroupFilter: GroupFilter = .all {
        didSet {
            reconcileSelection()
        }
    }
    var inlineGroupAction: InlineGroupAction?
    var isAddingGroupInEditor: Bool = false
    var selectedPromptID: UUID?
    var hoveredPromptID: UUID?
    var mode: PanelMode = .picker {
        didSet {
            syncPanelHeight()
            if case .picker = mode {
                focusSearchToken &+= 1
            }
        }
    }
    var isAccessibilityTrusted: Bool = PasteEngine.isAccessibilityTrusted
    var notice: InlineNotice?
    var failedHotkeyActions: Set<HotkeyAction> = []
    var recordingHotkeyTarget: HotkeyAction?
    /// Monotonically incremented whenever the search box should regain first responder.
    var focusSearchToken: Int = 0
    /// Monotonically incremented whenever the editor title box should regain first responder.
    var focusEditorTitleToken: Int = 0

    let storage: PromptStorage
    let hotkeyManager: HotkeyManager
    let pasteEngine: PasteEngine
    weak var panelController: PanelController?

    private var noticeTask: Task<Void, Never>?
    private var quickCaptureCloseTask: Task<Void, Never>?
    private var accessibilityPollTask: Task<Void, Never>?
    private var isCapturingSelection: Bool = false

    var isRecordingHotkey: Bool {
        recordingHotkeyTarget != nil
    }

    var availableGroups: [String] {
        PromptSearch.availableGroups(savedGroups: settings.groups, items: prompts)
    }

    var hasUngroupedPrompts: Bool {
        prompts.contains { PromptItem.normalizedGroup($0.group) == nil }
    }

    var groupFilterTabs: [GroupFilter] {
        let groups = availableGroups
        var tabs: [GroupFilter] = [.all]
        tabs.append(contentsOf: groups.map { .named($0) })
        if !groups.isEmpty && hasUngroupedPrompts {
            tabs.append(.ungrouped)
        }
        return tabs
    }

    var filteredPrompts: [PromptItem] {
        PromptSearch.filter(prompts, query: searchQuery, groupFilter: activeGroupFilter)
    }

    var selectedPrompt: PromptItem? {
        let list = filteredPrompts
        if let selectedPromptID, let match = list.first(where: { $0.id == selectedPromptID }) {
            return match
        }
        return list.first
    }

    var launchAtLoginEnabled: Bool {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return false }
        return SMAppService.mainApp.status == .enabled
    }

    var canConfigureLaunchAtLogin: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    init(
        storage: PromptStorage = .defaultStorage(),
        hotkeyManager: HotkeyManager = HotkeyManager(),
        pasteEngine: PasteEngine = PasteEngine()
    ) {
        self.storage = storage
        self.hotkeyManager = hotkeyManager
        self.pasteEngine = pasteEngine
        self.settings = storage.loadSettings()

        loadPrompts()
        reconcileSelection()
    }

    func bindPanelController(_ controller: PanelController) {
        self.panelController = controller

        controller.onWillShow = { [weak self] in
            self?.prepareForShow(targetMode: .picker)
        }

        controller.onDidHide = { [weak self] in
            self?.handlePanelDidHide()
        }

        controller.onEscape = { [weak self] in
            self?.handleEscape()
        }

        controller.onLocalKeyDown = { [weak self] event in
            self?.handleLocalKeyDown(event) ?? event
        }

        registerActiveHotkeys()
    }

    func togglePanel() {
        cancelPendingQuickCaptureClose()
        panelController?.toggle()
    }

    func showPanel(in targetMode: PanelMode? = nil) {
        cancelPendingQuickCaptureClose()
        let destination = targetMode ?? .picker

        if panelController?.isVisible == true {
            prepareForShow(targetMode: destination)
        } else {
            panelController?.show { [weak self] in
                self?.prepareForShow(targetMode: destination)
            }
        }
    }

    func hidePanel() {
        cancelPendingQuickCaptureClose()
        panelController?.hide()
    }

    // MARK: - Selection Capture

    func captureSelectedTextAndOpenEditor() {
        guard !isCapturingSelection else { return }
        cancelPendingQuickCaptureClose()
        isCapturingSelection = true

        Task { [weak self] in
            guard let self else { return }
            defer { self.isCapturingSelection = false }

            // If Cue is already open, check for selected text inside Cue first;
            // otherwise hide Cue so the foreground app can respond to Cmd+C cleanly.
            if let panelController = self.panelController, panelController.isVisible {
                if let textView = panelController.panel.firstResponder as? NSTextView {
                    let range = textView.selectedRange()
                    let fullText = textView.string as NSString
                    if range.length > 0, range.location + range.length <= fullText.length {
                        let localSelected = fullText.substring(with: range)
                        if !localSelected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            self.presentQuickCaptureDraft(content: localSelected)
                            return
                        }
                    }
                }

                let previousApp = panelController.previousApplication
                panelController.hide(animated: false)
                if let previousApp, !previousApp.isTerminated {
                    previousApp.activate()
                }
                try? await Task.sleep(for: .milliseconds(60))
            }

            let outcome = await self.pasteEngine.captureSelectedText()
            self.refreshAccessibilityStatus()

            switch outcome {
            case .captured(let text):
                self.presentQuickCaptureDraft(content: text)
            case .noSelection:
                self.presentQuickCaptureDraft(content: "")
                self.showNotice("未检测到选中文字，可直接输入正文", kind: .info)
            case .needsAccessibility:
                self.isAccessibilityTrusted = false
                self.showPanel(in: .settings)
                self.showNotice("划词收藏需要先开启辅助功能权限", kind: .warning)
            }
        }
    }

    private func presentQuickCaptureDraft(content: String) {
        let draft = EditorDraft(
            editingID: nil,
            title: "",
            content: content,
            isPinned: false,
            openedFromCapture: true
        )
        showPanel(in: .editor(draft))
        focusEditorTitleToken &+= 1
    }

    // MARK: - Selection & Execution

    func moveSelection(delta: Int) {
        let list = filteredPrompts
        guard !list.isEmpty else {
            selectedPromptID = nil
            return
        }

        let currentIndex = selectedPromptID.flatMap { id in
            list.firstIndex(where: { $0.id == id })
        } ?? 0

        let nextIndex = (currentIndex + delta + list.count) % list.count
        selectedPromptID = list[nextIndex].id
    }

    func activateSelectedPrompt(copyOnly: Bool = false) {
        guard let prompt = selectedPrompt else { return }
        activatePrompt(prompt, copyOnly: copyOnly)
    }

    func activatePromptAtIndex(_ index: Int, copyOnly: Bool = false) {
        let list = filteredPrompts
        guard list.indices.contains(index) else { return }
        activatePrompt(list[index], copyOnly: copyOnly)
    }

    func activatePrompt(_ prompt: PromptItem, copyOnly: Bool = false) {
        let targetApp = panelController?.previousApplication
        let currentSettings = settings

        recordUsage(for: prompt.id)

        Task { [weak self] in
            guard let self else { return }
            let outcome = await self.pasteEngine.performInsert(
                text: prompt.content,
                targetApp: targetApp,
                forceCopyOnly: copyOnly,
                settings: currentSettings,
                dismissPanel: { [weak self] in
                    await self?.panelController?.hideForPaste()
                }
            )

            switch outcome {
            case .pasted:
                break // Silent success — panel vanishes and text appears in target box.
            case .copiedOnly:
                break
            case .copiedNeedsAccessibility:
                self.isAccessibilityTrusted = false
                appLogger.info("Auto-paste fell back to copy because Accessibility is not granted")
            }
        }
    }

    // MARK: - Group Management

    func selectGroupFilter(_ filter: GroupFilter) {
        inlineGroupAction = nil
        activeGroupFilter = filter
        focusSearchToken &+= 1
    }

    func cycleGroupFilter(delta: Int) {
        let tabs = groupFilterTabs
        guard tabs.count > 1 else { return }
        let currentIndex = tabs.firstIndex(of: activeGroupFilter) ?? 0
        let nextIndex = (currentIndex + delta + tabs.count) % tabs.count
        activeGroupFilter = tabs[nextIndex]
    }

    func beginCreatingGroup() {
        inlineGroupAction = .creating
    }

    func beginRenamingGroup(_ oldName: String) {
        inlineGroupAction = .renaming(oldName: oldName)
    }

    func cancelInlineGroupAction() {
        guard inlineGroupAction != nil else { return }
        inlineGroupAction = nil
        focusSearchToken &+= 1
    }

    @discardableResult
    func createGroup(_ rawName: String, selectAfterCreate: Bool = true) -> String? {
        guard let name = PromptItem.normalizedGroup(rawName) else {
            inlineGroupAction = nil
            focusSearchToken &+= 1
            return nil
        }

        if !availableGroups.contains(name) {
            settings.groups.append(name)
            persistSettings()
        }
        inlineGroupAction = nil
        if selectAfterCreate {
            activeGroupFilter = .named(name)
        }
        focusSearchToken &+= 1
        return name
    }

    func renameGroup(from oldName: String, to rawNewName: String) {
        inlineGroupAction = nil
        guard let newName = PromptItem.normalizedGroup(rawNewName), newName != oldName else {
            focusSearchToken &+= 1
            return
        }

        // Update saved groups list cleanly without duplicates.
        var updatedGroups = availableGroups
        if let idx = updatedGroups.firstIndex(of: oldName) {
            updatedGroups[idx] = newName
        } else {
            updatedGroups.append(newName)
        }
        var seen: Set<String> = []
        settings.groups = updatedGroups.filter { seen.insert($0).inserted }

        var promptsChanged = false
        let now = Date()
        for idx in prompts.indices where PromptItem.normalizedGroup(prompts[idx].group) == oldName {
            prompts[idx].group = newName
            prompts[idx].updatedAt = now
            promptsChanged = true
        }

        if activeGroupFilter == .named(oldName) {
            activeGroupFilter = .named(newName)
        }
        persistSettings()
        if promptsChanged {
            persistPrompts()
        }
        focusSearchToken &+= 1
    }

    func deleteGroup(_ name: String) {
        inlineGroupAction = nil
        settings.groups.removeAll(where: { $0 == name })

        var promptsChanged = false
        let now = Date()
        for idx in prompts.indices where PromptItem.normalizedGroup(prompts[idx].group) == name {
            prompts[idx].group = nil
            prompts[idx].updatedAt = now
            promptsChanged = true
        }

        if activeGroupFilter == .named(name) {
            activeGroupFilter = .all
        }
        persistSettings()
        if promptsChanged {
            persistPrompts()
        }
        reconcileSelection()
        focusSearchToken &+= 1
    }

    func assignGroup(_ group: String?, to promptID: UUID) {
        guard let index = prompts.firstIndex(where: { $0.id == promptID }) else { return }
        let normalized = PromptItem.normalizedGroup(group)
        prompts[index].group = normalized
        prompts[index].updatedAt = Date()

        if let normalized, !settings.groups.contains(normalized) {
            settings.groups.append(normalized)
            persistSettings()
        }
        persistPrompts()
        reconcileGroupFilterValidity()
        reconcileSelection()
    }

    // MARK: - CRUD

    func openNewPromptEditor(prefillTitle: String? = nil, prefillContent: String = "") {
        let initialTitle = prefillTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let initialGroup: String? = if case .named(let groupName) = activeGroupFilter {
            groupName
        } else {
            nil
        }
        inlineGroupAction = nil
        mode = .editor(
            EditorDraft(
                editingID: nil,
                title: initialTitle,
                content: prefillContent,
                group: initialGroup,
                isPinned: false
            )
        )
        focusEditorTitleToken &+= 1
    }

    func openEditor(for prompt: PromptItem) {
        inlineGroupAction = nil
        mode = .editor(
            EditorDraft(
                editingID: prompt.id,
                title: prompt.title,
                content: prompt.content,
                group: prompt.group,
                isPinned: prompt.isPinned
            )
        )
        focusEditorTitleToken &+= 1
    }

    func openSettings() {
        inlineGroupAction = nil
        refreshAccessibilityStatus()
        mode = .settings
    }

    func returnToPicker() {
        cancelPendingQuickCaptureClose()
        stopHotkeyRecordingIfNeeded()
        mode = .picker
    }

    @discardableResult
    func saveDraft(_ draft: EditorDraft) -> Bool {
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let content = draft.content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            showNotice("请输入标题", kind: .warning)
            return false
        }
        guard !content.isEmpty else {
            showNotice("请输入 Prompt 正文", kind: .warning)
            return false
        }

        let normalizedGroup = PromptItem.normalizedGroup(draft.group)
        if let normalizedGroup, !settings.groups.contains(normalizedGroup) {
            settings.groups.append(normalizedGroup)
            persistSettings()
        }

        let now = Date()
        if let editingID = draft.editingID,
           let index = prompts.firstIndex(where: { $0.id == editingID }) {
            prompts[index].title = title
            prompts[index].content = draft.content
            prompts[index].group = normalizedGroup
            prompts[index].isPinned = draft.isPinned
            prompts[index].updatedAt = now
            selectedPromptID = editingID
        } else {
            let newItem = PromptItem(
                title: title,
                content: draft.content,
                group: normalizedGroup,
                isPinned: draft.isPinned,
                createdAt: now,
                updatedAt: now
            )
            prompts.insert(newItem, at: 0)
            selectedPromptID = newItem.id
        }

        persistPrompts()
        reconcileGroupFilterValidity()

        if !draft.openedFromCapture {
            if case .named(let activeName) = activeGroupFilter, activeName != normalizedGroup {
                activeGroupFilter = normalizedGroup.map { .named($0) } ?? .all
            }
            mode = .picker
        } else {
            cancelPendingQuickCaptureClose()
            quickCaptureCloseTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(450))
                guard !Task.isCancelled, let self else { return }
                self.panelController?.hide()
            }
        }
        return true
    }

    func togglePin(for id: UUID) {
        guard let index = prompts.firstIndex(where: { $0.id == id }) else { return }
        prompts[index].isPinned.toggle()
        prompts[index].updatedAt = Date()
        persistPrompts()
    }

    func deletePrompt(id: UUID) {
        prompts.removeAll(where: { $0.id == id })
        persistPrompts()
        reconcileGroupFilterValidity()
        reconcileSelection()
        if case .editor(let draft) = mode, draft.editingID == id {
            mode = .picker
        } else {
            syncPanelHeight()
        }
    }

    // MARK: - Settings & Permissions

    func updateHotkey(_ spec: HotkeySpec, for action: HotkeyAction) {
        if action == .togglePanel, spec == settings.captureHotkey {
            stopHotkeyRecordingIfNeeded()
            showNotice("呼出快捷键与划词收藏快捷键不能相同", kind: .warning)
            return
        }
        if action == .captureSelection, spec == settings.hotkey {
            stopHotkeyRecordingIfNeeded()
            showNotice("划词收藏快捷键与呼出快捷键不能相同", kind: .warning)
            return
        }

        recordingHotkeyTarget = nil
        switch action {
        case .togglePanel:
            settings.hotkey = spec
        case .captureSelection:
            settings.captureHotkey = spec
        }
        persistSettings()
        registerActiveHotkeys()
    }

    func beginHotkeyRecording(for action: HotkeyAction) {
        recordingHotkeyTarget = action
        hotkeyManager.suspendAll()
    }

    func stopHotkeyRecordingIfNeeded() {
        guard recordingHotkeyTarget != nil else { return }
        recordingHotkeyTarget = nil
        failedHotkeyActions = hotkeyManager.resumeAll()
    }

    func setAutoPaste(_ enabled: Bool) {
        settings.autoPaste = enabled
        persistSettings()
        if enabled {
            refreshAccessibilityStatus()
        }
    }

    func setRestoreClipboard(_ enabled: Bool) {
        settings.restoreClipboard = enabled
        persistSettings()
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        guard canConfigureLaunchAtLogin else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            appLogger.error("Failed to update Launch at Login: \(error.localizedDescription, privacy: .public)")
            showNotice("设置开机自启失败", kind: .warning)
        }
    }

    func refreshAccessibilityStatus() {
        isAccessibilityTrusted = PasteEngine.isAccessibilityTrusted
        if isAccessibilityTrusted {
            accessibilityPollTask?.cancel()
            accessibilityPollTask = nil
        }
    }

    func requestAccessibilityPermission() {
        PasteEngine.requestAccessibilityPermission(openSettings: true)
        startAccessibilityPolling()
    }

    func relaunchApplication() {
        let appURL = Bundle.main.bundleURL
        guard appURL.pathExtension == "app" else { return }

        let pid = ProcessInfo.processInfo.processIdentifier
        hotkeyManager.unregisterAll()

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c",
            "for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do kill -0 \(pid) 2>/dev/null || break; sleep 0.05; done; /usr/bin/open \"$1\"",
            "_",
            appURL.path
        ]

        do {
            try process.run()
            NSApp.terminate(nil)
        } catch {
            appLogger.error("Failed to relaunch app: \(error.localizedDescription, privacy: .public)")
            registerActiveHotkeys()
            showNotice("重启失败，请手动退出并重新打开 Cue", kind: .warning)
        }
    }

    private func startAccessibilityPolling() {
        accessibilityPollTask?.cancel()
        accessibilityPollTask = Task { [weak self] in
            for _ in 0..<60 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                if PasteEngine.isAccessibilityTrusted {
                    self.isAccessibilityTrusted = true
                    self.accessibilityPollTask = nil
                    return
                }
            }
            self?.accessibilityPollTask = nil
        }
    }

    func exportPrompts() {
        guard let panelController else { return }
        panelController.isPresentingSystemModal = true
        defer { panelController.isPresentingSystemModal = false }

        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.json]
        savePanel.nameFieldStringValue = "cue-prompts.json"
        savePanel.canCreateDirectories = true

        guard savePanel.runModal() == .OK, let url = savePanel.url else { return }
        do {
            let data = try storage.exportPromptsData(prompts)
            try data.write(to: url, options: .atomic)
            showNotice("已导出 \(prompts.count) 条 Prompt", kind: .info)
        } catch {
            showNotice("导出失败：\(error.localizedDescription)", kind: .warning)
        }
    }

    func importPrompts() {
        guard let panelController else { return }
        panelController.isPresentingSystemModal = true
        defer { panelController.isPresentingSystemModal = false }

        let openPanel = NSOpenPanel()
        openPanel.allowedContentTypes = [.json]
        openPanel.allowsMultipleSelection = false
        openPanel.canChooseDirectories = false

        guard openPanel.runModal() == .OK, let url = openPanel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let imported = try storage.decodeImportedPrompts(from: data)
            let existingIDs = Set(prompts.map(\.id))
            var addedCount = 0

            for item in imported {
                if !existingIDs.contains(item.id) {
                    prompts.append(item)
                    addedCount += 1
                }
            }
            persistPrompts()
            reconcileSelection()
            showNotice("已导入 \(addedCount) 条新 Prompt", kind: .info)
        } catch {
            showNotice("导入失败：\(error.localizedDescription)", kind: .warning)
        }
    }

    // MARK: - Panel Coordination & Height Calculation

    func syncPanelHeight() {
        guard let panelController else { return }
        let targetHeight: CGFloat
        switch mode {
        case .picker:
            let count = filteredPrompts.count
            let headerAndFooter: CGFloat = 60 + 38 + 34 + 14
            let rowHeight: CGFloat = 60
            let listHeight: CGFloat = count == 0 ? 114 : min(CGFloat(count) * rowHeight, 5.8 * rowHeight)
            targetHeight = headerAndFooter + listHeight
        case .editor:
            targetHeight = 452
        case .settings:
            targetHeight = isAccessibilityTrusted ? 430 : 454
        }
        panelController.updateHeight(targetHeight)
    }

    func handleEscape() {
        if isRecordingHotkey {
            stopHotkeyRecordingIfNeeded()
            return
        }
        if inlineGroupAction != nil {
            cancelInlineGroupAction()
            return
        }
        if isAddingGroupInEditor {
            isAddingGroupInEditor = false
            focusEditorTitleToken &+= 1
            return
        }
        switch mode {
        case .picker:
            hidePanel()
        case .editor(let draft):
            if draft.openedFromCapture {
                hidePanel()
            } else {
                returnToPicker()
            }
        case .settings:
            returnToPicker()
        }
    }

    private func prepareForShow(targetMode: PanelMode) {
        cancelPendingQuickCaptureClose()
        refreshAccessibilityStatus()
        hoveredPromptID = nil
        inlineGroupAction = nil
        isAddingGroupInEditor = false
        if case .picker = targetMode {
            searchQuery = ""
            activeGroupFilter = .all
        }
        mode = targetMode
        reconcileSelection()
        syncPanelHeight()
        switch targetMode {
        case .picker:
            focusSearchToken &+= 1
        case .editor:
            focusEditorTitleToken &+= 1
        case .settings:
            break
        }
    }

    private func handlePanelDidHide() {
        cancelPendingQuickCaptureClose()
        stopHotkeyRecordingIfNeeded()
        inlineGroupAction = nil
        isAddingGroupInEditor = false
        hoveredPromptID = nil
        if mode != .picker {
            mode = .picker
        }
    }

    private func cancelPendingQuickCaptureClose() {
        quickCaptureCloseTask?.cancel()
        quickCaptureCloseTask = nil
    }

    private func handleLocalKeyDown(_ event: NSEvent) -> NSEvent? {
        // 1. Hotkey recording mode captures any key combo with at least one modifier.
        if let target = recordingHotkeyTarget {
            if event.keyCode == 53 { // Escape cancels recording
                stopHotkeyRecordingIfNeeded()
                return nil
            }
            let modifiers = hotkeyModifiers(from: event.modifierFlags)
            guard !modifiers.isEmpty else { return nil }
            // Ignore standalone modifier keycodes.
            let modifierOnlyKeyCodes: Set<UInt16> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]
            guard !modifierOnlyKeyCodes.contains(event.keyCode) else { return nil }

            updateHotkey(HotkeySpec(keyCode: UInt32(event.keyCode), modifiers: modifiers), for: target)
            return nil
        }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        // 2. Escape always navigates back or dismisses (unless IME is composing).
        if event.keyCode == 53 {
            if let textView = panelController?.panel.firstResponder as? NSTextView,
               textView.hasMarkedText() {
                return event
            }
            handleEscape()
            return nil
        }

        // 3. Picker shortcuts (skip while inline group creation/renaming is active)
        if case .picker = mode, inlineGroupAction == nil {
            // Cmd+N -> New prompt
            if flags == .command, event.charactersIgnoringModifiers?.lowercased() == "n" {
                openNewPromptEditor(prefillTitle: searchQuery)
                return nil
            }
            // Cmd+, -> Settings
            if flags == .command, event.charactersIgnoringModifiers == "," {
                openSettings()
                return nil
            }
            // Cmd+E -> Edit selected prompt
            if flags == .command, event.charactersIgnoringModifiers?.lowercased() == "e" {
                if let prompt = selectedPrompt {
                    openEditor(for: prompt)
                }
                return nil
            }
            // Cmd+1 ... Cmd+9 (or Cmd+Shift+1 ... 9 for copy only)
            if flags == .command || flags == [.command, .shift],
               let chars = event.charactersIgnoringModifiers,
               let digit = Int(chars),
               (1...9).contains(digit) {
                let copyOnly = flags.contains(.shift)
                activatePromptAtIndex(digit - 1, copyOnly: copyOnly)
                return nil
            }
        }

        return event
    }

    private func hotkeyModifiers(from flags: NSEvent.ModifierFlags) -> HotkeyModifiers {
        var result: HotkeyModifiers = []
        if flags.contains(.command) { result.insert(.command) }
        if flags.contains(.option)  { result.insert(.option) }
        if flags.contains(.control) { result.insert(.control) }
        if flags.contains(.shift)   { result.insert(.shift) }
        return result
    }

    private func registerActiveHotkeys() {
        var failed: Set<HotkeyAction> = []

        if !hotkeyManager.register(settings.hotkey, for: .togglePanel, handler: { [weak self] in
            self?.togglePanel()
        }) {
            failed.insert(.togglePanel)
        }

        if !hotkeyManager.register(settings.captureHotkey, for: .captureSelection, handler: { [weak self] in
            self?.captureSelectedTextAndOpenEditor()
        }) {
            failed.insert(.captureSelection)
        }

        failedHotkeyActions = failed
    }

    private func loadPrompts() {
        do {
            prompts = try storage.loadPrompts()
        } catch {
            appLogger.error("Failed to load prompts: \(error.localizedDescription, privacy: .public)")
            prompts = PromptItem.starterPrompts()
        }
    }

    private func persistPrompts() {
        do {
            try storage.savePrompts(prompts)
        } catch {
            appLogger.error("Failed to save prompts: \(error.localizedDescription, privacy: .public)")
            showNotice("保存失败：\(error.localizedDescription)", kind: .warning)
        }
    }

    private func persistSettings() {
        do {
            try storage.saveSettings(settings)
        } catch {
            appLogger.error("Failed to save settings: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func recordUsage(for id: UUID) {
        guard let index = prompts.firstIndex(where: { $0.id == id }) else { return }
        prompts[index].useCount += 1
        prompts[index].lastUsedAt = Date()
        persistPrompts()
    }

    private func reconcileGroupFilterValidity() {
        switch activeGroupFilter {
        case .all:
            break
        case .named(let name):
            if !availableGroups.contains(name) {
                activeGroupFilter = .all
            }
        case .ungrouped:
            if availableGroups.isEmpty || !hasUngroupedPrompts {
                activeGroupFilter = .all
            }
        }
    }

    private func reconcileSelection() {
        let list = filteredPrompts
        if let selectedPromptID, list.contains(where: { $0.id == selectedPromptID }) {
            syncPanelHeight()
            return
        }
        selectedPromptID = list.first?.id
        syncPanelHeight()
    }

    private func showNotice(_ message: String, kind: InlineNotice.Kind) {
        noticeTask?.cancel()
        notice = InlineNotice(message: message, kind: kind)
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }
}
