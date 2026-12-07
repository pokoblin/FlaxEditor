import AppKit
import EditorCore

/// 可输入筛选的字体族下拉框：输入即按名字筛选（不区分大小写、可中间匹配），↑↓ 移动、回车选中、Esc 取消；
/// 列表行复用，只为看得见的行创建该字体本身的预览字体
final class FontFamilyPicker: NSView, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    /// 第一项：系统等宽字体（值为 nil）
    static let systemTitle = "系统等宽字体（SF Mono）"

    /// 选中后回调；nil 表示系统等宽字体
    var onSelect: ((String?) -> Void)?

    /// 可选的字体族
    var families: [String] = [] {
        didSet { if isListVisible { applyFilter() } }
    }

    /// 当前字体族（nil 为系统等宽字体）
    var selection: String? {
        didSet { if !isEditing { field.stringValue = selection ?? Self.systemTitle } }
    }

    let field = NSTextField()
    private let arrow = NSButton()
    private var shown: [String?] = []
    private let table = NSTableView()
    private var listWindow: NSWindow?
    private var previewFonts: [String: NSFont] = [:]
    private var isEditing = false

    private var isListVisible: Bool { listWindow?.isVisible == true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        field.delegate = self
        field.placeholderString = "输入字体名筛选"
        field.lineBreakMode = .byTruncatingTail
        field.cell?.isScrollable = true
        field.translatesAutoresizingMaskIntoConstraints = false

        arrow.bezelStyle = .smallSquare
        arrow.isBordered = false
        arrow.image = NSImage(systemSymbolName: "chevron.up.chevron.down", accessibilityDescription: "显示字体列表")
        arrow.imageScaling = .scaleProportionallyDown
        arrow.target = self
        arrow.action = #selector(toggleList(_:))
        arrow.translatesAutoresizingMaskIntoConstraints = false
        arrow.refusesFirstResponder = true

        addSubview(field)
        addSubview(arrow)
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: leadingAnchor),
            field.topAnchor.constraint(equalTo: topAnchor),
            field.bottomAnchor.constraint(equalTo: bottomAnchor),
            field.trailingAnchor.constraint(equalTo: trailingAnchor),
            arrow.trailingAnchor.constraint(equalTo: field.trailingAnchor, constant: -3),
            arrow.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            arrow.widthAnchor.constraint(equalToConstant: 16),
            arrow.heightAnchor.constraint(equalToConstant: 16),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { hideList() }
        super.viewWillMove(toWindow: newWindow)
    }

    // MARK: 列表窗口

    private func makeListWindow() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 280, height: 260), styleMask: [.borderless], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.hasShadow = true
        window.backgroundColor = .clear
        window.isOpaque = false

        let background = NSVisualEffectView()
        background.material = .menu
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 6
        background.layer?.masksToBounds = true

        let column = NSTableColumn(identifier: .init("family"))
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 22
        table.style = .plain
        table.backgroundColor = .clear
        table.intercellSpacing = NSSize(width: 0, height: 0)
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(tableClicked(_:))
        table.refusesFirstResponder = true

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        scroll.frame = background.bounds.insetBy(dx: 0, dy: 4)
        scroll.autoresizingMask = [.width, .height]
        background.addSubview(scroll)
        window.contentView = background
        return window
    }

    @objc private func toggleList(_ sender: Any?) {
        if isListVisible {
            hideList()
        } else {
            window?.makeFirstResponder(field)
            showList(filtering: false)
        }
    }

    private func showList(filtering: Bool) {
        guard let parent = window else { return }
        let listWindow = self.listWindow ?? makeListWindow()
        self.listWindow = listWindow
        applyFilter(query: filtering ? field.stringValue : "")
        let rows = CGFloat(min(max(shown.count, 1), 14))
        let height = rows * table.rowHeight + 8
        let anchor = convert(bounds, to: nil)
        let screenRect = parent.convertToScreen(anchor)
        let frame = NSRect(x: screenRect.minX, y: screenRect.minY - height - 2, width: max(screenRect.width, 260), height: height)
        listWindow.setFrame(frame, display: false)
        if listWindow.parent == nil { parent.addChildWindow(listWindow, ordered: .above) }
        listWindow.orderFront(nil)
        if !filtering, let index = shown.firstIndex(of: selection) {
            selectRow(index)
        }
    }

    private func hideList() {
        guard let listWindow else { return }
        listWindow.parent?.removeChildWindow(listWindow)
        listWindow.orderOut(nil)
    }

    private func applyFilter(query: String? = nil) {
        let query = query ?? field.stringValue
        let all: [String?] = [nil] + families
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            shown = all
        } else {
            var matched: [String?] = FontFamilyFilter.filter(families, query: query)
            let systemMatches = FontFamilyFilter.filter([Self.systemTitle, "SF Mono", "System"], query: query)
            if !systemMatches.isEmpty, !matched.contains("SF Mono") { matched.insert(nil, at: 0) }
            shown = matched
        }
        table.reloadData()
        if !shown.isEmpty { selectRow(0) }
        if let listWindow, listWindow.isVisible {
            let rows = CGFloat(min(max(shown.count, 1), 14))
            var frame = listWindow.frame
            let height = rows * table.rowHeight + 8
            frame.origin.y += frame.height - height
            frame.size.height = height
            listWindow.setFrame(frame, display: true)
        }
    }

    private func selectRow(_ index: Int) {
        guard shown.indices.contains(index) else { return }
        table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        table.scrollRowToVisible(index)
    }

    @objc private func tableClicked(_ sender: Any?) {
        commit(row: table.clickedRow)
    }

    private func commit(row: Int) {
        guard shown.indices.contains(row) else { return }
        let family = shown[row]
        hideList()
        isEditing = false
        selection = family
        field.stringValue = family ?? Self.systemTitle
        window?.makeFirstResponder(nil)
        onSelect?(family)
    }

    private func cancel() {
        hideList()
        isEditing = false
        field.stringValue = selection ?? Self.systemTitle
        field.currentEditor()?.selectAll(nil)
    }

    // MARK: 输入

    func controlTextDidBeginEditing(_ obj: Notification) {
        isEditing = true
    }

    func controlTextDidChange(_ obj: Notification) {
        isEditing = true
        if isListVisible { applyFilter() } else { showList(filtering: true) }
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        // 点列表时文本框会先结束编辑；稍后再收起，让点击先生效
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window?.firstResponder !== self.field.currentEditor() else { return }
            self.hideList()
            self.isEditing = false
            self.field.stringValue = self.selection ?? Self.systemTitle
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.moveUp(_:)):
            guard isListVisible else {
                showList(filtering: false)
                return true
            }
            let delta = selector == #selector(NSResponder.moveDown(_:)) ? 1 : -1
            selectRow(min(max(table.selectedRow + delta, 0), shown.count - 1))
            return true
        case #selector(NSResponder.insertNewline(_:)):
            if isListVisible, table.selectedRow >= 0 {
                commit(row: table.selectedRow)
            } else if let index = shown.firstIndex(where: { ($0 ?? Self.systemTitle).caseInsensitiveCompare(field.stringValue) == .orderedSame }) {
                commit(row: index)
            } else {
                cancel()
            }
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            cancel()
            return true
        default:
            return false
        }
    }

    // MARK: 表格

    func numberOfRows(in tableView: NSTableView) -> Int { shown.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("FontRow")
        let field: NSTextField
        if let reused = tableView.makeView(withIdentifier: identifier, owner: nil) as? NSTextField {
            field = reused
        } else {
            field = NSTextField(labelWithString: "")
            field.identifier = identifier
            field.lineBreakMode = .byTruncatingTail
        }
        let family = shown[row]
        field.stringValue = "  " + (family ?? Self.systemTitle)
        field.font = family.map(previewFont) ?? .monospacedSystemFont(ofSize: 13, weight: .regular)
        return field
    }

    /// 用字体本身显示名字；符号类字体或取不到时用系统字体
    private func previewFont(_ family: String) -> NSFont {
        if let cached = previewFonts[family] { return cached }
        var font = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: 13) ?? .systemFont(ofSize: 13)
        if font.fontDescriptor.symbolicTraits.contains(NSFontDescriptor.SymbolicTraits(rawValue: UInt32(CTFontSymbolicTraits.traitColorGlyphs.rawValue)))
            || (font.coveredCharacterSet.isSuperset(of: CharacterSet(charactersIn: "AaZz")) == false) {
            font = .systemFont(ofSize: 13)
        }
        previewFonts[family] = font
        return font
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let rowView = NSTableRowView()
        rowView.isEmphasized = true
        return rowView
    }
}
