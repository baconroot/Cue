import Foundation

public struct AppSettings: Hashable, Codable, Sendable {
    public var hotkey: HotkeySpec
    public var autoPaste: Bool
    public var restoreClipboard: Bool
    public var restoreDelayMs: Int

    public init(
        hotkey: HotkeySpec = .optionSpace,
        autoPaste: Bool = true,
        restoreClipboard: Bool = true,
        restoreDelayMs: Int = 350
    ) {
        self.hotkey = hotkey
        self.autoPaste = autoPaste
        self.restoreClipboard = restoreClipboard
        self.restoreDelayMs = restoreDelayMs
    }
}
