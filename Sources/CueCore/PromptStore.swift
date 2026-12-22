import Foundation

public enum PromptStorageError: Error, LocalizedError, Sendable {
    case invalidImportFormat
    case emptyTitle

    public var errorDescription: String? {
        switch self {
        case .invalidImportFormat:
            "无法识别导入的 JSON 文件格式。"
        case .emptyTitle:
            "标题不能为空。"
        }
    }
}

public struct PromptStorage: Sendable {
    public let directoryURL: URL
    public let promptsURL: URL
    public let settingsURL: URL

    public init(directoryURL: URL) {
        self.directoryURL = directoryURL
        self.promptsURL = directoryURL.appendingPathComponent("prompts.json", isDirectory: false)
        self.settingsURL = directoryURL.appendingPathComponent("settings.json", isDirectory: false)
    }

    public static func defaultStorage(fileManager: FileManager = .default) -> PromptStorage {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return PromptStorage(directoryURL: base.appendingPathComponent("Cue", isDirectory: true))
    }

    public func loadPrompts() throws -> [PromptItem] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: promptsURL.path) else {
            let starters = PromptItem.starterPrompts()
            try savePrompts(starters)
            return starters
        }

        let data = try Data(contentsOf: promptsURL)
        return try makeDecoder().decode([PromptItem].self, from: data)
    }

    public func savePrompts(_ items: [PromptItem]) throws {
        try ensureDirectoryExists()
        let data = try makeEncoder().encode(items)
        try data.write(to: promptsURL, options: .atomic)
    }

    public func loadSettings() -> AppSettings {
        let fm = FileManager.default
        guard fm.fileExists(atPath: settingsURL.path),
              let data = try? Data(contentsOf: settingsURL),
              let settings = try? makeDecoder().decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return settings
    }

    public func saveSettings(_ settings: AppSettings) throws {
        try ensureDirectoryExists()
        let data = try makeEncoder().encode(settings)
        try data.write(to: settingsURL, options: .atomic)
    }

    public func exportPromptsData(_ items: [PromptItem]) throws -> Data {
        try makeEncoder().encode(items)
    }

    /// Supports importing either full Cue `[PromptItem]` JSON or simplified `[{"title": "...", "content": "..."}]` JSON.
    public func decodeImportedPrompts(from data: Data) throws -> [PromptItem] {
        let decoder = makeDecoder()
        if let full = try? decoder.decode([PromptItem].self, from: data) {
            return full
        }

        struct SimpleImport: Decodable {
            let title: String
            let content: String
            let group: String?
            let isPinned: Bool?
        }

        if let simple = try? decoder.decode([SimpleImport].self, from: data) {
            return simple.map {
                PromptItem(
                    title: $0.title,
                    content: $0.content,
                    group: $0.group,
                    isPinned: $0.isPinned ?? false
                )
            }
        }

        throw PromptStorageError.invalidImportFormat
    }

    private func ensureDirectoryExists() throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: directoryURL.path) {
            try fm.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        }
    }

    private func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
