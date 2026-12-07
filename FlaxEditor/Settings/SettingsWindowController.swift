import AppKit

/// 设置窗口（⌘,）：工具栏样式的标签页，切页时窗口高度随内容动画变化；改动即时生效
final class SettingsWindowController: NSWindowController {
    static let shared = SettingsWindowController()

    private let tabs = SettingsTabViewController()

    private init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 400),
                              styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.toolbarStyle = .preference
        window.isRestorable = false
        window.tabbingMode = .disallowed
        super.init(window: window)

        tabs.tabStyle = .toolbar
        let panes: [(SettingsPane, String)] = [
            (GeneralSettingsPane(), "gearshape"),
            (EditorSettingsPane(), "character.cursor.ibeam"),
            (AppearanceSettingsPane(), "paintpalette"),
            (SyntaxSettingsPane(), "chevron.left.forwardslash.chevron.right"),
            (ShortcutsSettingsPane(), "keyboard"),
        ]
        for (pane, symbol) in panes {
            _ = pane.view  // 先建视图拿到标题
            let item = NSTabViewItem(viewController: pane)
            item.label = pane.title ?? ""
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: pane.title)
            tabs.addTabViewItem(item)
        }
        window.contentViewController = tabs
        tabs.fitWindow(animated: false)
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(pane index: Int? = nil) {
        if let index { tabs.selectedTabViewItemIndex = index }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

final class SettingsTabViewController: NSTabViewController {
    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        fitWindow(animated: view.window?.isVisible == true)
    }

    /// 窗口内容高度适配当前页，保持窗口顶边不动
    func fitWindow(animated: Bool) {
        guard let window = view.window, let pane = tabViewItems[safe: selectedTabViewItemIndex]?.viewController else { return }
        window.title = pane.title ?? ""
        pane.view.layoutSubtreeIfNeeded()
        let size = pane.view.fittingSize
        let contentRect = window.contentRect(forFrameRect: window.frame)
        let newContent = NSRect(x: contentRect.minX, y: contentRect.maxY - size.height, width: size.width, height: size.height)
        let frame = window.frameRect(forContentRect: newContent)
        window.setFrame(frame, display: true, animate: animated)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

/// 「快捷键」：只读一览，从主菜单读取
final class ShortcutsSettingsPane: SettingsPane, NSTableViewDataSource, NSTableViewDelegate {
    private let table = NSTableView()
    private let searchField = NSSearchField()
    private var all: [(command: String, keys: String)] = []
    private var shown: [(command: String, keys: String)] = []

    override func loadView() {
        title = "快捷键"
        for (index, (title, width)) in [("命令", 360.0), ("快捷键", 130.0)].enumerated() {
            let column = NSTableColumn(identifier: .init("\(index)"))
            column.title = title
            column.width = width
            table.addTableColumn(column)
        }
        table.style = .plain
        table.rowHeight = 20
        table.usesAlternatingRowBackgroundColors = true
        table.dataSource = self
        table.delegate = self
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.heightAnchor.constraint(equalToConstant: 360).isActive = true
        scroll.widthAnchor.constraint(equalToConstant: 512).isActive = true

        searchField.placeholderString = "搜索命令或按键"
        searchField.widthAnchor.constraint(equalToConstant: 220).isActive = true
        connect(searchField) { [weak self] _ in self?.filter() }

        let note = label("另有：⌃Tab / ⌃⇧Tab 按最近使用切换标签，Tab / ⇧Tab 在片段占位符间跳转，⌥ 拖动列选择，⌥⌘ 点击加减光标", secondary: true)
        note.lineBreakMode = .byWordWrapping
        note.preferredMaxLayoutWidth = 512
        setContent(column([searchField, scroll, note], spacing: 8), width: 560)
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        if all.isEmpty, let menu = NSApp.mainMenu {
            all = Self.collect(menu, path: [])
            filter()
        }
    }

    private func filter() {
        let query = searchField.stringValue.trimmingCharacters(in: .whitespaces).lowercased()
        shown = query.isEmpty ? all : all.filter { $0.command.lowercased().contains(query) || $0.keys.lowercased().contains(query) }
        table.reloadData()
    }

    private static func collect(_ menu: NSMenu, path: [String]) -> [(command: String, keys: String)] {
        var result: [(String, String)] = []
        for item in menu.items where !item.isSeparatorItem && !item.isHidden {
            if let submenu = item.submenu {
                if menu === NSApp.mainMenu, menu.index(of: item) == 0 {
                    result += collect(submenu, path: ["App"])
                } else {
                    result += collect(submenu, path: path + [item.title])
                }
            } else if !item.keyEquivalent.isEmpty {
                result.append(((path + [item.title]).joined(separator: " › "), keys(of: item)))
            }
        }
        return result
    }

    static func keys(of item: NSMenuItem) -> String {
        let flags = item.keyEquivalentModifierMask
        var text = ""
        if flags.contains(.control) { text += "⌃" }
        if flags.contains(.option) { text += "⌥" }
        var key = item.keyEquivalent
        if flags.contains(.shift) || key != key.lowercased() { text += "⇧" }
        if flags.contains(.command) { text += "⌘" }
        let special: [String: String] = [
            "\t": "Tab", "\r": "↩", " ": "Space", "\u{1b}": "Esc",
            String(Character(UnicodeScalar(NSUpArrowFunctionKey)!)): "↑",
            String(Character(UnicodeScalar(NSDownArrowFunctionKey)!)): "↓",
            String(Character(UnicodeScalar(NSLeftArrowFunctionKey)!)): "←",
            String(Character(UnicodeScalar(NSRightArrowFunctionKey)!)): "→",
            "}": "]", "{": "[", "|": "\\",
        ]
        if let name = special[key] {
            if ["}", "{", "|"].contains(key), !text.contains("⇧") { text = text.replacingOccurrences(of: "⌘", with: "⇧⌘") }
            key = name
        }
        return text + key.uppercased()
    }

    func numberOfRows(in tableView: NSTableView) -> Int { shown.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let isKeys = tableColumn?.identifier.rawValue == "1"
        let field = NSTextField(labelWithString: isKeys ? shown[row].keys : shown[row].command)
        field.font = isKeys ? .monospacedSystemFont(ofSize: 12, weight: .regular) : .systemFont(ofSize: 12)
        field.lineBreakMode = .byTruncatingMiddle
        return field
    }
}
