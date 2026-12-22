import Foundation

public struct AppSettings: Hashable, Codable, Sendable {
    public var hotkey: HotkeySpec
    public var captureHotkey: HotkeySpec
    public var autoPaste: Bool
    public var restoreClipboard: Bool
    public var restoreDelayMs: Int
    public var groups: [String]

    public init(
        hotkey: HotkeySpec = .optionSpace,
        captureHotkey: HotkeySpec = .optionShiftC,
        autoPaste: Bool = true,
        restoreClipboard: Bool = true,
        restoreDelayMs: Int = 350,
        groups: [String] = []
    ) {
        self.hotkey = hotkey
        self.captureHotkey = captureHotkey
        self.autoPaste = autoPaste
        self.restoreClipboard = restoreClipboard
        self.restoreDelayMs = restoreDelayMs
        self.groups = groups
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.hotkey = try container.decodeIfPresent(HotkeySpec.self, forKey: .hotkey) ?? .optionSpace
        self.captureHotkey = try container.decodeIfPresent(HotkeySpec.self, forKey: .captureHotkey) ?? .optionShiftC
        self.autoPaste = try container.decodeIfPresent(Bool.self, forKey: .autoPaste) ?? true
        self.restoreClipboard = try container.decodeIfPresent(Bool.self, forKey: .restoreClipboard) ?? true
        self.restoreDelayMs = try container.decodeIfPresent(Int.self, forKey: .restoreDelayMs) ?? 350
        self.groups = try container.decodeIfPresent([String].self, forKey: .groups) ?? []
    }
}
