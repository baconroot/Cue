import CueCore
import Foundation
import Testing

struct CueCoreTests {
    @Test func `empty query puts pinned prompts first then orders by usage`() {
        let now = Date()
        let unpinnedHighUse = PromptItem(title: "高频未置顶", content: "A", isPinned: false, useCount: 10, updatedAt: now)
        let pinnedLowUse = PromptItem(title: "置顶项", content: "B", isPinned: true, useCount: 1, updatedAt: now.addingTimeInterval(-60))
        let unpinnedLowUse = PromptItem(title: "低频未置顶", content: "C", isPinned: false, useCount: 1, updatedAt: now)

        let result = PromptSearch.filter([unpinnedLowUse, unpinnedHighUse, pinnedLowUse], query: "   ")
        #expect(result.map(\.title) == ["置顶项", "高频未置顶", "低频未置顶"])
    }

    @Test func `search ranks title prefix above content match and supports fuzzy initials`() {
        let exact = PromptItem(title: "Code Review", content: "Inspect diff")
        let contentOnly = PromptItem(title: "General", content: "Please run a code review carefully")
        let other = PromptItem(title: "Translate", content: "To English")

        let direct = PromptSearch.filter([contentOnly, other, exact], query: "code")
        #expect(direct.map(\.title) == ["Code Review", "General"])

        let fuzzy = PromptSearch.filter([contentOnly, other, exact], query: "cr")
        #expect(fuzzy.first?.title == "Code Review")
    }

    @Test func `preview line collapses multiline whitespace`() {
        let item = PromptItem(title: "多行", content: "第一行\n\n   第二行\t第三段  ")
        #expect(item.previewLine == "第一行 第二行 第三段")
    }

    @Test func `storage seeds starters on first load and roundtrips prompts and settings`() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CueTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = PromptStorage(directoryURL: tempDir)
        let seeded = try storage.loadPrompts()
        #expect(!seeded.isEmpty)
        #expect(FileManager.default.fileExists(atPath: storage.promptsURL.path))

        let fixedDate = Date(timeIntervalSince1970: 1_735_000_000)
        let custom = [
            PromptItem(
                title: "自定义",
                content: "正文内容",
                isPinned: true,
                useCount: 3,
                createdAt: fixedDate,
                updatedAt: fixedDate
            )
        ]
        try storage.savePrompts(custom)
        let loaded = try storage.loadPrompts()
        #expect(loaded == custom)

        var settings = storage.loadSettings()
        #expect(settings.hotkey == .optionSpace)
        #expect(settings.captureHotkey == .optionShiftC)
        settings.hotkey = .commandShiftP
        settings.captureHotkey = .optionShiftS
        settings.restoreClipboard = false
        try storage.saveSettings(settings)
        #expect(storage.loadSettings() == settings)
    }

    @Test func `legacy settings JSON without captureHotkey decodes with default`() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CueLegacySettingsTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let storage = PromptStorage(directoryURL: tempDir)
        let legacyJSON = """
        {
          "autoPaste": false,
          "hotkey": { "keyCode": 35, "modifiers": 9 },
          "restoreClipboard": false,
          "restoreDelayMs": 500
        }
        """
        try Data(legacyJSON.utf8).write(to: storage.settingsURL)

        let loaded = storage.loadSettings()
        #expect(loaded.hotkey == .commandShiftP)
        #expect(loaded.captureHotkey == .optionShiftC)
        #expect(loaded.autoPaste == false)
        #expect(loaded.restoreClipboard == false)
        #expect(loaded.restoreDelayMs == 500)
        #expect(loaded.groups.isEmpty)
    }

    @Test func `group filter scopes prompts and search matches group names`() {
        let dev = PromptItem(title: "代码审查", content: "找 bug", group: "开发")
        let write = PromptItem(title: "润色", content: "改写文字", group: "写作")
        let plain = PromptItem(title: "随手记", content: "其他内容", group: nil)
        let all = [dev, write, plain]

        #expect(PromptSearch.filter(all, query: "", groupFilter: .named("开发")).map(\.title) == ["代码审查"])
        #expect(PromptSearch.filter(all, query: "", groupFilter: .ungrouped).map(\.title) == ["随手记"])
        #expect(PromptSearch.filter(all, query: "写作", groupFilter: .all).map(\.title) == ["润色"])

        let mergedGroups = PromptSearch.availableGroups(savedGroups: ["常用", "开发"], items: all)
        #expect(mergedGroups == ["常用", "开发", "写作"])
    }

    @Test func `legacy prompts JSON without group field decodes cleanly`() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CueLegacyPromptsTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let storage = PromptStorage(directoryURL: tempDir)
        let legacyJSON = """
        [
          {
            "id": "11111111-1111-1111-1111-111111111111",
            "title": "旧版条目",
            "content": "没有 group 字段",
            "isPinned": false,
            "useCount": 2,
            "createdAt": "2025-01-01T00:00:00Z",
            "updatedAt": "2025-01-01T00:00:00Z"
          }
        ]
        """
        try Data(legacyJSON.utf8).write(to: storage.promptsURL)

        let loaded = try storage.loadPrompts()
        let first = try #require(loaded.first)
        #expect(first.title == "旧版条目")
        #expect(first.group == nil)
    }

    @Test func `storage imports simplified JSON format`() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CueImportTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = PromptStorage(directoryURL: tempDir)
        let json = """
        [{"title": "测试条目", "content": "具体内容", "group": "开发", "isPinned": true}]
        """
        let imported = try storage.decodeImportedPrompts(from: Data(json.utf8))
        let first = try #require(imported.first)
        #expect(first.title == "测试条目")
        #expect(first.content == "具体内容")
        #expect(first.group == "开发")
        #expect(first.isPinned == true)
    }

    @Test(arguments: [
        (HotkeySpec.optionSpace, "⌥ Space"),
        (HotkeySpec.commandShiftP, "⇧⌘P"),
        (HotkeySpec.controlOptionP, "⌃⌥P"),
        (HotkeySpec.optionP, "⌥P"),
        (HotkeySpec.optionShiftC, "⌥⇧C"),
        (HotkeySpec.optionShiftS, "⌥⇧S"),
        (HotkeySpec.controlOptionC, "⌃⌥C"),
        (HotkeySpec.optionC, "⌥C")
    ])
    func `hotkey display formatting matches macOS conventions`(spec: HotkeySpec, expected: String) {
        #expect(spec.displayString == expected)
    }
}
