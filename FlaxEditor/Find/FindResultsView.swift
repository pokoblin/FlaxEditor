import AppKit
import EditorCore

/// 编辑区下方的「全部查找」结果列表：行号 + 上下文（命中加粗），单击跳转
final class FindResultsView: NSView, NSTableViewDataSource, NSTableViewDelegate {
    static let height: CGFloat = 170

    var onSelect: ((FindResult) -> Void)?
    var onClose: (() -> Void)?

    private let titleLabel = NSTextField(labelWithString: "")
    private let table = NSTableView()
    private var results: [FindResult] = []
    private var accent: NSColor = .labelColor

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        clipsToBounds = true

        titleLabel.font = .systemFont(ofSize: 11, weight: .medium)
        titleLabel.textColor = .secondaryLabelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        let close = NSButton(image: NSImage(systemSymbolName: "xmark", accessibilityDescription: String(localized: "Close")) ?? NSImage(),
                             target: self, action: #selector(close(_:)))
        close.isBordered = false
        close.symbolConfiguration = .init(pointSize: 10, weight: .medium)
        close.toolTip = String(localized: "Close")
        let header = NSStackView(views: [titleLabel, NSView(), close])
        header.edgeInsets = NSEdgeInsets(top: 0, left: 8, bottom: 0, right: 8)

        let lineColumn = NSTableColumn(identifier: .init("line"))
        lineColumn.width = 56
        lineColumn.minWidth = 40
        let textColumn = NSTableColumn(identifier: .init("text"))
        textColumn.width = 600
        table.addTableColumn(lineColumn)
        table.addTableColumn(textColumn)
        table.headerView = nil
        table.style = .plain
        table.rowHeight = 18
        table.intercellSpacing = NSSize(width: 6, height: 2)
        table.usesAlternatingRowBackgroundColors = true
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(rowClicked(_:))

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder

        for view in [header, scroll] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: topAnchor, constant: 1),
            header.leadingAnchor.constraint(equalTo: leadingAnchor),
            header.trailingAnchor.constraint(equalTo: trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: 24),
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: Self.height),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        dirtyRect.intersection(bounds).fill()
        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
    }

    func show(_ results: [FindResult], query: String, truncated: Bool, accent: NSColor) {
        self.results = results
        self.accent = accent
        let count = truncated ? "\(results.count)+" : "\(results.count)"
        titleLabel.stringValue = String(localized: "\(count) results for “\(query)”")
        table.reloadData()
        if !results.isEmpty { table.scrollRowToVisible(0) }
    }

    /// 选中与 range 对应的那一行（光标跳转后同步）
    func highlight(range: NSRange) {
        guard let row = results.firstIndex(where: { $0.range == range }) else { return }
        table.selectRowIndexes([row], byExtendingSelection: false)
        table.scrollRowToVisible(row)
    }

    @objc private func close(_ sender: Any?) { onClose?() }

    @objc private func rowClicked(_ sender: Any?) {
        let row = table.clickedRow >= 0 ? table.clickedRow : table.selectedRow
        guard results.indices.contains(row) else { return }
        onSelect?(results[row])
    }

    // 键盘上下移动时也跳转
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard NSApp.currentEvent?.type == .keyDown, results.indices.contains(table.selectedRow) else { return }
        onSelect?(results[table.selectedRow])
    }

    func numberOfRows(in tableView: NSTableView) -> Int { results.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let result = results[row]
        let field = NSTextField(labelWithString: "")
        field.lineBreakMode = .byTruncatingTail
        if tableColumn?.identifier.rawValue == "line" {
            field.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
            field.textColor = .secondaryLabelColor
            field.alignment = .right
            field.stringValue = "\(result.line):\(result.column)"
        } else {
            let font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
            let text = NSMutableAttributedString(string: result.context, attributes: [.font: font, .foregroundColor: NSColor.labelColor])
            if NSMaxRange(result.contextRange) <= text.length {
                text.addAttributes([.font: NSFont.monospacedSystemFont(ofSize: 11, weight: .bold), .backgroundColor: accent],
                                   range: result.contextRange)
            }
            field.attributedStringValue = text
        }
        return field
    }
}
