import AppKit
import EditorCore

/// ⇧⌘P 命令面板：从主菜单自动收集当前可用的命令，模糊匹配后执行
final class CommandPaletteController {
    private struct Command {
        let item: NSMenuItem
        let path: [String]
        let shortcut: String
        var title: String { item.title }
    }

    private struct Match {
        let command: Command
        let indices: Set<Int>
    }

    /// 不收集的子菜单
    private static let skippedMenus: Set<String> = ["服务", "窗口", "打开最近使用"]

    private let palette = PalettePanelController(placeholder: "输入命令")
    private var commands: [Command] = []
    private var matches: [Match] = []
    private weak var targetWindow: NSWindow?

    init() {
        palette.rowsProvider = { [unowned self] query in
            self.matches = self.match(query)
            return self.matches.map { match in
                let title = PalettePanelController.highlighted(match.command.title, indices: match.indices)
                let path = match.command.path.joined(separator: " › ")
                title.append(NSAttributedString(string: "   " + path, attributes: [
                    .font: NSFont.systemFont(ofSize: 11),
                    .foregroundColor: NSColor.secondaryLabelColor,
                ]))
                return PaletteRow(title: title, detail: match.command.shortcut)
            }
        }
        palette.statusProvider = { [unowned self] in "\(self.commands.count) 个命令" }
        palette.onChoose = { [unowned self] index in self.perform(self.matches[index].command) }
    }

    func show() {
        // 在面板成为关键窗口前收集，菜单按当前窗口的响应链校验
        targetWindow = NSApp.keyWindow ?? NSApp.mainWindow
        commands = Self.collectCommands()
        palette.show(attachedTo: targetWindow)
    }

    private func perform(_ command: Command) {
        guard let action = command.item.action else { return }
        targetWindow?.makeKeyAndOrderFront(nil)
        NSApp.sendAction(action, to: command.item.target, from: command.item)
    }

    // MARK: 匹配

    private func match(_ query: String) -> [Match] {
        let query = query.trimmingCharacters(in: .whitespaces)
        if query.isEmpty { return commands.map { Match(command: $0, indices: []) } }
        var scored: [(Match, Int)] = []
        for command in commands {
            // 标题当作「文件名」，菜单路径当作「目录」，标题命中优先
            let candidate = (command.path + [command.title]).map { $0.replacingOccurrences(of: "/", with: "∕") }.joined(separator: "/")
            guard let result = FuzzyMatch.score(query: query, path: candidate) else { continue }
            let titleStart = candidate.count - command.title.count
            let indices = Set(result.indices.filter { $0 >= titleStart }.map { $0 - titleStart })
            scored.append((Match(command: command, indices: indices), result.score))
        }
        return scored.sorted { $0.1 > $1.1 }.map(\.0)
    }

    // MARK: 收集菜单命令

    private static func collectCommands() -> [Command] {
        guard let mainMenu = NSApp.mainMenu else { return [] }
        var result: [Command] = []
        // 跳过应用菜单
        for top in mainMenu.items.dropFirst() {
            guard let submenu = top.submenu else { continue }
            collect(submenu, path: [top.title], into: &result)
        }
        return result
    }

    private static func collect(_ menu: NSMenu, path: [String], into result: inout [Command]) {
        menu.delegate?.menuNeedsUpdate?(menu)  // 动态子菜单（插入片段）先建好
        menu.update()  // 触发菜单项校验，更新可用状态与标题
        for item in menu.items where !item.isSeparatorItem && !item.isHidden {
            if let submenu = item.submenu {
                guard !skippedMenus.contains(item.title) else { continue }
                collect(submenu, path: path + [item.title], into: &result)
            } else if let action = item.action, item.isEnabled,
                      action != #selector(AppDelegate.showCommandPalette(_:)) {
                result.append(Command(item: item, path: path, shortcut: shortcut(of: item)))
            }
        }
    }

    /// 菜单快捷键的显示文字，如 ⇧⌘D
    static func shortcut(of item: NSMenuItem) -> String {
        let key = item.keyEquivalent
        guard !key.isEmpty else { return "" }
        let flags = item.keyEquivalentModifierMask
        var text = ""
        if flags.contains(.control) { text += "⌃" }
        if flags.contains(.option) { text += "⌥" }
        if flags.contains(.shift) || (key.count == 1 && key != key.lowercased()) { text += "⇧" }
        if flags.contains(.command) { text += "⌘" }
        let symbols: [Int: String] = [
            NSUpArrowFunctionKey: "↑", NSDownArrowFunctionKey: "↓",
            NSLeftArrowFunctionKey: "←", NSRightArrowFunctionKey: "→",
        ]
        if let scalar = key.unicodeScalars.first, let symbol = symbols[Int(scalar.value)] {
            text += symbol
        } else if key == "\r" {
            text += "↩"
        } else {
            text += key.uppercased()
        }
        return text
    }
}
