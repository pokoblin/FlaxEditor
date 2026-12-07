import AppKit
import EditorCore

extension Notification.Name {
    static let shortcutsDidChange = Notification.Name("FlaxEditorShortcutsDidChange")
}

/// 自定义快捷键：记下主菜单各命令的默认快捷键，按用户改动改写菜单项的 keyEquivalent。
/// 命令用菜单项的 identifier 定位（MainMenu 按 action 生成，不随标题变化）
final class ShortcutManager {
    static let shared = ShortcutManager()
    static let defaultsKey = "customShortcuts"

    struct Command {
        let id: String
        let title: String
        /// 所在菜单路径，如「编辑 › 多光标」
        let path: String
        let defaultShortcut: KeyShortcut?
        weak var item: NSMenuItem?
    }

    private(set) var commands: [Command] = []
    private var byID: [String: Int] = [:]
    private(set) var overrides = ShortcutOverrides()

    private init() {}

    /// 启动时（主菜单建好后）调用一次
    func install(on menu: NSMenu) {
        commands = []
        collect(menu, path: [], isMainMenu: true)
        byID = Dictionary(commands.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        overrides = ShortcutOverrides(storage: UserDefaults.standard.dictionary(forKey: Self.defaultsKey) as? [String: String] ?? [:])
        applyAll()
    }

    private func collect(_ menu: NSMenu, path: [String], isMainMenu: Bool = false) {
        for (index, item) in menu.items.enumerated() where !item.isSeparatorItem {
            if let submenu = item.submenu {
                // 内容在运行时生成的子菜单（主题、语法、片段、最近使用）不收
                guard submenu.delegate == nil, item.title != String(localized: "Open Recent"), item.title != String(localized: "Services") else { continue }
                collect(submenu, path: isMainMenu ? [index == 0 ? ProcessInfo.processInfo.processName : item.title] : path + [item.title])
            } else if let id = item.identifier?.rawValue, item.action != nil {
                commands.append(Command(id: id, title: item.title, path: path.joined(separator: " › "),
                                        defaultShortcut: Self.shortcut(of: item), item: item))
            }
        }
    }

    var defaults: [String: KeyShortcut?] {
        Dictionary(commands.map { ($0.id, $0.defaultShortcut) }, uniquingKeysWith: { first, _ in first })
    }

    func command(_ id: String) -> Command? { byID[id].map { commands[$0] } }

    func shortcut(for id: String) -> KeyShortcut? {
        overrides.effective(id, default: command(id)?.defaultShortcut)
    }

    func isCustomized(_ id: String) -> Bool { overrides.isOverridden(id) }

    /// 已经用了这个快捷键的其他命令
    func conflicts(for shortcut: KeyShortcut, excluding id: String) -> [Command] {
        overrides.conflicts(for: shortcut, excluding: id, defaults: defaults).compactMap(command)
    }

    func set(_ shortcut: KeyShortcut?, for id: String) {
        overrides.set(id, shortcut, default: command(id)?.defaultShortcut)
        save()
        apply(id)
    }

    func reset(_ id: String) {
        overrides.reset(id)
        save()
        apply(id)
    }

    func resetAll() {
        overrides.resetAll()
        save()
        applyAll()
    }

    /// 导入设置时整体替换
    func replace(with storage: [String: String]) {
        overrides = ShortcutOverrides(storage: storage)
        save()
        applyAll()
    }

    private func save() {
        let storage = overrides.storage
        if storage.isEmpty {
            UserDefaults.standard.removeObject(forKey: Self.defaultsKey)
        } else {
            UserDefaults.standard.set(storage, forKey: Self.defaultsKey)
        }
        NotificationCenter.default.post(name: .shortcutsDidChange, object: self)
    }

    private func applyAll() {
        commands.forEach { apply($0.id) }
        NotificationCenter.default.post(name: .shortcutsDidChange, object: self)
    }

    private func apply(_ id: String) {
        guard let item = command(id)?.item else { return }
        let (key, mask) = Self.menuKey(for: shortcut(for: id))
        item.keyEquivalent = key
        item.keyEquivalentModifierMask = mask
    }

    // MARK: 与 NSMenuItem 互转

    static func shortcut(of item: NSMenuItem) -> KeyShortcut? {
        guard !item.keyEquivalent.isEmpty else { return nil }
        return KeyShortcut(key: item.keyEquivalent, modifiers: modifiers(item.keyEquivalentModifierMask))
    }

    /// ⇧ 加符号键写成打出来的符号（{ 而不是 ⇧[），和系统菜单匹配按键的方式一致
    static func menuKey(for shortcut: KeyShortcut?) -> (String, NSEvent.ModifierFlags) {
        guard let shortcut else { return ("", []) }
        var flags = flags(shortcut.modifiers)
        var key = shortcut.key
        if flags.contains(.shift), let shifted = shiftedSymbol[key] {
            key = shifted
            flags.remove(.shift)
        }
        return (key, flags)
    }

    private static let shiftedSymbol: [String: String] = [
        "[": "{", "]": "}", "\\": "|", ";": ":", "'": "\"", ",": "<", ".": ">", "/": "?", "`": "~", "-": "_", "=": "+",
    ]

    static func modifiers(_ flags: NSEvent.ModifierFlags) -> KeyShortcut.Modifiers {
        var result: KeyShortcut.Modifiers = []
        if flags.contains(.control) { result.insert(.control) }
        if flags.contains(.option) { result.insert(.option) }
        if flags.contains(.shift) { result.insert(.shift) }
        if flags.contains(.command) { result.insert(.command) }
        return result
    }

    static func flags(_ modifiers: KeyShortcut.Modifiers) -> NSEvent.ModifierFlags {
        var result: NSEvent.ModifierFlags = []
        if modifiers.contains(.control) { result.insert(.control) }
        if modifiers.contains(.option) { result.insert(.option) }
        if modifiers.contains(.shift) { result.insert(.shift) }
        if modifiers.contains(.command) { result.insert(.command) }
        return result
    }

    /// 按键事件 → 快捷键（录制用）
    static func shortcut(from event: NSEvent) -> KeyShortcut? {
        guard let characters = event.charactersIgnoringModifiers, !characters.isEmpty else { return nil }
        var key = characters
        // 数字小键盘的回车当作回车；Backtab 当作 Tab
        if key == "\u{3}" { key = "\r" }
        if key == "\u{19}" { key = "\t" }
        return KeyShortcut(key: key, modifiers: modifiers(event.modifierFlags.intersection(.deviceIndependentFlagsMask)))
    }
}
