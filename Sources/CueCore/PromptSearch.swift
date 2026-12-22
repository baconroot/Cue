import Foundation

public enum GroupFilter: Hashable, Sendable {
    case all
    case named(String)
    case ungrouped
}

public enum PromptSearch {
    /// Returns ordered, deduplicated group names combining user-defined groups and any groups referenced by prompts.
    public static func availableGroups(savedGroups: [String], items: [PromptItem]) -> [String] {
        var result: [String] = []
        var seen: Set<String> = []

        for raw in savedGroups {
            if let name = PromptItem.normalizedGroup(raw), seen.insert(name).inserted {
                result.append(name)
            }
        }
        for item in items {
            if let name = PromptItem.normalizedGroup(item.group), seen.insert(name).inserted {
                result.append(name)
            }
        }
        return result
    }

    /// Filters and ranks prompts for instant lookup.
    /// - Applies `groupFilter` first.
    /// - Empty query: pinned first, then most recently used / most used / most recently updated.
    /// - Non-empty query: prioritizes exact/prefix/substring/fuzzy matches on title, then group name & content.
    public static func filter(
        _ items: [PromptItem],
        query: String,
        groupFilter: GroupFilter = .all
    ) -> [PromptItem] {
        let scopedItems: [PromptItem] = switch groupFilter {
        case .all:
            items
        case .named(let groupName):
            items.filter { PromptItem.normalizedGroup($0.group) == groupName }
        case .ungrouped:
            items.filter { PromptItem.normalizedGroup($0.group) == nil }
        }

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return scopedItems.sorted(by: defaultOrder)
        }

        let normalizedQuery = normalize(trimmed)
        let tokens = normalizedQuery.split(whereSeparator: \.isWhitespace).map(String.init)

        var scored: [(item: PromptItem, score: Int)] = []
        scored.reserveCapacity(scopedItems.count)

        for item in scopedItems {
            if let score = matchScore(item: item, fullQuery: normalizedQuery, tokens: tokens) {
                scored.append((item, score))
            }
        }

        return scored
            .sorted { lhs, rhs in
                if lhs.score != rhs.score {
                    return lhs.score > rhs.score
                }
                return defaultOrder(lhs.item, rhs.item)
            }
            .map(\.item)
    }

    public static func defaultOrder(_ lhs: PromptItem, _ rhs: PromptItem) -> Bool {
        if lhs.isPinned != rhs.isPinned {
            return lhs.isPinned
        }
        if lhs.useCount != rhs.useCount {
            return lhs.useCount > rhs.useCount
        }
        let lhsDate = lhs.lastUsedAt ?? lhs.updatedAt
        let rhsDate = rhs.lastUsedAt ?? rhs.updatedAt
        if lhsDate != rhsDate {
            return lhsDate > rhsDate
        }
        return lhs.createdAt > rhs.createdAt
    }

    private static func matchScore(
        item: PromptItem,
        fullQuery: String,
        tokens: [String]
    ) -> Int? {
        let title = normalize(item.title)
        let content = normalize(item.content)
        let group = normalize(item.group ?? "")

        var baseScore: Int?

        if title == fullQuery {
            baseScore = 1000
        } else if title.hasPrefix(fullQuery) {
            baseScore = 850
        } else if title.contains(fullQuery) {
            baseScore = 700
        } else if !group.isEmpty && (group == fullQuery || group.hasPrefix(fullQuery)) {
            baseScore = 660
        } else if tokens.count > 1 && tokens.allSatisfy({ title.contains($0) || (!group.isEmpty && group.contains($0)) }) {
            baseScore = 620
        } else if let fuzzy = fuzzySubsequenceScore(query: fullQuery, in: title) {
            baseScore = 480 + fuzzy
        } else if !group.isEmpty && group.contains(fullQuery) {
            baseScore = 420
        } else if content.contains(fullQuery) {
            baseScore = 360
        } else if tokens.count > 1 && tokens.allSatisfy({ title.contains($0) || content.contains($0) || (!group.isEmpty && group.contains($0)) }) {
            baseScore = 300
        }

        guard let baseScore else { return nil }

        let pinBonus = item.isPinned ? 40 : 0
        let usageBonus = min(item.useCount * 3, 60)
        return baseScore + pinBonus + usageBonus
    }

    /// Lightweight character subsequence matcher (e.g. "cr" matches "Code Review").
    private static func fuzzySubsequenceScore(query: String, in target: String) -> Int? {
        guard !query.isEmpty, query.count <= target.count else { return nil }

        var queryIdx = query.startIndex
        var targetIdx = target.startIndex
        var consecutiveRuns = 0
        var lastMatched = false

        while queryIdx < query.endIndex, targetIdx < target.endIndex {
            if query[queryIdx] == target[targetIdx] {
                if lastMatched {
                    consecutiveRuns += 1
                }
                lastMatched = true
                queryIdx = query.index(after: queryIdx)
            } else {
                lastMatched = false
            }
            targetIdx = target.index(after: targetIdx)
        }

        guard queryIdx == query.endIndex else { return nil }
        return min(consecutiveRuns * 15, 90)
    }

    private static func normalize(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
    }
}
