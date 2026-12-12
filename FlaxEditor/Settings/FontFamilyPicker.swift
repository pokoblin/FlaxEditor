import AppKit
import EditorCore

/// 字体选择按钮：显示当前字体族（用该字体本身渲染），点击弹出带搜索框的字体列表
final class FontFamilyPicker: NSButton {
    static let systemTitle = String(localized: "System Monospaced (SF Mono)")

    /// 选中后回调；nil 表示默认字体（nilTitle）
    var onSelect: ((String?) -> Void)?
    /// 列表第一项（nil）的名字
    let nilTitle: String

    /// 当前字体族（nil 为系统等宽字体）
    var selection: String? {
        didSet { if selection != oldValue { updateTitle() } }
    }

    /// 提示里显示在字体名前面的说明（工具条上没有标签时用）
    var toolTipLabel: String? {
        didSet { updateTitle() }
    }

    /// 按钮文字的颜色
    var titleColor: NSColor = .controlTextColor {
        didSet { updateTitle(); contentTintColor = titleColor }
    }

    /// 按钮文字的字号
    var titleFontSize: CGFloat = NSFont.systemFontSize {
        didSet { updateTitle() }
    }

    private lazy var popover: NSPopover = {
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = false
        popover.contentViewController = list
        return popover
    }()

    private lazy var list: FontListViewController = {
        let list = FontListViewController(nilTitle: nilTitle, monospacedOnlyKey: monospacedOnlyKey,
                                          monospacedOnlyDefault: monospacedOnlyDefault)
        list.onSelect = { [weak self] family in
            guard let self else { return }
            self.popover.performClose(nil)
            self.selection = family
            self.onSelect?(family)
        }
        list.onCancel = { [weak self] in self?.popover.performClose(nil) }
        return list
    }()

    private let monospacedOnlyKey: String
    private let monospacedOnlyDefault: Bool

    /// nilTitle：默认字体的名字；monospacedOnlyKey、monospacedOnlyDefault：“只列出等宽字体”记在哪个键、默认是否勾选
    init(nilTitle: String = FontFamilyPicker.systemTitle, monospacedOnlyKey: String = FontListViewController.monospacedOnlyKey,
         monospacedOnlyDefault: Bool = true) {
        self.nilTitle = nilTitle
        self.monospacedOnlyKey = monospacedOnlyKey
        self.monospacedOnlyDefault = monospacedOnlyDefault
        super.init(frame: .zero)
        bezelStyle = .push
        setButtonType(.momentaryPushIn)
        image = NSImage(systemSymbolName: "chevron.up.chevron.down", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 9, weight: .semibold))
        imagePosition = .imageTrailing
        imageHugsTitle = false
        alignment = .left
        lineBreakMode = .byTruncatingTail
        target = self
        action = #selector(showList(_:))
        updateTitle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func updateTitle() {
        let name = selection ?? nilTitle
        let font = selection.map { FontListViewController.previewFont($0, size: titleFontSize) }
            ?? .systemFont(ofSize: titleFontSize)
        attributedTitle = NSAttributedString(string: name, attributes: [.font: font, .foregroundColor: titleColor])
        toolTip = toolTipLabel.map { $0 + "\n" + name } ?? name
    }

    @objc func showList(_ sender: Any?) {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        list.current = selection
        popover.show(relativeTo: bounds, of: self, preferredEdge: .maxY)
    }

    var isListShown: Bool { popover.isShown }
}

/// 弹出框里的字体列表：顶部搜索、可滚动列表（行复用、只渲染可见行）、底部「只列出等宽字体」
final class FontListViewController: NSViewController, NSSearchFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    var onSelect: ((String?) -> Void)?
    var onCancel: (() -> Void)?
    /// 打开时的当前字体（高亮并滚到可见）
    var current: String?

    private let searchField = NSSearchField()
    private let table = NSTableView()
    private let statusLabel = NSTextField(labelWithString: "")
    private let monospacedOnly = NSButton(checkboxWithTitle: String(localized: "Monospaced fonts only"), target: nil, action: nil)
    private var candidates: [String?] = []
    private(set) var shown: [String?] = []
    private let nilTitle: String
    private let monospacedOnlyKey: String
    private let monospacedOnlyDefault: Bool

    static let monospacedOnlyKey = "fontPickerMonospacedOnly"

    init(nilTitle: String, monospacedOnlyKey: String, monospacedOnlyDefault: Bool) {
        self.nilTitle = nilTitle
        self.monospacedOnlyKey = monospacedOnlyKey
        self.monospacedOnlyDefault = monospacedOnlyDefault
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    private static var previewFonts: [String: NSFont] = [:]

    /// 用字体本身显示名字；取不到或字体不含拉丁字母时用系统字体
    static func previewFont(_ family: String, size: CGFloat = 13) -> NSFont {
        let key = "\(family)|\(size)"
        if let cached = previewFonts[key] { return cached }
        var font = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size) ?? .systemFont(ofSize: size)
        if !font.coveredCharacterSet.isSuperset(of: CharacterSet(charactersIn: "AaZz")) {
            font = .systemFont(ofSize: size)
        }
        previewFonts[key] = font
        return font
    }

    override func loadView() {
        searchField.placeholderString = String(localized: "Search Fonts…")
        searchField.delegate = self
        searchField.sendsSearchStringImmediately = true
        searchField.translatesAutoresizingMaskIntoConstraints = false

        let column = NSTableColumn(identifier: .init("family"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 24
        table.style = .inset
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(rowClicked(_:))
        table.refusesFirstResponder = true

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.textColor = .secondaryLabelColor
        statusLabel.alignment = .center
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        monospacedOnly.controlSize = .small
        monospacedOnly.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        monospacedOnly.state = (UserDefaults.standard.object(forKey: monospacedOnlyKey) as? Bool ?? monospacedOnlyDefault) ? .on : .off
        monospacedOnly.target = self
        monospacedOnly.action = #selector(monospacedOnlyChanged(_:))
        monospacedOnly.translatesAutoresizingMaskIntoConstraints = false

        let root = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 360))
        for subview in [searchField, scroll, statusLabel, monospacedOnly] { root.addSubview(subview) }
        NSLayoutConstraint.activate([
            root.widthAnchor.constraint(equalToConstant: 280),
            root.heightAnchor.constraint(equalToConstant: 360),
            searchField.topAnchor.constraint(equalTo: root.topAnchor, constant: 10),
            searchField.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 10),
            searchField.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -10),
            scroll.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 6),
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: monospacedOnly.topAnchor, constant: -6),
            statusLabel.centerXAnchor.constraint(equalTo: scroll.centerXAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: scroll.centerYAnchor),
            monospacedOnly.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            monospacedOnly.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -9),
        ])
        view = root
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        searchField.stringValue = ""
        reloadCandidates()
        if FontCatalog.shared.families == nil {
            FontCatalog.shared.load { [weak self] _ in self?.reloadCandidates() }
        }
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(searchField)
        if let index = shown.firstIndex(of: current) { table.scrollRowToVisible(index) }
    }

    private func reloadCandidates() {
        guard let families = FontCatalog.shared.families else {
            candidates = []
            shown = []
            table.reloadData()
            statusLabel.stringValue = String(localized: "Loading…")
            statusLabel.isHidden = false
            return
        }
        let onlyMono = monospacedOnly.state == .on
        candidates = [nil] + families.filter { !onlyMono || $0.isMonospaced }.map(\.name)
        applyFilter(keepCurrent: true)
        warmPreviewFonts(candidates.compactMap { $0 }[...])
    }

    /// 空闲时分批预先创建列表里的预览字体，输入筛选时新露出的行不用现建字体
    private func warmPreviewFonts(_ names: ArraySlice<String>) {
        guard !names.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.view.window != nil else { return }
            for name in names.prefix(12) { _ = Self.previewFont(name) }
            self.warmPreviewFonts(names.dropFirst(12))
        }
    }

    private func applyFilter(keepCurrent: Bool = false) {
        let query = searchField.stringValue
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            shown = candidates
        } else {
            let names = candidates.compactMap { $0 }
            var matched: [String?] = FontFamilyFilter.filter(names, query: query)
            if !FontFamilyFilter.filter([nilTitle], query: query).isEmpty { matched.insert(nil, at: 0) }
            shown = matched
        }
        table.reloadData()
        statusLabel.stringValue = String(localized: "No matching fonts")
        statusLabel.isHidden = !shown.isEmpty
        select(keepCurrent ? (shown.firstIndex(of: current) ?? 0) : 0)
    }

    private func select(_ index: Int) {
        guard shown.indices.contains(index) else { return }
        table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        table.scrollRowToVisible(index)
    }

    @objc private func monospacedOnlyChanged(_ sender: NSButton) {
        UserDefaults.standard.set(sender.state == .on, forKey: monospacedOnlyKey)
        reloadCandidates()
        view.window?.makeFirstResponder(searchField)
    }

    @objc private func rowClicked(_ sender: Any?) {
        let row = table.clickedRow
        if shown.indices.contains(row) { onSelect?(shown[row]) }
    }

    // MARK: 搜索框

    func controlTextDidChange(_ obj: Notification) {
        applyFilter()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)):
            select(min(table.selectedRow + 1, shown.count - 1))
            return true
        case #selector(NSResponder.moveUp(_:)):
            select(max(table.selectedRow - 1, 0))
            return true
        case #selector(NSResponder.insertNewline(_:)):
            if shown.indices.contains(table.selectedRow) { onSelect?(shown[table.selectedRow]) }
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            onCancel?()
            return true
        default:
            return false
        }
    }

    // MARK: 列表

    func numberOfRows(in tableView: NSTableView) -> Int { shown.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("FontCell")
        let cell: NSTableCellView
        if let reused = tableView.makeView(withIdentifier: identifier, owner: nil) as? NSTableCellView {
            cell = reused
        } else {
            cell = NSTableCellView()
            cell.identifier = identifier
            let text = NSTextField(labelWithString: "")
            text.lineBreakMode = .byTruncatingTail
            text.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(text)
            cell.textField = text
            NSLayoutConstraint.activate([
                text.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                text.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -4),
                text.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
        }
        let family = shown[row]
        var font = family.map { Self.previewFont($0) } ?? .systemFont(ofSize: 13)
        if family == current { font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask) }
        cell.textField?.stringValue = family ?? nilTitle
        cell.textField?.font = font
        return cell
    }
}
