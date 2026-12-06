import AppKit

/// 面板中的一行：标题（可带加粗命中）+ 右侧说明（如快捷键）
struct PaletteRow {
    let title: NSAttributedString
    let detail: String?
}

private final class PalettePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// 顶部输入框 + 结果列表的浮动面板，快速打开与命令面板共用
final class PalettePanelController: NSObject, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate {
    /// 根据查询给出结果行
    var rowsProvider: (String) -> [PaletteRow] = { _ in [] }
    /// 底部状态文字
    var statusProvider: () -> String = { "" }
    /// 回车或双击选中某行
    var onChoose: (Int) -> Void = { _ in }

    private let panel: PalettePanel
    private let field = NSTextField()
    private let tableView = NSTableView()
    private let statusLabel = NSTextField(labelWithString: "")
    private var rows: [PaletteRow] = []

    var query: String { field.stringValue }

    init(placeholder: String) {
        panel = PalettePanel(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 340),
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered, defer: true
        )
        super.init()

        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovable = false
        panel.hidesOnDeactivate = true
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        [.closeButton, .miniaturizeButton, .zoomButton].forEach { panel.standardWindowButton($0)?.isHidden = true }

        field.placeholderString = placeholder
        field.font = .systemFont(ofSize: 14)
        field.bezelStyle = .roundedBezel
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.delegate = self

        let column = NSTableColumn(identifier: .init("row"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.rowSizeStyle = .custom
        tableView.rowHeight = 22
        tableView.intercellSpacing = NSSize(width: 0, height: 0)
        tableView.style = .plain
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(chooseSelected)
        tableView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle

        let scrollView = NSScrollView()
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false

        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor

        let background = NSVisualEffectView()
        background.material = .popover
        background.state = .active
        for view in [field, scrollView, statusLabel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            background.addSubview(view)
        }
        NSLayoutConstraint.activate([
            field.topAnchor.constraint(equalTo: background.topAnchor, constant: 10),
            field.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 10),
            field.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -10),
            scrollView.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 6),
            scrollView.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 4),
            scrollView.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -4),
            scrollView.bottomAnchor.constraint(equalTo: statusLabel.topAnchor, constant: -4),
            statusLabel.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 12),
            statusLabel.bottomAnchor.constraint(equalTo: background.bottomAnchor, constant: -6),
        ])
        panel.contentView = background
    }

    // MARK: 显示 / 关闭

    /// 显示在窗口上方居中；没有窗口时显示在屏幕上方
    func show(attachedTo window: NSWindow?) {
        let size = panel.frame.size
        if let window {
            let frame = window.frame
            panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.maxY - size.height - 70))
            if panel.parent == nil { window.addChildWindow(panel, ordered: .above) }
        } else if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.midX - size.width / 2, y: screen.maxY - size.height - 120))
        }
        field.stringValue = ""
        reload()
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
    }

    func close() {
        guard panel.isVisible else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        close()
    }

    /// 按当前查询重新计算结果
    func reload() {
        rows = rowsProvider(field.stringValue)
        statusLabel.stringValue = statusProvider()
        tableView.reloadData()
        if !rows.isEmpty {
            tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            tableView.scrollRowToVisible(0)
        }
    }

    /// 选中某一行（如大纲中光标所在项）
    func select(row: Int) {
        guard rows.indices.contains(row) else { return }
        tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        tableView.scrollRowToVisible(row)
    }

    // MARK: 输入

    func controlTextDidChange(_ obj: Notification) {
        reload()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.moveUp(_:)):
            moveSelection(by: -1)
        case #selector(NSResponder.moveDown(_:)):
            moveSelection(by: 1)
        case #selector(NSResponder.insertNewline(_:)):
            chooseSelected()
        case #selector(NSResponder.cancelOperation(_:)):
            close()
        default:
            return false
        }
        return true
    }

    private func moveSelection(by delta: Int) {
        guard !rows.isEmpty else { return }
        let row = min(max(tableView.selectedRow + delta, 0), rows.count - 1)
        tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        tableView.scrollRowToVisible(row)
    }

    @objc private func chooseSelected() {
        let row = tableView.selectedRow
        guard rows.indices.contains(row) else { return }
        close()
        onChoose(row)
    }

    // MARK: 表格

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("PaletteCell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? PaletteCellView ?? PaletteCellView(identifier: identifier)
        cell.configure(rows[row])
        return cell
    }

    /// 在名称中把命中的字符加粗
    static func highlighted(_ text: String, indices: Set<Int>, fontSize: CGFloat = 13) -> NSMutableAttributedString {
        let result = NSMutableAttributedString()
        let normal: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: fontSize), .foregroundColor: NSColor.labelColor]
        let bold: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: fontSize), .foregroundColor: NSColor.labelColor]
        for (index, char) in text.enumerated() {
            result.append(NSAttributedString(string: String(char), attributes: indices.contains(index) ? bold : normal))
        }
        return result
    }
}

private final class PaletteCellView: NSTableCellView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let detailLabel = NSTextField(labelWithString: "")

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        detailLabel.font = .systemFont(ofSize: 12)
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.alignment = .right
        detailLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for view in [titleLabel, detailLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            detailLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 8),
            detailLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            detailLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ row: PaletteRow) {
        titleLabel.attributedStringValue = row.title.truncating(.byTruncatingMiddle)
        detailLabel.stringValue = row.detail ?? ""
    }
}

extension NSAttributedString {
    /// 富文本默认按词折行，单行标签里需要显式指定截断方式
    func truncating(_ mode: NSLineBreakMode) -> NSAttributedString {
        let copy = NSMutableAttributedString(attributedString: self)
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = mode
        copy.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: copy.length))
        return copy
    }
}
