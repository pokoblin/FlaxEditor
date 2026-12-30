import AppKit
import EditorCore

/// 大纲项的图标与颜色
enum OutlineStyle {
    static func symbol(for kind: String) -> String {
        switch kind {
        case "function": return "function"
        case "type": return "cube"
        case "heading": return "number"
        case "mark": return "bookmark"
        case "key": return "key"
        default: return "circle.fill"
        }
    }

    static func color(for kind: String, theme: Theme) -> NSColor {
        switch kind {
        case "function": return theme.command
        case "type": return theme.type
        case "heading": return theme.keyword
        case "mark": return theme.comment
        case "key": return theme.attribute
        default: return theme.text
        }
    }

    static func image(for kind: String) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
        return NSImage(systemSymbolName: symbol(for: kind), accessibilityDescription: kind)?
            .withSymbolConfiguration(configuration)
    }
}

// MARK: - ⌃6 跳转面板

/// ⌃6：模糊搜索当前文档的大纲并跳转（复用 ⌘P 面板）
final class OutlinePaletteController {
    private struct Match {
        let index: Int
        let indices: Set<Int>
    }

    private let palette = PalettePanelController(placeholder: String(localized: "Go to symbol"))
    private var items: [OutlineItem] = []
    private var matches: [Match] = []
    private var lineNumber: (Int) -> Int = { _ in 0 }

    init(onChoose: @escaping (OutlineItem) -> Void) {
        palette.rowsProvider = { [unowned self] query in
            self.matches = self.match(query)
            let theme = EditorSettings.shared.theme
            return self.matches.map { match in
                let item = self.items[match.index]
                let title = NSMutableAttributedString(string: String(repeating: "    ", count: min(item.level, 6)))
                if let image = OutlineStyle.image(for: item.kind) {
                    let attachment = NSTextAttachment()
                    attachment.image = image.tinted(OutlineStyle.color(for: item.kind, theme: theme))
                    title.append(NSAttributedString(attachment: attachment))
                    title.append(NSAttributedString(string: " "))
                }
                title.append(PalettePanelController.highlighted(item.title, indices: match.indices))
                return PaletteRow(title: title, detail: String(localized: "Line \(self.lineNumber(item.range.location))"))
            }
        }
        palette.statusProvider = { [unowned self] in String(localized: "\(self.items.count) items") }
        palette.onChoose = { [unowned self] row in onChoose(self.items[self.matches[row].index]) }
    }

    func show(items: [OutlineItem], current: Int?, attachedTo window: NSWindow, lineNumber: @escaping (Int) -> Int) {
        self.items = items
        self.lineNumber = lineNumber
        palette.show(attachedTo: window)
        if let current { palette.select(row: current) }
    }

    private func match(_ query: String) -> [Match] {
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            return items.indices.map { Match(index: $0, indices: []) }
        }
        var scored: [(Match, Int)] = []
        for (index, item) in items.enumerated() {
            if let result = FuzzyMatch.score(query: query, path: item.title) {
                scored.append((Match(index: index, indices: Set(result.indices)), result.score))
            }
        }
        scored.sort { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.index < $1.0.index }
        return scored.map(\.0)
    }
}

// MARK: - 侧栏大纲

/// 项目窗口侧栏的「大纲」页：显示当前编辑器的大纲，点击跳转，光标移动时高亮所在项
final class OutlineViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    weak var editor: EditorViewController? {
        didSet {
            guard editor !== oldValue else { return }
            let center = NotificationCenter.default
            if let oldValue {
                center.removeObserver(self, name: .editorOutlineDidChange, object: oldValue)
                center.removeObserver(self, name: .editorSelectionDidChange, object: oldValue)
            }
            if let editor {
                center.addObserver(self, selector: #selector(outlineDidChange(_:)), name: .editorOutlineDidChange, object: editor)
                center.addObserver(self, selector: #selector(selectionDidChange(_:)), name: .editorSelectionDidChange, object: editor)
            }
            reload()
        }
    }

    private let tableView = NSTableView()
    private let emptyLabel = NSTextField(labelWithString: "")
    private var items: [OutlineItem] = []
    private var isSyncingSelection = false

    override func loadView() {
        let column = NSTableColumn(identifier: .init("item"))
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.style = .sourceList
        tableView.rowHeight = 20
        tableView.intercellSpacing = NSSize(width: 0, height: 0)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.action = #selector(rowClicked(_:))

        let scrollView = NSScrollView()
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        emptyLabel.font = .systemFont(ofSize: 11)
        emptyLabel.textColor = ChromeColors.current.tertiaryText
        emptyLabel.alignment = .center

        let root = NSView()
        for view in [scrollView, emptyLabel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
        }
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: root.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            emptyLabel.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            emptyLabel.topAnchor.constraint(equalTo: root.topAnchor, constant: 24),
        ])
        view = root
        NotificationCenter.default.addObserver(self, selector: #selector(settingsDidChange(_:)), name: .editorSettingsDidChange, object: nil)
        reload()
    }

    @objc private func outlineDidChange(_ notification: Notification) { reload() }
    @objc private func settingsDidChange(_ notification: Notification) {
        emptyLabel.textColor = ChromeColors.current.tertiaryText
        tableView.reloadData()
        syncSelection()
    }
    @objc private func selectionDidChange(_ notification: Notification) { syncSelection() }

    private func reload() {
        guard isViewLoaded else { return }
        items = editor?.outline ?? []
        tableView.reloadData()
        if editor == nil {
            emptyLabel.stringValue = String(localized: "No open file")
        } else if editor?.document.syntax == nil {
            emptyLabel.stringValue = String(localized: "Plain text has no outline")
        } else {
            emptyLabel.stringValue = String(localized: "No outline items")
        }
        emptyLabel.isHidden = !items.isEmpty
        syncSelection()
    }

    /// 选中光标所在的项
    private func syncSelection() {
        guard isViewLoaded, let editor else { return }
        isSyncingSelection = true
        defer { isSyncingSelection = false }
        if let index = editor.currentOutlineIndex, index < items.count {
            tableView.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
            tableView.scrollRowToVisible(index)
        } else {
            tableView.deselectAll(nil)
        }
    }

    @objc private func rowClicked(_ sender: Any?) {
        let row = tableView.clickedRow
        guard !isSyncingSelection, items.indices.contains(row), let editor else { return }
        editor.jump(to: items[row])
    }

    // MARK: 表格

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("OutlineCell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? OutlineCellView ?? OutlineCellView(identifier: identifier)
        cell.configure(items[row], theme: EditorSettings.shared.theme)
        return cell
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        ChromeTableRowView()
    }
}

final class OutlineCellView: NSTableCellView {
    private let icon = NSImageView()
    private let title = NSTextField(labelWithString: "")
    private var indent: NSLayoutConstraint!
    private let baseIndent: CGFloat

    init(identifier: NSUserInterfaceItemIdentifier, showsIcon: Bool = true) {
        // 不显示图标时，文字要让开选中行圆角底色的边
        baseIndent = showsIcon ? 4 : 16
        super.init(frame: .zero)
        self.identifier = identifier
        title.font = .systemFont(ofSize: 12)
        title.lineBreakMode = .byTruncatingTail
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for view in [icon, title] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        indent = icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: baseIndent)
        NSLayoutConstraint.activate([
            indent,
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: showsIcon ? 14 : 0),
            title.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: showsIcon ? 4 : 0),
            title.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -4),
            title.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ item: OutlineItem, theme: Theme) {
        indent.constant = baseIndent + CGFloat(min(item.level, 8)) * 12
        icon.image = OutlineStyle.image(for: item.kind)
        icon.contentTintColor = OutlineStyle.color(for: item.kind, theme: theme)
        title.stringValue = item.title
        title.textColor = ChromeColors.current.text
        toolTip = item.title
    }
}

extension NSImage {
    /// 着色后的模板图（用于富文本附件，附件不会跟随 contentTintColor）
    func tinted(_ color: NSColor) -> NSImage {
        let image = NSImage(size: size, flipped: false) { rect in
            self.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        image.isTemplate = false
        return image
    }
}
