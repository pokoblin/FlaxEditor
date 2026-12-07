import Foundation

/// 菜单快捷键：按键（NSMenuItem.keyEquivalent 的写法）+ 修饰键。不依赖 AppKit，修饰键用自己的位
public struct KeyShortcut: Hashable, Codable, Sendable {
    public struct Modifiers: OptionSet, Hashable, Codable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let control = Modifiers(rawValue: 1)
        public static let option = Modifiers(rawValue: 2)
        public static let shift = Modifiers(rawValue: 4)
        public static let command = Modifiers(rawValue: 8)
    }

    /// 按键字符：字母一律小写（大写字母等同于加 ⇧），功能键用 AppKit 的私有区字符（如 ↑ 为 U+F700）
    public var key: String
    public var modifiers: Modifiers

    public init(key: String, modifiers: Modifiers) {
        // 大写字母换成小写 + ⇧；⇧ 打出来的符号（{ } | 等）换回原键 + ⇧，比较时才一致
        var key = key
        var modifiers = modifiers
        if key.count == 1, key != key.lowercased() {
            key = key.lowercased()
            modifiers.insert(.shift)
        } else if let base = Self.shiftedSymbols[key] {
            key = base
            modifiers.insert(.shift)
        }
        self.key = key
        self.modifiers = modifiers
    }

    /// ⇧ 加数字或符号键得到的字符 → 原键（美式键盘）
    static let shiftedSymbols: [String: String] = [
        "{": "[", "}": "]", "|": "\\", ":": ";", "\"": "'", "<": ",", ">": ".", "?": "/",
        "~": "`", "_": "-", "+": "=", "!": "1", "@": "2", "#": "3", "$": "4", "%": "5",
        "^": "6", "&": "7", "*": "8", "(": "9", ")": "0",
    ]

    // MARK: 功能键

    public static let upArrow = "\u{F700}", downArrow = "\u{F701}", leftArrow = "\u{F702}", rightArrow = "\u{F703}"
    static let functionKeyBase: UInt32 = 0xF704  // F1
    static let names: [String: String] = [
        "\u{F700}": "↑", "\u{F701}": "↓", "\u{F702}": "←", "\u{F703}": "→",
        "\u{F728}": "⌦", "\u{F729}": "↖", "\u{F72B}": "↘", "\u{F72C}": "⇞", "\u{F72D}": "⇟",
        "\r": "↩", "\u{3}": "⌤", "\t": "⇥", "\u{19}": "⇥", " ": "Space", "\u{1b}": "Esc", "\u{8}": "⌫", "\u{7f}": "⌫",
    ]

    /// 是否是 F1…F19
    public var isFunctionKey: Bool {
        guard key.unicodeScalars.count == 1, let scalar = key.unicodeScalars.first else { return false }
        return scalar.value >= Self.functionKeyBase && scalar.value < Self.functionKeyBase + 19
    }

    /// 能不能单独作为菜单快捷键：要有 ⌘ / ⌃ / ⌥ 之一，F 键可以不带
    public var isValid: Bool {
        guard !key.isEmpty else { return false }
        return isFunctionKey || !modifiers.intersection([.command, .control, .option]).isEmpty
    }

    /// 显示文字，如 ⌃⌥⇧⌘K（顺序同系统菜单）
    public var display: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        if let name = Self.names[key] {
            text += name
        } else if isFunctionKey, let scalar = key.unicodeScalars.first {
            text += "F\(scalar.value - Self.functionKeyBase + 1)"
        } else {
            text += key.uppercased()
        }
        return text
    }

    // MARK: 文字形式（存储与导出用）：如 "cmd+shift+k"、"ctrl+up"、"opt+esc"

    static let modifierNames: [(Modifiers, String)] = [(.control, "ctrl"), (.option, "opt"), (.shift, "shift"), (.command, "cmd")]
    static let keyNames: [String: String] = [
        "\u{F700}": "up", "\u{F701}": "down", "\u{F702}": "left", "\u{F703}": "right",
        "\u{F728}": "forwarddelete", "\u{F729}": "home", "\u{F72B}": "end", "\u{F72C}": "pageup", "\u{F72D}": "pagedown",
        "\r": "return", "\t": "tab", " ": "space", "\u{1b}": "esc", "\u{8}": "backspace", "\u{7f}": "delete", "+": "plus",
    ]

    public var stringValue: String {
        var parts = Self.modifierNames.filter { modifiers.contains($0.0) }.map(\.1)
        if let name = Self.keyNames[key] {
            parts.append(name)
        } else if isFunctionKey, let scalar = key.unicodeScalars.first {
            parts.append("f\(scalar.value - Self.functionKeyBase + 1)")
        } else {
            parts.append(key)
        }
        return parts.joined(separator: "+")
    }

    public init?(string: String) {
        let parts = string.lowercased().split(separator: "+", omittingEmptySubsequences: false).map(String.init)
        guard let last = parts.last, !last.isEmpty else { return nil }
        var modifiers: Modifiers = []
        for part in parts.dropLast() {
            guard let modifier = Self.modifierNames.first(where: { $0.1 == part })?.0 else { return nil }
            modifiers.insert(modifier)
        }
        var key: String
        if let named = Self.keyNames.first(where: { $0.value == last })?.key {
            key = named
        } else if last.count >= 2, last.hasPrefix("f"), let number = Int(last.dropFirst()), (1...19).contains(number),
                  let scalar = UnicodeScalar(Self.functionKeyBase + UInt32(number - 1)) {
            key = String(Character(scalar))
        } else if last.count == 1 {
            key = last
        } else {
            return nil
        }
        self.init(key: key, modifiers: modifiers)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(stringValue)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let string = try container.decode(String.self)
        guard let shortcut = KeyShortcut(string: string) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unrecognized shortcut: \(string)")
        }
        self = shortcut
    }
}

/// 用户改过的快捷键：命令标识 → 新快捷键（nil 表示清除）。没列出的命令用默认值
public struct ShortcutOverrides: Equatable, Sendable {
    public private(set) var values: [String: KeyShortcut?] = [:]

    public init(values: [String: KeyShortcut?] = [:]) {
        self.values = values
    }

    /// 存储形式：清除记为空字符串；认不出的项跳过
    public init(storage: [String: String]) {
        for (id, text) in storage {
            if text.isEmpty {
                values[id] = .some(nil)
            } else if let shortcut = KeyShortcut(string: text) {
                values[id] = .some(shortcut)
            }
        }
    }

    public var storage: [String: String] {
        values.mapValues { $0?.stringValue ?? "" }
    }

    public var isEmpty: Bool { values.isEmpty }

    public func isOverridden(_ id: String) -> Bool { values[id] != nil }

    /// 设为 shortcut；和默认值相同时去掉这一条
    public mutating func set(_ id: String, _ shortcut: KeyShortcut?, default defaultValue: KeyShortcut?) {
        if shortcut == defaultValue {
            values.removeValue(forKey: id)
        } else {
            values[id] = .some(shortcut)
        }
    }

    public mutating func reset(_ id: String) { values.removeValue(forKey: id) }
    public mutating func resetAll() { values.removeAll() }

    /// 生效的快捷键
    public func effective(_ id: String, default defaultValue: KeyShortcut?) -> KeyShortcut? {
        if let value = values[id] { return value }
        return defaultValue
    }

    /// 生效映射里和 shortcut 相同的其他命令
    public func conflicts(for shortcut: KeyShortcut, excluding id: String, defaults: [String: KeyShortcut?]) -> [String] {
        defaults.keys.filter { $0 != id && effective($0, default: defaults[$0] ?? nil) == shortcut }.sorted()
    }
}
