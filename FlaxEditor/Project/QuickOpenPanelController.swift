import AppKit

private final class QuickOpenPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// ⌘P 快速打开：顶部输入框 + 结果列表，模糊匹配项目文件
final class QuickOpenPanelController: NSObject, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate {
    private struct Item {
        let path: String
        let indices: [Int]
    }

    private static let maxResults = 200

    private let panel: QuickOpenPanel
    private let field = NSTextField()
    private let tableView = NSTableView()
    private let statusLabel = NSTextField(labelWithString: "")
    private let onOpen: (String) -> Void
    private var items: [Item] = []

    /// 项目文件（相对路径）；nil 表示仍在扫描
    var files: [String]? {
        didSet { updateResults() }
    }

    init(onOpen: @escaping (String) -> Void) {
        self.onOpen = onOpen
        panel = QuickOpenPanel(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 340),
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered, defer: true
        )
        super.init()

        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovable = false
        panel.hidesOnDeactivate = true
        panel.delegate = self
        [.closeButton, .miniaturizeButton, .zoomButton].forEach { panel.standardWindowButton($0)?.isHidden = true }

        field.placeholderString = "按文件名查找"
        field.font = .systemFont(ofSize: 14)
        field.bezelStyle = .roundedBezel
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.delegate = self

        let column = NSTableColumn(identifier: .init("path"))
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
        tableView.doubleAction = #selector(openSelected)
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

    func show(attachedTo window: NSWindow) {
        let frame = window.frame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.maxY - size.height - 70))
        if panel.parent == nil { window.addChildWindow(panel, ordered: .above) }
        field.stringValue = ""
        updateResults()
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

    // MARK: 匹配

    private func updateResults() {
        guard let files else {
            items = []
            statusLabel.stringValue = "正在扫描文件…"
            tableView.reloadData()
            return
        }
        let query = field.stringValue
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            items = files.prefix(Self.maxResults).map { Item(path: $0, indices: []) }
        } else {
            var scored: [(Item, Int)] = []
            for path in files {
                if let result = FuzzyMatch.score(query: query, path: path) {
                    scored.append((Item(path: path, indices: result.indices), result.score))
                }
            }
            scored.sort { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.path.count < $1.0.path.count }
            items = scored.prefix(Self.maxResults).map(\.0)
        }
        statusLabel.stringValue = "\(files.count) 个文件"
        tableView.reloadData()
        if !items.isEmpty {
            tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            tableView.scrollRowToVisible(0)
        }
    }

    func controlTextDidChange(_ obj: Notification) {
        updateResults()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.moveUp(_:)):
            moveSelection(by: -1)
        case #selector(NSResponder.moveDown(_:)):
            moveSelection(by: 1)
        case #selector(NSResponder.insertNewline(_:)):
            openSelected()
        case #selector(NSResponder.cancelOperation(_:)):
            close()
        default:
            return false
        }
        return true
    }

    private func moveSelection(by delta: Int) {
        guard !items.isEmpty else { return }
        let row = min(max(tableView.selectedRow + delta, 0), items.count - 1)
        tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        tableView.scrollRowToVisible(row)
    }

    @objc private func openSelected() {
        let row = tableView.selectedRow
        guard items.indices.contains(row) else { return }
        let path = items[row].path
        close()
        onOpen(path)
    }

    // MARK: 表格

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("QuickOpenCell")
        let label: NSTextField
        if let reused = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTextField {
            label = reused
        } else {
            label = NSTextField(labelWithString: "")
            label.identifier = identifier
            label.lineBreakMode = .byTruncatingMiddle
        }
        label.attributedStringValue = Self.title(for: items[row]).truncating(.byTruncatingMiddle)
        return label
    }

    /// 「文件名  所在目录」，文件名中命中的字符加粗
    private static func title(for item: Item) -> NSAttributedString {
        let chars = Array(item.path)
        let nameStart = (chars.lastIndex(of: "/").map { $0 + 1 }) ?? 0
        let hits = Set(item.indices)

        let result = NSMutableAttributedString()
        let normal: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.labelColor]
        let bold: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 13), .foregroundColor: NSColor.labelColor]
        for index in nameStart..<chars.count {
            result.append(NSAttributedString(string: String(chars[index]), attributes: hits.contains(index) ? bold : normal))
        }
        if nameStart > 1 {
            let directory = String(chars[0..<(nameStart - 1)])
            result.append(NSAttributedString(string: "   " + directory, attributes: [
                .font: NSFont.systemFont(ofSize: 11),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]))
        }
        return result
    }
}
