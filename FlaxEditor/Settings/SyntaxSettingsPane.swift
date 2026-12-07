import AppKit
import EditorCore

/// 「语法」：语言列表（内置 + 自定义，出错的标红）、扩展名映射、自定义语法文件夹
final class SyntaxSettingsPane: SettingsPane, NSTableViewDataSource, NSTableViewDelegate {
    private let languageTable = NSTableView()
    private let mappingTable = NSTableView()
    private var entries: [SyntaxEntry] = []
    private var mappings: [(key: String, language: String)] = []
    private let extensionField = NSTextField()
    private let languagePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private var copyButton: NSButton!
    private var removeMappingButton: NSButton!

    override func loadView() {
        title = "语法"

        let languageScroll = makeTable(languageTable, columns: [("语言", 130), ("扩展名 / 文件名", 260), ("来源", 90)], height: 190)
        languageTable.usesAlternatingRowBackgroundColors = true

        copyButton = button("拷贝内置定义到自定义文件夹") { [weak self] in self?.copyBuiltIn() }
        let folderButtons = row([
            button("打开自定义语法文件夹") { [weak self] in self?.openFolder() },
            copyButton,
            button("重新加载") { SyntaxStore.shared.reload() },
        ], spacing: 6)
        let note = label("文件夹里的 JSON 与内置语言同名时覆盖它，不同名时新增；保存后自动重新加载。格式见文件夹里的 README.md", secondary: true)
        note.lineBreakMode = .byWordWrapping
        note.preferredMaxLayoutWidth = 512

        // 扩展名映射
        let mappingScroll = makeTable(mappingTable, columns: [("扩展名或文件名", 200), ("语言", 280)], height: 92)
        extensionField.placeholderString = "如 conf、*.h、Jenkinsfile"
        extensionField.widthAnchor.constraint(equalToConstant: 170).isActive = true
        connect(extensionField) { [weak self] _ in self?.addMapping() }
        removeMappingButton = button("移除") { [weak self] in self?.removeMapping() }
        let mappingControls = row([extensionField, label("→"), languagePopup, button("添加") { [weak self] in self?.addMapping() }, removeMappingButton], spacing: 6)

        let content = column([
            languageScroll,
            folderButtons,
            note,
            label("扩展名映射（优先于语言定义里的扩展名）"),
            mappingScroll,
            mappingControls,
        ], spacing: 8)
        content.setCustomSpacing(16, after: note)
        setContent(content, width: 560)

        NotificationCenter.default.addObserver(self, selector: #selector(definitionsDidChange(_:)), name: .syntaxDefinitionsDidChange, object: nil)
        reload()
    }

    private func makeTable(_ table: NSTableView, columns: [(String, CGFloat)], height: CGFloat) -> NSScrollView {
        for (index, (title, width)) in columns.enumerated() {
            let column = NSTableColumn(identifier: .init("\(index)"))
            column.title = title
            column.width = width
            table.addTableColumn(column)
        }
        table.style = .plain
        table.rowHeight = 20
        table.dataSource = self
        table.delegate = self
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.heightAnchor.constraint(equalToConstant: height).isActive = true
        scroll.widthAnchor.constraint(equalToConstant: 512).isActive = true
        return scroll
    }

    @objc private func definitionsDidChange(_ notification: Notification) {
        reload()
    }

    private func reload() {
        entries = SyntaxDefinitions.entries
        mappings = settings.extensionOverrides.map { ($0.key, $0.value) }.sorted { $0.key < $1.key }
        languageTable.reloadData()
        mappingTable.reloadData()
        let selected = languagePopup.titleOfSelectedItem
        languagePopup.removeAllItems()
        languagePopup.addItems(withTitles: SyntaxDefinitions.all.map(\.name))
        if let selected { languagePopup.selectItem(withTitle: selected) }
        updateButtons()
    }

    private func updateButtons() {
        let entry = entries.indices.contains(languageTable.selectedRow) ? entries[languageTable.selectedRow] : nil
        copyButton.isEnabled = entry.map { !$0.isUser || $0.overridesBuiltIn } ?? false
        removeMappingButton.isEnabled = mappings.indices.contains(mappingTable.selectedRow)
    }

    // MARK: 表格

    func numberOfRows(in tableView: NSTableView) -> Int {
        tableView === languageTable ? entries.count : mappings.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let column = Int(tableColumn?.identifier.rawValue ?? "0") ?? 0
        let field = NSTextField(labelWithString: "")
        field.lineBreakMode = .byTruncatingTail
        field.font = .systemFont(ofSize: 12)
        if tableView === mappingTable {
            let mapping = mappings[row]
            field.stringValue = column == 0 ? mapping.key : mapping.language
            if column == 1, SyntaxDefinitions.named(mapping.language) == nil {
                field.stringValue += "（找不到这种语言）"
                field.textColor = .systemRed
            }
            return field
        }
        let entry = entries[row]
        switch column {
        case 0:
            field.stringValue = entry.name
        case 1:
            if let error = entry.error {
                field.stringValue = error
                field.toolTip = error
            } else if let definition = entry.definition {
                let items = definition.extensions.sorted().map { "." + $0 } + definition.fileNames.sorted()
                let mapped = mappings.filter { $0.language == definition.name }.map { "+" + $0.key }
                field.stringValue = (items + mapped).joined(separator: "  ")
                field.toolTip = field.stringValue
            }
        default:
            field.stringValue = entry.isUser ? (entry.overridesBuiltIn ? "自定义（覆盖内置）" : "自定义") : "内置"
            field.textColor = .secondaryLabelColor
        }
        if entry.error != nil { field.textColor = .systemRed }
        return field
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateButtons()
    }

    // MARK: 动作

    private func openFolder() {
        do {
            NSWorkspace.shared.open(try SyntaxStore.shared.prepareDirectory())
        } catch {
            presentError(error)
        }
    }

    private func copyBuiltIn() {
        guard entries.indices.contains(languageTable.selectedRow) else { return }
        do {
            if let url = try SyntaxStore.shared.copyBuiltIn(named: entries[languageTable.selectedRow].name) {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        } catch {
            presentError(error)
        }
    }

    private func addMapping() {
        let key = SyntaxDefinitions.normalizeOverrideKey(extensionField.stringValue)
        guard !key.isEmpty, let language = languagePopup.titleOfSelectedItem else { return NSSound.beep() }
        var overrides = settings.extensionOverrides
        overrides[key] = language
        settings.extensionOverrides = overrides
        extensionField.stringValue = ""
    }

    private func removeMapping() {
        guard mappings.indices.contains(mappingTable.selectedRow) else { return }
        var overrides = settings.extensionOverrides
        overrides[mappings[mappingTable.selectedRow].key] = nil
        settings.extensionOverrides = overrides
    }
}
