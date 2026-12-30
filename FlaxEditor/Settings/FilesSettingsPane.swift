import AppKit
import EditorCore

/// 「文件」：新文档的编码和换行符、打开时的编码判断、保存时的处理、各语言的格式化命令
final class FilesSettingsPane: SettingsPane, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {
    private let commandTable = NSTableView()
    private let languagePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let commandField = NSTextField()
    private var removeButton: NSButton!
    private var commands: [(language: String, command: String)] = []

    override func loadView() {
        title = String(localized: "Files")

        let encoding = popup(FileEncoding.presets.map { ($0.name, $0) },
                             get: { [settings] in settings.newDocumentEncoding }, set: { [settings] in settings.newDocumentEncoding = $0 })
        let lineEnding = popup(LineEnding.allCases.map { ($0.menuTitle, $0) },
                               get: { [settings] in settings.newDocumentLineEnding }, set: { [settings] in settings.newDocumentLineEnding = $0 })

        let grid = form([
            (String(localized: "New Document Encoding"), encoding),
            (String(localized: "New Document Line Endings"), lineEnding),
            (String(localized: "Opening Files"), column([
                checkbox(String(localized: "Read non-UTF-8 files as GB18030 first"), \.prefersGB18030),
                label(String(localized: "When off, the encoding is detected from GB18030, Big5, Shift_JIS, EUC-KR and Windows-1252 based on the content"), secondary: true),
            ], spacing: 3)),
            (String(localized: "On Save"), column([
                checkbox(String(localized: "Format with the command for the language"), \.formatsOnSave),
                checkbox(String(localized: "Trim Trailing Whitespace"), \.trimsTrailingWhitespaceOnSave),
                checkbox(String(localized: "Ensure a final newline"), \.ensuresFinalNewlineOnSave),
                label(String(localized: "Applied only on ⌘S and Save As; autosave doesn’t change the text"), secondary: true),
            ])),
            (String(localized: "Version History"), checkbox(String(localized: "Keep a daily snapshot of each file on this Mac"), \.keepsDailySnapshots)),
            (String(localized: "Format Commands"), commandEditor()),
        ])
        setContent(grid, width: 588)
        onRefresh { [weak self] in self?.reloadCommands() }
        NotificationCenter.default.addObserver(self, selector: #selector(definitionsDidChange(_:)), name: .syntaxDefinitionsDidChange, object: nil)
        reloadLanguages()
    }

    // MARK: 格式化命令

    private static let example = "prettier --stdin-filepath {file}"

    private func commandEditor() -> NSView {
        for (index, (title, width)) in [(String(localized: "Language"), 110.0), (String(localized: "Command"), 338.0)].enumerated() {
            let column = NSTableColumn(identifier: .init("\(index)"))
            column.title = title
            column.width = width
            commandTable.addTableColumn(column)
        }
        commandTable.style = .plain
        commandTable.rowHeight = 20
        commandTable.dataSource = self
        commandTable.delegate = self
        commandTable.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        let scroll = NSScrollView()
        scroll.documentView = commandTable
        scroll.hasVerticalScroller = true
        commandTable.target = self
        commandTable.doubleAction = #selector(editClickedCommand)
        scroll.borderType = .bezelBorder
        scroll.heightAnchor.constraint(equalToConstant: 104).isActive = true
        scroll.widthAnchor.constraint(equalToConstant: 468).isActive = true

        languagePopup.widthAnchor.constraint(equalToConstant: 118).isActive = true
        commandField.placeholderString = Self.example
        commandField.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        commandField.usesSingleLineMode = true
        commandField.lineBreakMode = .byTruncatingTail
        connect(commandField) { [weak self] _ in self?.addCommand() }
        // 只有按回车才添加，光是离开输入框不算
        (commandField.cell as? NSTextFieldCell)?.sendsActionOnEndEditing = false
        removeButton = button(String(localized: "Remove")) { [weak self] in self?.removeCommand() }
        let controls = row([languagePopup, commandField, button(String(localized: "Add")) { [weak self] in self?.addCommand() }, removeButton], spacing: 6)
        controls.widthAnchor.constraint(equalToConstant: 468).isActive = true
        let note = label(String(localized: "The command reads the text from stdin and writes the result to stdout. {file} is the file’s path."), secondary: true)
        return column([scroll, controls, note])
    }

    @objc private func definitionsDidChange(_ notification: Notification) {
        reloadLanguages()
    }

    private func reloadLanguages() {
        let selected = languagePopup.titleOfSelectedItem
        languagePopup.removeAllItems()
        languagePopup.addItems(withTitles: SyntaxDefinitions.all.map(\.name))
        if let selected { languagePopup.selectItem(withTitle: selected) }
    }

    private func reloadCommands() {
        let new = settings.formatCommands.map { (language: $0.key, command: $0.value) }.sorted { $0.language < $1.language }
        if !new.elementsEqual(commands, by: ==) {
            commands = new
            commandTable.reloadData()
        }
        removeButton.isEnabled = commands.indices.contains(commandTable.selectedRow)
    }

    private func addCommand() {
        let command = commandField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !command.isEmpty, let language = languagePopup.titleOfSelectedItem else { return NSSound.beep() }
        settings.formatCommands[language] = command
        commandField.stringValue = ""
    }

    @objc private func editClickedCommand(_ sender: Any?) {
        guard commands.indices.contains(commandTable.clickedRow) else { return }
        commandTable.editColumn(1, row: commandTable.clickedRow, with: nil, select: true)
    }

    private func removeCommand() {
        guard commands.indices.contains(commandTable.selectedRow) else { return }
        settings.formatCommands[commands[commandTable.selectedRow].language] = nil
    }

    func numberOfRows(in tableView: NSTableView) -> Int { commands.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let entry = commands[row]
        guard tableColumn?.identifier.rawValue == "1" else {
            let field = NSTextField(labelWithString: entry.language)
            field.lineBreakMode = .byTruncatingTail
            return field
        }
        // 命令可以直接在表格里改
        let field = NSTextField(string: entry.command)
        field.isBordered = false
        field.drawsBackground = false
        field.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        field.lineBreakMode = .byTruncatingTail
        field.toolTip = entry.command
        field.identifier = .init(entry.language)
        field.delegate = self
        return field
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        guard let field = notification.object as? NSTextField, field !== commandField, let language = field.identifier?.rawValue,
              let old = settings.formatCommands[language] else { return }
        let command = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if command.isEmpty { field.stringValue = old } else if command != old { settings.formatCommands[language] = command }
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        removeButton.isEnabled = commands.indices.contains(commandTable.selectedRow)
    }
}
