import AppKit
import CueCore
import Foundation
import Observation
import ServiceManagement
import UniformTypeIdentifiers
import os

private let appLogger = Logger(subsystem: "com.cue.promptlauncher", category: "AppModel")

struct EditorDraft: Equatable {
    let editingID: UUID?
    var title: String
    var content: String
    var isPinned: Bool

    var isNew: Bool { editingID == nil }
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
    var hotkeyRegistrationFailed: Bool = false
    var isRecordingHotkey: Bool = false
    /// Monotonically incremented whenever the search box should regain first responder.
    var focusSearchToken: Int = 0

    let storage: PromptStorage
    let hotkeyManager: HotkeyManager
    let pasteEngine: PasteEngine
    weak var panelController: PanelController?

    private var noticeTask: Task<Void, Never>?

    var filteredPrompts: [PromptItem] {
        PromptSearch.filter(prompts, query: searchQuery)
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
            self?.prepareForShow()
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

        registerActiveHotkey()
    }

    func togglePanel() {
        panelController?.toggle()
    }

    func showPanel(in targetMode: PanelMode? = nil) {
        if let targetMode {
            mode = targetMode
        }
        if panelController?.isVisible == true {
            syncPanelHeight()
        } else {
            panelController?.show()
            if let targetMode {
                mode = targetMode
            }
        }
    }

    func hidePanel() {
        panelController?.hide()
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
        let clipboardBefore = pasteEngine.currentClipboardText()
        let resolvedText = prompt.resolvedContent(clipboardText: clipboardBefore)
        let targetApp = panelController?.previousApplication
        let currentSettings = settings

        recordUsage(for: prompt.id)

        Task { [weak self] in
            guard let self else { return }
            let outcome = await self.pasteEngine.performInsert(
                text: resolvedText,
                targetApp: targetApp,
                forceCopyOnly: copyOnly,
                settings: currentSettings,
                dismissPanel: { [weak self] in
                    self?.panelController?.hide()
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

    // MARK: - CRUD

    func openNewPromptEditor(prefillTitle: String? = nil) {
        let initialTitle = prefillTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        mode = .editor(EditorDraft(editingID: nil, title: initialTitle, content: "", isPinned: false))
    }

    func openEditor(for prompt: PromptItem) {
        mode = .editor(
            EditorDraft(
                editingID: prompt.id,
                title: prompt.title,
                content: prompt.content,
                isPinned: prompt.isPinned
            )
        )
    }

    func openSettings() {
        refreshAccessibilityStatus()
        mode = .settings
    }

    func returnToPicker() {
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

        let now = Date()
        if let editingID = draft.editingID,
           let index = prompts.firstIndex(where: { $0.id == editingID }) {
            prompts[index].title = title
            prompts[index].content = draft.content
            prompts[index].isPinned = draft.isPinned
            prompts[index].updatedAt = now
            selectedPromptID = editingID
        } else {
            let newItem = PromptItem(
                title: title,
                content: draft.content,
                isPinned: draft.isPinned,
                createdAt: now,
                updatedAt: now
            )
            prompts.insert(newItem, at: 0)
            selectedPromptID = newItem.id
        }

        persistPrompts()
        mode = .picker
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
        reconcileSelection()
        if case .editor(let draft) = mode, draft.editingID == id {
            mode = .picker
        } else {
            syncPanelHeight()
        }
    }

    // MARK: - Settings & Permissions

    func updateHotkey(_ spec: HotkeySpec) {
        isRecordingHotkey = false
        settings.hotkey = spec
        persistSettings()
        registerActiveHotkey()
    }

    func beginHotkeyRecording() {
        isRecordingHotkey = true
        hotkeyManager.suspend()
    }

    func stopHotkeyRecordingIfNeeded() {
        guard isRecordingHotkey else { return }
        isRecordingHotkey = false
        _ = hotkeyManager.resume()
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
    }

    func requestAccessibilityPermission() {
        PasteEngine.requestAccessibilityPermission(openSettings: true)
    }

    func revealDataDirectory() {
        NSWorkspace.shared.activateFileViewerSelecting([storage.promptsURL])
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
            let headerAndFooter: CGFloat = 50 + 32 + 12
            let rowHeight: CGFloat = 52
            let listHeight: CGFloat = count == 0 ? 96 : min(CGFloat(count) * rowHeight, 6.2 * rowHeight)
            targetHeight = headerAndFooter + listHeight
        case .editor:
            targetHeight = 388
        case .settings:
            targetHeight = 372
        }
        panelController.updateHeight(targetHeight)
    }

    private func prepareForShow() {
        refreshAccessibilityStatus()
        searchQuery = ""
        mode = .picker
        hoveredPromptID = nil
        reconcileSelection()
        syncPanelHeight()
        focusSearchToken &+= 1
    }

    private func handlePanelDidHide() {
        stopHotkeyRecordingIfNeeded()
        hoveredPromptID = nil
        if mode != .picker {
            mode = .picker
        }
    }

    private func handleEscape() {
        if isRecordingHotkey {
            stopHotkeyRecordingIfNeeded()
            return
        }
        switch mode {
        case .picker:
            hidePanel()
        case .editor, .settings:
            returnToPicker()
        }
    }

    private func handleLocalKeyDown(_ event: NSEvent) -> NSEvent? {
        // 1. Hotkey recording mode captures any key combo with at least one modifier.
        if isRecordingHotkey {
            if event.keyCode == 53 { // Escape cancels recording
                stopHotkeyRecordingIfNeeded()
                return nil
            }
            let modifiers = hotkeyModifiers(from: event.modifierFlags)
            guard !modifiers.isEmpty else { return nil }
            // Ignore standalone modifier keycodes.
            let modifierOnlyKeyCodes: Set<UInt16> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]
            guard !modifierOnlyKeyCodes.contains(event.keyCode) else { return nil }

            updateHotkey(HotkeySpec(keyCode: UInt32(event.keyCode), modifiers: modifiers))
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

        // 3. Picker shortcuts
        if case .picker = mode {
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

    private func registerActiveHotkey() {
        let ok = hotkeyManager.register(settings.hotkey) { [weak self] in
            self?.togglePanel()
        }
        hotkeyRegistrationFailed = !ok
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
