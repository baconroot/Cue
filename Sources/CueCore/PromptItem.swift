import Foundation

public struct PromptItem: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var title: String
    public var content: String
    public var group: String?
    public var isPinned: Bool
    public var useCount: Int
    public var createdAt: Date
    public var updatedAt: Date
    public var lastUsedAt: Date?

    public init(
        id: UUID = UUID(),
        title: String,
        content: String,
        group: String? = nil,
        isPinned: Bool = false,
        useCount: Int = 0,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        lastUsedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.content = content
        self.group = Self.normalizedGroup(group)
        self.isPinned = isPinned
        self.useCount = useCount
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lastUsedAt = lastUsedAt
    }

    public static func normalizedGroup(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    /// Single-line compact preview for the floating list, collapsing newlines and repeated spaces.
    public var previewLine: String {
        let components = content
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
        return components.joined(separator: " ")
    }
}

public extension PromptItem {
    static func starterPrompts(now: Date = Date()) -> [PromptItem] {
        [
            PromptItem(
                title: "代码审查（找真问题）",
                content: "请直接审查下面的改动，只指出真正的 bug、边界条件、并发安全或性能隐患，不要做风格吹毛求疵。每条问题给出原因和最小修改建议：",
                group: "开发",
                isPinned: true,
                createdAt: now.addingTimeInterval(-500),
                updatedAt: now.addingTimeInterval(-500)
            ),
            PromptItem(
                title: "先分析方案，暂不改代码",
                content: "先不要修改任何文件。请阅读相关代码后，用简洁的要点说明根因、你的修改方案和可能影响的范围，等我确认后再动手。",
                group: "开发",
                isPinned: true,
                createdAt: now.addingTimeInterval(-400),
                updatedAt: now.addingTimeInterval(-400)
            ),
            PromptItem(
                title: "文字润色（克制自然）",
                content: "请帮我润色下面这段文字，保持原意、语气自然克制、删掉冗余修饰词，不要使用夸张营销腔或生硬翻译腔：\n\n",
                group: "写作",
                isPinned: false,
                createdAt: now.addingTimeInterval(-300),
                updatedAt: now.addingTimeInterval(-300)
            ),
            PromptItem(
                title: "提炼核心要点",
                content: "请将以下内容提炼为 3-5 条核心结论，每条不超过两句话，优先保留关键数字、决策和待办项：\n\n",
                group: "写作",
                isPinned: false,
                createdAt: now.addingTimeInterval(-200),
                updatedAt: now.addingTimeInterval(-200)
            ),
            PromptItem(
                title: "翻译为地道英文",
                content: "请将下面的中文翻译为简洁、地道、符合母语习惯的英文，用于日常工作沟通，不要直译：\n\n",
                group: "翻译",
                isPinned: false,
                createdAt: now.addingTimeInterval(-100),
                updatedAt: now.addingTimeInterval(-100)
            )
        ]
    }
}
