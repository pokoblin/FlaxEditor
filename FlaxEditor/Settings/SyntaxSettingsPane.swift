import AppKit
import EditorCore

/// 「语法」：tree-sitter 开关、语言列表（内置 + 自定义，出错的标红，显示高亮引擎）、扩展名映射、自定义语法文件夹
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
        title = String(localized: "Syntax")

        let treeSitter = checkbox(String(localized: "Use tree-sitter for highlighting, outline and folding when available"), get: { [weak self] in self?.settings.usesTreeSitter ?? true }, set: { [weak self] in
            self?.settings.usesTreeSitter = $0
            self?.languageTable.reloadData()
        })
        let languageScroll = makeTable(languageTable, columns: [(String(localized: "Language"), 120), (String(localized: "Extensions / File Names"), 200), (String(localized: "Highlighting"), 80), (String(localized: "Source"), 90)], height: 190)
        languageTable.usesAlternatingRowBackgroundColors = true

        copyButton = button(String(localized: "Copy Built-in Definitions to Custom Folder")) { [weak self] in self?.copyBuiltIn() }
        let folderButtons = row([
            button(String(localized: "Open Custom Syntax Folder")) { [weak self] in self?.openFolder() },
            copyButton,
            button(String(localized: "Reload")) { SyntaxStore.shared.reload() },
        ], spacing: 6)
        let note = label(String(localized: "A JSON file in the folder replaces the built-in language with the same name, or adds a new one. Changes reload automatically when saved. See README.md in the folder for the format."), secondary: true)
        note.lineBreakMode = .byWordWrapping
        note.preferredMaxLayoutWidth = 512

        // 扩展名映射
        let mappingScroll = makeTable(mappingTable, columns: [(String(localized: "Extension or File Name"), 200), (String(localized: "Language"), 280)], height: 92)
        extensionField.placeholderString = String(localized: "e.g. conf, *.h, Jenkinsfile")
        extensionField.widthAnchor.constraint(equalToConstant: 170).isActive = true
        connect(extensionField) { [weak self] _ in self?.addMapping() }
        removeMappingButton = button(String(localized: "Remove")) { [weak self] in self?.removeMapping() }
        let mappingControls = row([extensionField, label("→"), languagePopup, button(String(localized: "Add")) { [weak self] in self?.addMapping() }, removeMappingButton], spacing: 6)

        let content = column([
            treeSitter,
            languageScroll,
            folderButtons,
            note,
            label(String(localized: "Extension mappings (take priority over the extensions in language definitions)")),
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
                field.stringValue += String(localized: " (language not found)")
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
        case 2:
            field.textColor = .secondaryLabelColor
            guard let definition = entry.definition else { break }
            let grammars = definition.treeSitter.map { spec in
                Set([spec.grammar] + spec.extensions.values.filter { !$0.isEmpty })
            } ?? []
            let failures = grammars.compactMap(TreeSitterGrammars.failure(for:))
            if settings.usesTreeSitter, !grammars.isEmpty, grammars.allSatisfy(TreeSitterGrammars.names.contains), failures.isEmpty {
                field.stringValue = "tree-sitter"
                field.textColor = .labelColor
                let skipped = (definition.treeSitter?.extensions ?? [:]).filter { $0.value.isEmpty }.keys.sorted().map { "." + $0 }
                if !skipped.isEmpty {
                    field.toolTip = String(localized: "Regex is used for \(skipped.joined(separator: " "))")
                }
            } else {
                field.stringValue = String(localized: "Regex")
                if let failure = failures.first { field.toolTip = failure }
            }
        default:
            field.stringValue = entry.isUser ? (entry.overridesBuiltIn ? String(localized: "Custom (overrides built-in)") : String(localized: "Custom")) : String(localized: "Built-in")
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
