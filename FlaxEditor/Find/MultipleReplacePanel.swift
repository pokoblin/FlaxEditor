import AppKit
import EditorCore
import UniformTypeIdentifiers

/// 多重替换的规则组文件：~/Library/Application Support/FlaxEditor/MultipleReplace/<名称>.json
final class ReplaceRuleStore {
    static let shared = ReplaceRuleStore()

    var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FlaxEditor/MultipleReplace", isDirectory: true)
    }

    private func url(for name: String) -> URL {
        directory.appendingPathComponent(name).appendingPathExtension("json")
    }

    /// 规则组名称（按名称排序）
    func names() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return files.filter { $0.hasSuffix(".json") && !$0.hasPrefix(".") }
            .map { String($0.dropLast(5)) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    func load(_ name: String) -> ReplaceRuleSet? {
        guard let data = try? Data(contentsOf: url(for: name)) else { return nil }
        return try? ReplaceRuleSet.decode(data)
    }

    func save(_ set: ReplaceRuleSet, as name: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try set.encoded().write(to: url(for: name), options: .atomic)
    }

    func delete(_ name: String) throws {
        try FileManager.default.trashItem(at: url(for: name), resultingItemURL: nil)
    }

    func rename(_ name: String, to newName: String) throws {
        try FileManager.default.moveItem(at: url(for: name), to: url(for: newName))
    }

    func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: url(for: name).path)
    }

    /// 文件名里不能有 / 和 :，也不能以 . 开头
    static func sanitized(_ name: String) -> String {
        var result = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        while result.hasPrefix(".") { result.removeFirst() }
        return result
    }

    func uniqueName(_ base: String) -> String {
        var name = base, index = 2
        while exists(name) { name = "\(base) \(index)"; index += 1 }
        return name
    }
}

/// 多重替换面板：规则表格 + 规则组切换 + 高亮预览 / 全部替换，作用于主窗口里的当前文档
final class MultipleReplacePanelController: NSWindowController, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {
    static let shared = MultipleReplacePanelController()

    private static let currentSetKey = "multipleReplaceCurrentSet"
    private static let scopeKey = "multipleReplaceInSelection"
    private static let rowType = NSPasteboard.PasteboardType("local.flaxeditor.replace-rule-row")

    private enum Column: String, CaseIterable {
        case enabled, find, replace, regex, ignoreCase, wholeWord, comment, count
    }

    private let table = NSTableView()
    private let setPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let scopePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let statusLabel = NSTextField(labelWithString: "")
    private var removeButton: NSButton!
    private var duplicateButton: NSButton!

    private var setName = ""
    private var rules: [ReplaceRule] = []
    private var counts: [Int?] = []
    private var errors: [Int: String] = [:]
    private var saveWork: DispatchWorkItem?

    private init() {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 760, height: 360),
                            styleMask: [.titled, .closable, .resizable, .utilityWindow],
                            backing: .buffered, defer: true)
        panel.title = String(localized: "Multiple Replace")
        panel.isFloatingPanel = false
        panel.hidesOnDeactivate = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.minSize = NSSize(width: 620, height: 240)
        panel.setFrameAutosaveName("MultipleReplacePanel")
        super.init(window: panel)
        panel.delegate = self
        buildContent()
        loadInitialSet()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 搭建

    private func buildContent() {
        guard let window else { return }

        // 第一行：规则组
        setPopup.controlSize = .small
        setPopup.font = .systemFont(ofSize: 11)
        setPopup.target = self
        setPopup.action = #selector(selectSet(_:))
        let setMenuButton = NSPopUpButton(frame: .zero, pullsDown: true)
        setMenuButton.controlSize = .small
        setMenuButton.font = .systemFont(ofSize: 11)
        setMenuButton.isBordered = true
        let menu = NSMenu()
        menu.addItem(withTitle: "", action: nil, keyEquivalent: "")
        menu.items[0].image = NSImage(systemSymbolName: "ellipsis.circle", accessibilityDescription: String(localized: "Rule Sets"))
        for (title, action) in [(String(localized: "New Set"), #selector(newSet(_:))),
                                (String(localized: "Duplicate Set"), #selector(duplicateSet(_:))),
                                (String(localized: "Rename Set…"), #selector(renameSet(_:))),
                                (String(localized: "Delete Set…"), #selector(deleteSet(_:))),
                                ("-", nil),
                                (String(localized: "Import…"), #selector(importSet(_:))),
                                (String(localized: "Export…"), #selector(exportSet(_:))),
                                (String(localized: "Show in Finder"), #selector(revealSets(_:)))] as [(String, Selector?)] {
            if title == "-" { menu.addItem(.separator()); continue }
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        setMenuButton.menu = menu
        setMenuButton.toolTip = String(localized: "Rule Sets")
        let setLabel = NSTextField(labelWithString: String(localized: "Rule Set"))
        setLabel.font = .systemFont(ofSize: 11)
        let topRow = NSStackView(views: [setLabel, setPopup, setMenuButton, NSView()])
        topRow.spacing = 6

        // 规则表格
        let titles: [Column: (String, CGFloat, String?)] = [
            .enabled: ("", 22, String(localized: "Enabled")),
            .find: (String(localized: "Find"), 170, nil),
            .replace: (String(localized: "Replace"), 170, nil),
            .regex: (".*", 26, String(localized: "Regular Expression")),
            .ignoreCase: ("Aa", 28, String(localized: "Ignore Case")),
            .wholeWord: ("\\b", 26, String(localized: "Whole Words")),
            .comment: (String(localized: "Comment"), 140, nil),
            .count: (String(localized: "Matches"), 60, nil),
        ]
        for column in Column.allCases {
            let (title, width, tip) = titles[column]!
            let tableColumn = NSTableColumn(identifier: .init(column.rawValue))
            tableColumn.title = title
            tableColumn.width = width
            tableColumn.headerToolTip = tip ?? title
            if [.enabled, .regex, .ignoreCase, .wholeWord].contains(column) {
                tableColumn.minWidth = width
                tableColumn.maxWidth = width
                tableColumn.headerCell.alignment = .center
            } else {
                tableColumn.minWidth = 50
            }
            table.addTableColumn(tableColumn)
        }
        table.style = .plain
        table.rowHeight = 22
        table.usesAlternatingRowBackgroundColors = true
        table.allowsMultipleSelection = true
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.dataSource = self
        table.delegate = self
        table.registerForDraggedTypes([Self.rowType])
        table.draggingDestinationFeedbackStyle = .gap
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder

        // 底部：增删 / 范围 / 动作
        let add = symbolButton("plus", tip: String(localized: "Add Rule"), action: #selector(addRule(_:)))
        removeButton = symbolButton("minus", tip: String(localized: "Remove Rule"), action: #selector(removeRules(_:)))
        duplicateButton = symbolButton("plus.square.on.square", tip: String(localized: "Duplicate Rule"), action: #selector(duplicateRules(_:)))
        scopePopup.controlSize = .small
        scopePopup.font = .systemFont(ofSize: 11)
        scopePopup.addItems(withTitles: [String(localized: "Whole Document"), String(localized: "Selection")])
        scopePopup.selectItem(at: UserDefaults.standard.bool(forKey: Self.scopeKey) ? 1 : 0)
        scopePopup.target = self
        scopePopup.action = #selector(scopeChanged(_:))
        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let highlight = NSButton(title: String(localized: "Highlight"), target: self, action: #selector(highlight(_:)))
        let replaceAll = NSButton(title: String(localized: "Replace All"), target: self, action: #selector(replaceAll(_:)))
        replaceAll.keyEquivalent = "\r"
        for button in [highlight, replaceAll] { button.controlSize = .small; button.font = .systemFont(ofSize: 11) }
        let scopeLabel = NSTextField(labelWithString: String(localized: "In"))
        scopeLabel.font = .systemFont(ofSize: 11)
        let bottomRow = NSStackView(views: [add, removeButton, duplicateButton, statusLabel, NSView(), scopeLabel, scopePopup, highlight, replaceAll])
        bottomRow.spacing = 6
        bottomRow.setCustomSpacing(12, after: duplicateButton)

        let stack = NSStackView(views: [topRow, scroll, bottomRow])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let container = NSView()
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            topRow.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -24),
            scroll.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -24),
            bottomRow.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -24),
            setPopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 180),
        ])
        window.contentView = container
        updateButtons()
    }

    private func symbolButton(_ symbol: String, tip: String, action: Selector) -> NSButton {
        let button = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: tip) ?? NSImage(), target: self, action: action)
        button.bezelStyle = .smallSquare
        button.controlSize = .small
        button.toolTip = tip
        button.widthAnchor.constraint(equalToConstant: 26).isActive = true
        return button
    }

    // MARK: 规则组

    private func loadInitialSet() {
        let store = ReplaceRuleStore.shared
        var names = store.names()
        if names.isEmpty {
            // 第一次打开：放一个示例规则组
            let sample = ReplaceRuleSet(rules: [
                ReplaceRule(find: "[ \\t]+$", replace: "", usesRegex: true, comment: String(localized: "Trailing whitespace")),
                ReplaceRule(find: "\\n{3,}", replace: "\\n\\n", usesRegex: true, comment: String(localized: "At most one blank line")),
                ReplaceRule(isEnabled: false, find: "“|”", replace: "\"", usesRegex: true, comment: String(localized: "Straight quotes")),
            ])
            try? store.save(sample, as: String(localized: "Cleanup"))
            names = store.names()
        }
        let saved = UserDefaults.standard.string(forKey: Self.currentSetKey)
        open(set: saved.flatMap { names.contains($0) ? $0 : nil } ?? names.first ?? String(localized: "Untitled"))
    }

    private func reloadSetPopup() {
        setPopup.removeAllItems()
        var names = ReplaceRuleStore.shared.names()
        if !names.contains(setName) { names.append(setName) }
        setPopup.addItems(withTitles: names)
        setPopup.selectItem(withTitle: setName)
    }

    private func open(set name: String) {
        flushSave()
        setName = name
        rules = ReplaceRuleStore.shared.load(name)?.rules ?? []
        if rules.isEmpty { rules = [ReplaceRule()] }
        counts = []
        errors = [:]
        UserDefaults.standard.set(name, forKey: Self.currentSetKey)
        reloadSetPopup()
        table.reloadData()
        statusLabel.stringValue = ""
        updateButtons()
        EditorViewController.current?.clearMultipleReplaceHighlights()
    }

    /// 改动后稍等再写文件
    private func rulesDidChange(reload: Bool = true) {
        counts = []
        errors = [:]
        statusLabel.stringValue = ""
        if reload { table.reloadData() }
        updateButtons()
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.flushSave() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    private func flushSave() {
        saveWork?.cancel()
        saveWork = nil
        guard !setName.isEmpty else { return }
        do {
            try ReplaceRuleStore.shared.save(ReplaceRuleSet(rules: rules), as: setName)
        } catch {
            statusLabel.stringValue = error.localizedDescription
        }
    }

    @objc private func selectSet(_ sender: Any?) {
        guard let name = setPopup.titleOfSelectedItem, name != setName else { return }
        open(set: name)
    }

    @objc private func newSet(_ sender: Any?) {
        flushSave()
        let name = ReplaceRuleStore.shared.uniqueName(String(localized: "Untitled"))
        try? ReplaceRuleStore.shared.save(ReplaceRuleSet(rules: [ReplaceRule()]), as: name)
        open(set: name)
    }

    @objc private func duplicateSet(_ sender: Any?) {
        flushSave()
        let name = ReplaceRuleStore.shared.uniqueName(String(localized: "\(setName) copy"))
        try? ReplaceRuleStore.shared.save(ReplaceRuleSet(rules: rules), as: name)
        open(set: name)
    }

    @objc private func renameSet(_ sender: Any?) {
        guard let window else { return }
        flushSave()
        let alert = NSAlert()
        alert.messageText = String(localized: "Rename Rule Set")
        let field = NSTextField(string: setName)
        field.frame = NSRect(x: 0, y: 0, width: 240, height: 22)
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "Rename"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            let name = ReplaceRuleStore.sanitized(field.stringValue)
            guard !name.isEmpty, name != self.setName else { return }
            guard !ReplaceRuleStore.shared.exists(name) else {
                self.statusLabel.stringValue = String(localized: "A rule set named “\(name)” already exists")
                return
            }
            do {
                try ReplaceRuleStore.shared.rename(self.setName, to: name)
                self.open(set: name)
            } catch {
                self.statusLabel.stringValue = error.localizedDescription
            }
        }
    }

    @objc private func deleteSet(_ sender: Any?) {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = String(localized: "Delete the rule set “\(setName)”?")
        alert.informativeText = String(localized: "The file is moved to the Trash.")
        alert.addButton(withTitle: String(localized: "Delete"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            self.saveWork?.cancel()
            try? ReplaceRuleStore.shared.delete(self.setName)
            let names = ReplaceRuleStore.shared.names()
            if let first = names.first {
                self.open(set: first)
            } else {
                self.setName = ""
                self.newSet(nil)
            }
        }
    }

    @objc private func importSet(_ sender: Any?) {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = true
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK else { return }
            var last: String?
            var failed: [String] = []
            for url in panel.urls {
                guard let data = try? Data(contentsOf: url), let set = try? ReplaceRuleSet.decode(data) else {
                    failed.append(url.lastPathComponent)
                    continue
                }
                let name = ReplaceRuleStore.shared.uniqueName(ReplaceRuleStore.sanitized(url.deletingPathExtension().lastPathComponent))
                try? ReplaceRuleStore.shared.save(set, as: name)
                last = name
            }
            if let last { self.open(set: last) }
            if !failed.isEmpty {
                self.statusLabel.stringValue = String(localized: "Not a rule set: \(failed.joined(separator: ", "))")
            }
        }
    }

    @objc private func exportSet(_ sender: Any?) {
        guard let window else { return }
        flushSave()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = setName + ".json"
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            do {
                try ReplaceRuleSet(rules: self.rules).encoded().write(to: url, options: .atomic)
            } catch {
                self.statusLabel.stringValue = error.localizedDescription
            }
        }
    }

    @objc private func revealSets(_ sender: Any?) {
        flushSave()
        let url = ReplaceRuleStore.shared.directory.appendingPathComponent(setName).appendingPathExtension("json")
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    // MARK: 规则编辑

    @objc private func addRule(_ sender: Any?) {
        let index = (table.selectedRowIndexes.last.map { $0 + 1 }) ?? rules.count
        rules.insert(ReplaceRule(), at: index)
        rulesDidChange()
        table.selectRowIndexes([index], byExtendingSelection: false)
        table.editColumn(table.column(withIdentifier: .init(Column.find.rawValue)), row: index, with: nil, select: true)
    }

    @objc private func removeRules(_ sender: Any?) {
        let selected = table.selectedRowIndexes
        guard !selected.isEmpty else { return }
        window?.makeFirstResponder(table)
        for index in selected.reversed() { rules.remove(at: index) }
        if rules.isEmpty { rules = [ReplaceRule()] }
        rulesDidChange()
    }

    @objc private func duplicateRules(_ sender: Any?) {
        let selected = table.selectedRowIndexes
        guard let last = selected.last else { return }
        window?.makeFirstResponder(table)
        let copies = selected.map { rules[$0] }
        rules.insert(contentsOf: copies, at: last + 1)
        rulesDidChange()
        table.selectRowIndexes(IndexSet((last + 1)..<(last + 1 + copies.count)), byExtendingSelection: false)
    }

    @objc private func toggleCell(_ sender: NSButton) {
        let row = table.row(for: sender)
        guard rules.indices.contains(row), let identifier = sender.identifier?.rawValue, let column = Column(rawValue: identifier) else { return }
        let on = sender.state == .on
        switch column {
        case .enabled: rules[row].isEnabled = on
        case .regex: rules[row].usesRegex = on
        case .ignoreCase: rules[row].ignoresCase = on
        case .wholeWord: rules[row].wholeWord = on
        default: return
        }
        rulesDidChange(reload: false)
        table.reloadData(forRowIndexes: [row], columnIndexes: IndexSet(integersIn: 0..<table.numberOfColumns))
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        guard let field = obj.object as? NSTextField else { return }
        let row = table.row(for: field)
        guard rules.indices.contains(row), let identifier = field.identifier?.rawValue, let column = Column(rawValue: identifier) else { return }
        switch column {
        case .find: guard rules[row].find != field.stringValue else { return }; rules[row].find = field.stringValue
        case .replace: guard rules[row].replace != field.stringValue else { return }; rules[row].replace = field.stringValue
        case .comment: guard rules[row].comment != field.stringValue else { return }; rules[row].comment = field.stringValue
        default: return
        }
        rulesDidChange(reload: false)
    }

    private func updateButtons() {
        let hasSelection = !table.selectedRowIndexes.isEmpty
        removeButton?.isEnabled = hasSelection
        duplicateButton?.isEnabled = hasSelection
    }

    @objc private func scopeChanged(_ sender: Any?) {
        UserDefaults.standard.set(scopePopup.indexOfSelectedItem == 1, forKey: Self.scopeKey)
    }

    // MARK: 执行

    private var inSelection: Bool { scopePopup.indexOfSelectedItem == 1 }

    /// 先结束表格里正在进行的编辑，让规则是最新的
    private func commitEditing() {
        if table.editedRow >= 0 { window?.makeFirstResponder(table) }
    }

    private func targetEditor() -> EditorViewController? {
        guard let editor = EditorViewController.current else {
            statusLabel.stringValue = String(localized: "No document is open")
            NSSound.beep()
            return nil
        }
        if inSelection, !editor.hasSelection {
            statusLabel.stringValue = String(localized: "Nothing is selected in the document")
            NSSound.beep()
            return nil
        }
        return editor
    }

    @objc private func highlight(_ sender: Any?) {
        commitEditing()
        guard let editor = targetEditor() else { return }
        let result = editor.previewMultipleReplace(rules, inSelection: inSelection)
        counts = result.counts
        errors = result.errors
        let total = counts.compactMap { $0 }.reduce(0, +)
        statusLabel.stringValue = errors.isEmpty
            ? String(localized: "\(total) matches")
            : String(localized: "\(total) matches · rules with errors: \(errors.count)")
        table.reloadData()
    }

    @objc private func replaceAll(_ sender: Any?) {
        commitEditing()
        guard let editor = targetEditor() else { return }
        guard editor.textView.isEditable else { NSSound.beep(); return }
        let outcome = editor.performMultipleReplace(rules, inSelection: inSelection)
        counts = outcome.counts
        errors = outcome.errors
        let total = counts.compactMap { $0 }.reduce(0, +)
        if !errors.isEmpty {
            statusLabel.stringValue = String(localized: "Replaced \(total) · skipped rules with errors: \(errors.count)")
        } else {
            statusLabel.stringValue = outcome.result == nil ? String(localized: "No matches") : String(localized: "Replaced \(total)")
        }
        table.reloadData()
    }


    // MARK: NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        commitEditing()
        flushSave()
        EditorViewController.current?.clearMultipleReplaceHighlights()
    }

    // MARK: 表格

    func numberOfRows(in tableView: NSTableView) -> Int { rules.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let identifier = tableColumn?.identifier.rawValue, let column = Column(rawValue: identifier) else { return nil }
        let rule = rules[row]
        switch column {
        case .enabled, .regex, .ignoreCase, .wholeWord:
            let value: Bool = [.enabled: rule.isEnabled, .regex: rule.usesRegex, .ignoreCase: rule.ignoresCase, .wholeWord: rule.wholeWord][column]!
            let box = NSButton(checkboxWithTitle: "", target: self, action: #selector(toggleCell(_:)))
            box.identifier = .init(identifier)
            box.state = value ? .on : .off
            box.controlSize = .small
            let cell = NSView()
            box.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(box)
            NSLayoutConstraint.activate([box.centerXAnchor.constraint(equalTo: cell.centerXAnchor),
                                         box.centerYAnchor.constraint(equalTo: cell.centerYAnchor)])
            return cell
        case .count:
            let label = NSTextField(labelWithString: "")
            label.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
            label.alignment = .right
            if let error = errors[row] {
                label.stringValue = String(localized: "Error")
                label.textColor = .systemRed
                label.toolTip = error
            } else if counts.indices.contains(row), let count = counts[row] {
                label.stringValue = "\(count)"
                label.textColor = count == 0 ? .tertiaryLabelColor : .labelColor
            }
            let cell = NSTableCellView()
            label.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(label)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
                label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
            return cell
        case .find, .replace, .comment:
            let field = NSTextField(string: column == .find ? rule.find : column == .replace ? rule.replace : rule.comment)
            field.identifier = .init(identifier)
            field.isBordered = false
            field.drawsBackground = false
            field.focusRingType = .none
            field.font = column == .comment ? .systemFont(ofSize: 11) : .monospacedSystemFont(ofSize: 11, weight: .regular)
            field.lineBreakMode = .byTruncatingTail
            field.cell?.usesSingleLineMode = true
            field.delegate = self
            if column == .find, let error = errors[row] {
                field.textColor = .systemRed
                field.toolTip = error
            } else if !rule.isEnabled {
                field.textColor = .tertiaryLabelColor
            }
            if column == .comment { field.textColor = rule.isEnabled ? .secondaryLabelColor : .tertiaryLabelColor }
            // 单行文字在行里垂直居中
            let cell = NSTableCellView()
            field.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(field)
            cell.textField = field
            NSLayoutConstraint.activate([
                field.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                field.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
                field.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
            return cell
        }
    }

    func tableViewSelectionDidChange(_ notification: Notification) { updateButtons() }

    // 拖动排序
    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        let item = NSPasteboardItem()
        item.setString(String(row), forType: Self.rowType)
        return item
    }

    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int,
                   proposedDropOperation dropOperation: NSTableView.DropOperation) -> NSDragOperation {
        guard info.draggingSource as? NSTableView === table else { return [] }
        tableView.setDropRow(row, dropOperation: .above)
        return .move
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int,
                   dropOperation: NSTableView.DropOperation) -> Bool {
        let rows = (info.draggingPasteboard.pasteboardItems ?? []).compactMap { $0.string(forType: Self.rowType).flatMap(Int.init) }
        guard !rows.isEmpty else { return false }
        let moving = IndexSet(rows)
        let target = row - moving.filter { $0 < row }.count
        let moved = moving.map { rules[$0] }
        for index in moving.reversed() { rules.remove(at: index) }
        rules.insert(contentsOf: moved, at: target)
        rulesDidChange()
        table.selectRowIndexes(IndexSet(target..<(target + moved.count)), byExtendingSelection: false)
        return true
    }
}
