import Foundation

public struct HotkeyModifiers: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static let command = HotkeyModifiers(rawValue: 1 << 0)
    public static let option  = HotkeyModifiers(rawValue: 1 << 1)
    public static let control = HotkeyModifiers(rawValue: 1 << 2)
    public static let shift   = HotkeyModifiers(rawValue: 1 << 3)

    public var isEmptyOrModifierOnlyInvalid: Bool {
        isEmpty
    }

    public var symbols: String {
        var result = ""
        if contains(.control) { result += "⌃" }
        if contains(.option)  { result += "⌥" }
        if contains(.shift)   { result += "⇧" }
        if contains(.command) { result += "⌘" }
        return result
    }
}

public struct HotkeySpec: Hashable, Codable, Sendable {
    /// macOS virtual key code (kVK_*).
    public var keyCode: UInt32
    public var modifiers: HotkeyModifiers

    public init(keyCode: UInt32, modifiers: HotkeyModifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    // Standard ergonomic presets (toggle panel)
    public static let optionSpace    = HotkeySpec(keyCode: 49, modifiers: [.option])
    public static let commandShiftP  = HotkeySpec(keyCode: 35, modifiers: [.command, .shift])
    public static let controlOptionP = HotkeySpec(keyCode: 35, modifiers: [.control, .option])
    public static let optionP        = HotkeySpec(keyCode: 35, modifiers: [.option])

    // Quick-capture selected text presets
    public static let optionShiftC   = HotkeySpec(keyCode: 8, modifiers: [.option, .shift])
    public static let optionShiftS   = HotkeySpec(keyCode: 1, modifiers: [.option, .shift])
    public static let controlOptionC = HotkeySpec(keyCode: 8, modifiers: [.control, .option])
    public static let optionC        = HotkeySpec(keyCode: 8, modifiers: [.option])

    public static let presets: [(label: String, spec: HotkeySpec)] = [
        ("⌥ Space", .optionSpace),
        ("⇧⌘P", .commandShiftP),
        ("⌃⌥P", .controlOptionP),
        ("⌥P", .optionP)
    ]

    public static let capturePresets: [(label: String, spec: HotkeySpec)] = [
        ("⌥⇧C", .optionShiftC),
        ("⌥⇧S", .optionShiftS),
        ("⌃⌥C", .controlOptionC),
        ("⌥C", .optionC)
    ]

    public var displayString: String {
        let keyLabel = Self.keyName(for: keyCode)
        if keyLabel.count > 1 {
            return "\(modifiers.symbols) \(keyLabel)"
        }
        return "\(modifiers.symbols)\(keyLabel)"
    }

    public static func keyName(for keyCode: UInt32) -> String {
        switch keyCode {
        case 0:  "A"
        case 1:  "S"
        case 2:  "D"
        case 3:  "F"
        case 4:  "H"
        case 5:  "G"
        case 6:  "Z"
        case 7:  "X"
        case 8:  "C"
        case 9:  "V"
        case 11: "B"
        case 12: "Q"
        case 13: "W"
        case 14: "E"
        case 15: "R"
        case 16: "Y"
        case 17: "T"
        case 18: "1"
        case 19: "2"
        case 20: "3"
        case 21: "4"
        case 22: "6"
        case 23: "5"
        case 24: "="
        case 25: "9"
        case 26: "7"
        case 27: "-"
        case 28: "8"
        case 29: "0"
        case 30: "]"
        case 31: "O"
        case 32: "U"
        case 33: "["
        case 34: "I"
        case 35: "P"
        case 36: "Return"
        case 37: "L"
        case 38: "J"
        case 39: "'"
        case 40: "K"
        case 41: ";"
        case 42: "\\"
        case 43: ","
        case 44: "/"
        case 45: "N"
        case 46: "M"
        case 47: "."
        case 48: "Tab"
        case 49: "Space"
        case 50: "`"
        case 51: "Delete"
        case 53: "Esc"
        case 96: "F5"
        case 97: "F6"
        case 98: "F7"
        case 99: "F3"
        case 100: "F8"
        case 101: "F9"
        case 103: "F11"
        case 109: "F10"
        case 111: "F12"
        case 118: "F4"
        case 120: "F2"
        case 122: "F1"
        default: "#\(keyCode)"
        }
    }
}
