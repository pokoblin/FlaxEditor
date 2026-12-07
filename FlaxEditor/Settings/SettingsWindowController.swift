import AppKit
import EditorCore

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

/// 「快捷键」：主菜单命令的快捷键，可搜索、录制、清除、恢复默认
final class ShortcutsSettingsPane: SettingsPane, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    private let table = ShortcutTableView()
    private let searchField = NSSearchField()
    private let statusLabel = NSTextField(labelWithString: "")
    private var clearButton: NSButton!
    private var resetButton: NSButton!
    private var shown: [ShortcutManager.Command] = []
    private let manager = ShortcutManager.shared

    /// 正在录制的命令
    private var recordingID: String?
    private var recordingModifiers: NSEvent.ModifierFlags = []
    private var monitor: Any?

    private enum Column: String { case command, menu, keys }

    override func loadView() {
        title = "快捷键"
        for (column, title, width) in [(Column.command, "命令", 210.0), (.menu, "菜单", 150.0), (.keys, "快捷键", 120.0)] {
            let tableColumn = NSTableColumn(identifier: .init(column.rawValue))
            tableColumn.title = title
            tableColumn.width = width
            table.addTableColumn(tableColumn)
        }
        table.style = .plain
        table.rowHeight = 22
        table.usesAlternatingRowBackgroundColors = true
        table.allowsEmptySelection = true
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(tableClicked(_:))
        table.doubleAction = #selector(tableDoubleClicked(_:))
        table.onKeyDown = { [weak self] event in self?.tableKeyDown(event) ?? false }
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.heightAnchor.constraint(equalToConstant: 340).isActive = true
        scroll.widthAnchor.constraint(equalToConstant: 512).isActive = true

        searchField.placeholderString = "搜索命令或按键"
        searchField.widthAnchor.constraint(equalToConstant: 220).isActive = true
        searchField.delegate = self
        connect(searchField) { [weak self] _ in self?.reload() }  // 点搜索框里的 ⓧ 清空时

        clearButton = button("清除") { [weak self] in self?.clearSelected() }
        resetButton = button("恢复默认") { [weak self] in self?.resetSelected() }
        let resetAll = button("全部恢复默认…") { [weak self] in self?.confirmResetAll() }
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let buttons = NSStackView(views: [clearButton, resetButton, spacer, resetAll])
        buttons.orientation = .horizontal
        buttons.widthAnchor.constraint(equalToConstant: 512).isActive = true

        statusLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byWordWrapping
        statusLabel.preferredMaxLayoutWidth = 512
        setContent(column([searchField, scroll, buttons, statusLabel], spacing: 8), width: 560)
        showHint()

        NotificationCenter.default.addObserver(self, selector: #selector(shortcutsDidChange(_:)), name: .shortcutsDidChange, object: nil)
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        reload()
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        stopRecording()
    }

    @objc private func shortcutsDidChange(_ notification: Notification) {
        guard isViewLoaded else { return }
        let selected = selectedCommand?.id
        reload()
        if let selected, let row = shown.firstIndex(where: { $0.id == selected }) {
            table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
    }

    func controlTextDidChange(_ obj: Notification) {
        reload()
    }

    private func showHint() {
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.stringValue = "点按快捷键一栏（或选中后按 ↩）开始录制，按下新的组合键即可；录制时 Esc 取消，⌫ 清除。"
            + "另有：⌃Tab / ⌃⇧Tab 按最近使用切换标签，Tab / ⇧Tab 在片段占位符间跳转，⌥ 拖动列选择，⌥⌘ 点击加减光标（这些不能改）"
    }

    private func reload() {
        let query = searchField.stringValue.trimmingCharacters(in: .whitespaces).lowercased()
        let all = manager.commands
        if query.isEmpty {
            shown = all
        } else {
            shown = all.filter { command in
                let keys = manager.shortcut(for: command.id)?.display.lowercased() ?? ""
                return command.title.lowercased().contains(query) || command.path.lowercased().contains(query)
                    || keys.contains(query) || keys.replacingOccurrences(of: "⌘", with: "cmd").contains(query)
            }
        }
        table.reloadData()
        updateButtons()
    }

    private var selectedCommand: ShortcutManager.Command? {
        shown.indices.contains(table.selectedRow) ? shown[table.selectedRow] : nil
    }

    private func updateButtons() {
        let command = selectedCommand
        clearButton?.isEnabled = command.map { manager.shortcut(for: $0.id) != nil } ?? false
        resetButton?.isEnabled = command.map { manager.isCustomized($0.id) } ?? false
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        if let recordingID, selectedCommand?.id != recordingID { stopRecording() }
        updateButtons()
    }

    // MARK: 录制

    @objc private func tableClicked(_ sender: Any?) {
        let row = table.clickedRow
        guard shown.indices.contains(row) else { return stopRecording() }
        if table.clickedColumn == table.column(withIdentifier: .init(Column.keys.rawValue)) {
            startRecording(shown[row].id)
        } else if recordingID != nil {
            stopRecording()
        }
    }

    @objc private func tableDoubleClicked(_ sender: Any?) {
        let row = table.clickedRow
        if shown.indices.contains(row) { startRecording(shown[row].id) }
    }

    private func tableKeyDown(_ event: NSEvent) -> Bool {
        guard recordingID == nil, let command = selectedCommand else { return false }
        switch event.keyCode {
        case 36, 76: startRecording(command.id); return true   // ↩
        case 51, 117: clearSelected(); return true              // ⌫ ⌦
        default: return false
        }
    }

    private func startRecording(_ id: String) {
        stopRecording()
        recordingID = id
        recordingModifiers = []
        if let row = shown.firstIndex(where: { $0.id == id }) {
            table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            table.scrollRowToVisible(row)
        }
        view.window?.makeFirstResponder(table)
        reloadRow(id)
        // 本地监听先于菜单快捷键拿到按键，录制时按下的组合键不会触发菜单命令
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged, .leftMouseDown]) { [weak self] event in
            guard let self, self.recordingID != nil else { return event }
            switch event.type {
            case .flagsChanged:
                self.recordingModifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
                self.reloadRow(id)
                return event
            case .leftMouseDown:
                // 点到录制格以外就结束录制
                if event.window !== self.view.window { self.stopRecording(); return event }
                let point = self.table.convert(event.locationInWindow, from: nil)
                let row = self.table.row(at: point), column = self.table.column(at: point)
                if row != self.shown.firstIndex(where: { $0.id == id }) || column != self.table.column(withIdentifier: .init(Column.keys.rawValue)) {
                    self.stopRecording()
                }
                return event
            default:
                self.record(event)
                return nil
            }
        }
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard let id = recordingID else { return }
        recordingID = nil
        reloadRow(id)
    }

    private func record(_ event: NSEvent) {
        guard let id = recordingID else { return }
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if flags.isEmpty, event.keyCode == 53 { return stopRecording() }           // Esc：取消
        if flags.isEmpty, [51, 117].contains(event.keyCode) {                     // ⌫ ⌦：清除
            stopRecording()
            manager.set(nil, for: id)
            return showHint()
        }
        guard let shortcut = ShortcutManager.shortcut(from: event), shortcut.isValid else {
            NSSound.beep()
            statusLabel.textColor = .systemOrange
            statusLabel.stringValue = "快捷键要包含 ⌘、⌃ 或 ⌥ 之一（F1–F19 可以单独用）。Esc 取消录制。"
            return
        }
        stopRecording()
        assign(shortcut, to: id)
    }

    private func assign(_ shortcut: KeyShortcut, to id: String) {
        let conflicts = manager.conflicts(for: shortcut, excluding: id)
        guard let window = view.window, !conflicts.isEmpty else {
            manager.set(shortcut, for: id)
            return showHint()
        }
        let names = conflicts.map { "「\($0.path.isEmpty ? "" : $0.path + " › ")\($0.title)」" }.joined(separator: "、")
        let alert = NSAlert()
        alert.messageText = "\(shortcut.display) 已经用于\(names)"
        alert.informativeText = "替换后，原来的命令就没有快捷键了（可以随时恢复默认）。"
        alert.addButton(withTitle: "替换")
        alert.addButton(withTitle: "取消")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            for command in conflicts { self.manager.set(nil, for: command.id) }
            self.manager.set(shortcut, for: id)
            self.statusLabel.textColor = .secondaryLabelColor
            self.statusLabel.stringValue = "已把 \(shortcut.display) 改给「\(self.manager.command(id)?.title ?? "")」，\(names)的快捷键已清除。"
        }
    }

    private func reloadRow(_ id: String) {
        guard let row = shown.firstIndex(where: { $0.id == id }) else { return }
        table.reloadData(forRowIndexes: IndexSet(integer: row), columnIndexes: IndexSet(integersIn: 0..<table.numberOfColumns))
    }

    // MARK: 按钮

    private func clearSelected() {
        guard let command = selectedCommand else { return }
        stopRecording()
        manager.set(nil, for: command.id)
    }

    private func resetSelected() {
        guard let command = selectedCommand else { return }
        stopRecording()
        if let shortcut = command.defaultShortcut, !manager.conflicts(for: shortcut, excluding: command.id).isEmpty {
            assign(shortcut, to: command.id)
        } else {
            manager.reset(command.id)
        }
    }

    private func confirmResetAll() {
        stopRecording()
        guard let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = "把全部快捷键恢复为默认？"
        alert.informativeText = "你改过的 \(manager.overrides.values.count) 个快捷键都会还原。"
        alert.addButton(withTitle: "全部恢复")
        alert.addButton(withTitle: "取消")
        alert.beginSheetModal(for: window) { [weak self] response in
            if response == .alertFirstButtonReturn { self?.manager.resetAll() }
        }
    }

    // MARK: 表格

    func numberOfRows(in tableView: NSTableView) -> Int { shown.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let command = shown[row]
        let column = Column(rawValue: tableColumn?.identifier.rawValue ?? "") ?? .command
        let identifier = NSUserInterfaceItemIdentifier("cell-" + column.rawValue)
        let cell = (tableView.makeView(withIdentifier: identifier, owner: nil) as? ShortcutCell) ?? {
            let cell = ShortcutCell()
            cell.identifier = identifier
            return cell
        }()
        let field = cell.label
        var color = NSColor.labelColor
        switch column {
        case .command:
            field.stringValue = command.title
            field.font = .systemFont(ofSize: 12)
        case .menu:
            field.stringValue = command.path
            field.font = .systemFont(ofSize: 11)
            color = .secondaryLabelColor
        case .keys:
            let customized = manager.isCustomized(command.id)
            if recordingID == command.id {
                let held = ShortcutManager.modifiers(recordingModifiers)
                field.stringValue = held.isEmpty ? "按下快捷键…" : KeyShortcut(key: "", modifiers: held).display + "…"
                field.font = .systemFont(ofSize: 12, weight: .medium)
                color = .controlAccentColor
            } else {
                field.stringValue = manager.shortcut(for: command.id)?.display ?? (customized ? "（已清除）" : "")
                field.font = customized ? .monospacedSystemFont(ofSize: 12, weight: .semibold) : .monospacedSystemFont(ofSize: 12, weight: .regular)
                if customized { color = .controlAccentColor }
            }
            cell.toolTip = customized ? "已修改，默认：\(command.defaultShortcut?.display ?? "无")" : nil
        }
        cell.baseColor = color
        return cell
    }
}

/// 表格单元：选中行（高亮底色）上文字改用反白色，强调色的字也看得清
final class ShortcutCell: NSTableCellView {
    let label = NSTextField(labelWithString: "")

    var baseColor: NSColor = .labelColor {
        didSet { updateColor() }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        textField = label
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -2),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet { updateColor() }
    }

    private func updateColor() {
        label.textColor = backgroundStyle == .emphasized ? .alternateSelectedControlTextColor : baseColor
    }
}

/// 快捷键表格：把选中行时的 ↩ / ⌫ 交给设置页
final class ShortcutTableView: NSTableView {
    var onKeyDown: ((NSEvent) -> Bool)?

    override func keyDown(with event: NSEvent) {
        if onKeyDown?(event) == true { return }
        super.keyDown(with: event)
    }
}
