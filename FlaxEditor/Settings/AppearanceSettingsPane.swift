import AppKit
import EditorCore
import UniformTypeIdentifiers

/// 「外观」：主题列表（色块预览）、跟随系统时的浅色 / 深色主题、导入 / 导出 / 复制 / 删除、编辑用户主题的颜色
final class AppearanceSettingsPane: SettingsPane, NSTableViewDataSource, NSTableViewDelegate {
    private let table = NSTableView()
    private var themes: [Theme] = []
    private let lightPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let darkPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let colorGrid = NSGridView()
    private let colorNote = NSTextField(labelWithString: "")
    private var colorWells: [String: NSColorWell] = [:]
    private var deleteButton: NSButton!
    private var errorLabel = NSTextField(wrappingLabelWithString: "")
    /// 程序改动选中行时不当作用户选择主题
    private var isSelectingProgrammatically = false

    private static let colorTitles: [String: String] = [
        "background": String(localized: "Background"), "text": String(localized: "Text Color"), "selection": String(localized: "Selection"), "currentLine": String(localized: "Current Line"),
        "lineNumber": String(localized: "Line Numbers"), "currentLineNumber": String(localized: "Current Line Number"), "findHighlight": String(localized: "Find Highlight"), "invisibles": String(localized: "Invisibles"), "bracketHighlight": String(localized: "Matching Bracket"), "selectionInstance": String(localized: "Matching Text"),
        "sidebar": String(localized: "Sidebar"), "chrome": String(localized: "Tab and Status Bars"), "accent": String(localized: "Accent"),
        "gitAdded": String(localized: "Git: Added Lines"), "gitModified": String(localized: "Git: Modified Lines"), "gitDeleted": String(localized: "Git: Deleted Lines"),
        "keyword": String(localized: "Keyword"), "string": String(localized: "String"), "comment": String(localized: "Comment"), "number": String(localized: "Number"), "type": String(localized: "Type"),
        "command": String(localized: "Command"), "attribute": String(localized: "Attribute"), "variable": String(localized: "Variable"), "value": String(localized: "Literal"), "character": String(localized: "Character"),
        "function": String(localized: "Function"), "property": String(localized: "Property"), "constant": String(localized: "Constant"),
        "operator": String(localized: "Operator"), "punctuation": String(localized: "Punctuation"),
    ]

    override func loadView() {
        title = String(localized: "Appearance")

        // 跟随系统
        let follow = checkbox(String(localized: "Match system appearance. Light:"), \.followsSystemAppearance)
        connect(lightPopup) { [weak self] _ in self?.followPopupChanged(dark: false) }
        connect(darkPopup) { [weak self] _ in self?.followPopupChanged(dark: true) }
        onRefresh { [weak self] in
            guard let self else { return }
            self.updateFollowControls()
            // 主题在菜单里换了：列表跟着选中
            if !self.settings.followsSystemAppearance, self.selectedTheme?.name != self.settings.themeName {
                self.select(self.settings.themeName)
            }
        }

        // 主题列表
        let column = NSTableColumn(identifier: .init("theme"))
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 30
        table.style = .plain
        table.usesAlternatingRowBackgroundColors = false
        table.dataSource = self
        table.delegate = self
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.heightAnchor.constraint(equalToConstant: 186).isActive = true
        scroll.widthAnchor.constraint(equalToConstant: 512).isActive = true

        deleteButton = button(String(localized: "Delete")) { [weak self] in self?.deleteTheme() }
        let buttons = row([
            button(String(localized: "Duplicate as New Theme")) { [weak self] in self?.duplicateTheme() },
            button(String(localized: "Import…")) { [weak self] in self?.importTheme() },
            button(String(localized: "Export…")) { [weak self] in self?.exportTheme() },
            deleteButton,
            button(String(localized: "Open Themes Folder")) { NSWorkspace.shared.open(ThemeStore.shared.directory) },
        ], spacing: 6)
        errorLabel.textColor = .systemRed
        errorLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)

        colorGrid.rowSpacing = 4
        colorGrid.columnSpacing = 6
        colorNote.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        colorNote.textColor = .secondaryLabelColor
        buildColorGrid()

        let content = self.column([
            row([follow, lightPopup, label(String(localized: "Dark:")), darkPopup], spacing: 6),
            scroll,
            buttons,
            errorLabel,
            colorNote,
            colorGrid,
        ], spacing: 10)
        content.setCustomSpacing(4, after: buttons)
        setContent(content, width: 560)

        NotificationCenter.default.addObserver(self, selector: #selector(themesDidChange(_:)), name: .themesDidChange, object: nil)
        reloadThemes()
    }

    // MARK: 列表

    @objc private func themesDidChange(_ notification: Notification) {
        reloadThemes()
    }

    private func reloadThemes() {
        let selected = selectedTheme?.name ?? settings.theme.name
        themes = Theme.all
        isSelectingProgrammatically = true
        table.reloadData()
        if let index = themes.firstIndex(where: { $0.name == selected }) {
            table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        }
        isSelectingProgrammatically = false
        for popup in [lightPopup, darkPopup] {
            popup.removeAllItems()
            for theme in themes {
                popup.addItem(withTitle: theme.title)
                popup.lastItem?.representedObject = theme.name
            }
        }
        updateFollowControls()
        let errors = ThemeStore.shared.errors
        errorLabel.stringValue = errors.joined(separator: "\n")
        errorLabel.isHidden = errors.isEmpty
        updateColorEditor()
    }

    private var selectedTheme: Theme? {
        themes.indices.contains(table.selectedRow) ? themes[table.selectedRow] : nil
    }

    func numberOfRows(in tableView: NSTableView) -> Int { themes.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = ThemeRowView()
        cell.configure(themes[row], isCurrent: themes[row].name == settings.theme.name)
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard let theme = selectedTheme else { return }
        // 跟随系统时选中只用来编辑；否则直接换主题
        if !isSelectingProgrammatically, !settings.followsSystemAppearance, settings.themeName != theme.name {
            settings.themeName = theme.name
            table.reloadData(forRowIndexes: IndexSet(integersIn: 0..<themes.count), columnIndexes: [0])
        }
        updateColorEditor()
    }

    private func updateFollowControls() {
        lightPopup.selectItem(at: themes.firstIndex { $0.name == settings.lightThemeName } ?? 0)
        darkPopup.selectItem(at: themes.firstIndex { $0.name == settings.darkThemeName } ?? 0)
        lightPopup.isEnabled = settings.followsSystemAppearance
        darkPopup.isEnabled = settings.followsSystemAppearance
    }

    private func followPopupChanged(dark: Bool) {
        let popup = dark ? darkPopup : lightPopup
        guard let name = popup.selectedItem?.representedObject as? String else { return }
        if dark { settings.darkThemeName = name } else { settings.lightThemeName = name }
    }

    // MARK: 颜色编辑

    private func buildColorGrid() {
        let keys = ThemeFile.editableKeys
        let half = (keys.count + 1) / 2
        for index in 0..<half {
            var views: [NSView] = []
            for key in [keys[index], index + half < keys.count ? keys[index + half] : nil] {
                guard let key else { views += [NSGridCell.emptyContentView, NSGridCell.emptyContentView]; continue }
                let well = NSColorWell(style: .minimal)
                well.widthAnchor.constraint(equalToConstant: 38).isActive = true
                well.heightAnchor.constraint(equalToConstant: 20).isActive = true
                connect(well) { [weak self] sender in
                    guard let self, let well = sender as? NSColorWell else { return }
                    self.colorChanged(key: key, color: well.color)
                }
                colorWells[key] = well
                views += [label(Self.colorTitles[key] ?? key), well]
            }
            colorGrid.addRow(with: views)
        }
        colorGrid.column(at: 0).xPlacement = .trailing
        colorGrid.column(at: 2).xPlacement = .trailing
        colorGrid.column(at: 2).leadingPadding = 24
        colorGrid.rowAlignment = .none
        for index in 0..<colorGrid.numberOfRows { colorGrid.row(at: index).yPlacement = .center }
    }

    private func updateColorEditor() {
        guard let theme = selectedTheme else { return }
        let editable = !theme.isBuiltIn
        let appearance = NSAppearance(named: theme.isDark ? .darkAqua : .aqua)!
        let colors = theme.colorsByKey
        appearance.performAsCurrentDrawingAppearance {
            for (key, well) in colorWells {
                if let color = colors[key] { well.color = color.usingColorSpace(.sRGB) ?? color }
                well.isEnabled = editable
            }
        }
        deleteButton.isEnabled = editable
        colorNote.stringValue = editable
            ? String(localized: "Colors of “\(theme.title)” (changes are saved to the theme file right away)")
            : String(localized: "“\(theme.title)” is a built-in theme and can’t be changed. Click “Duplicate as New Theme” to edit its colors.")
    }

    private func colorChanged(key: String, color: NSColor) {
        guard let theme = selectedTheme, !theme.isBuiltIn else { return }
        do {
            try ThemeStore.shared.update(theme, key: key, color: color)
        } catch {
            presentError(error)
        }
    }

    // MARK: 复制 / 导入 / 导出 / 删除

    private func duplicateTheme() {
        guard let theme = selectedTheme else { return }
        do {
            let name = try ThemeStore.shared.add(theme.file(named: theme.title + String(localized: " Copy")))
            use(name)
        } catch {
            presentError(error)
        }
    }

    private func importTheme() {
        guard let window = view.window else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = true
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK else { return }
            var last: String?
            for url in panel.urls {
                do {
                    last = try ThemeStore.shared.add(ThemeFile.decode(Data(contentsOf: url)))
                } catch {
                    self?.presentError(NSError(domain: "FlaxEditor", code: 1, userInfo: [
                        NSLocalizedDescriptionKey: String(localized: "Couldn’t import “\(url.lastPathComponent)”"),
                        NSLocalizedRecoverySuggestionErrorKey: String(localized: "Theme file format: {\"name\": \"…\", \"appearance\": \"dark\", \"colors\": {\"background\": \"#1E1F22\", …}}"),
                    ]))
                }
            }
            if let last { self?.use(last) }
        }
    }

    private func exportTheme() {
        guard let theme = selectedTheme, let window = view.window else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = ThemeFile.fileName(for: theme.title)
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try theme.file(named: theme.title).encoded().write(to: url, options: .atomic)
            } catch {
                self?.presentError(error)
            }
        }
    }

    private func deleteTheme() {
        guard let theme = selectedTheme, !theme.isBuiltIn, let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = String(localized: "Delete the theme “\(theme.title)”?")
        alert.informativeText = String(localized: "The theme file will be moved to the Trash.")
        alert.addButton(withTitle: String(localized: "Delete"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.buttons[0].hasDestructiveAction = true
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn, let self else { return }
            let wasCurrent = self.settings.themeName == theme.name
            do {
                try ThemeStore.shared.delete(theme)
                if wasCurrent { self.settings.themeName = theme.isDark ? Theme.night.name : Theme.paper.name }
                self.select(self.settings.theme.name)
            } catch {
                self.presentError(error)
            }
        }
    }

    /// 选中并用作当前主题（跟随系统时只选中）
    private func use(_ name: String) {
        if !settings.followsSystemAppearance { settings.themeName = name }
        select(name)
    }

    private func select(_ name: String) {
        guard let index = themes.firstIndex(where: { $0.name == name }) else { return }
        isSelectingProgrammatically = true
        table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        isSelectingProgrammatically = false
        table.scrollRowToVisible(index)
        table.reloadData(forRowIndexes: IndexSet(integersIn: 0..<themes.count), columnIndexes: [0])
        updateColorEditor()
    }
}

/// 主题列表的一行：配色预览 + 名称 + 来源
private final class ThemeRowView: NSTableCellView {
    private let swatch = ThemeSwatchView()
    private let title = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        detail.textColor = .secondaryLabelColor
        detail.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        for view in [swatch, title, detail] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            swatch.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            swatch.centerYAnchor.constraint(equalTo: centerYAnchor),
            swatch.widthAnchor.constraint(equalToConstant: 112),
            swatch.heightAnchor.constraint(equalToConstant: 22),
            title.leadingAnchor.constraint(equalTo: swatch.trailingAnchor, constant: 10),
            title.centerYAnchor.constraint(equalTo: centerYAnchor),
            detail.leadingAnchor.constraint(equalTo: title.trailingAnchor, constant: 8),
            detail.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ theme: Theme, isCurrent: Bool) {
        swatch.theme = theme
        title.stringValue = theme.title
        title.font = isCurrent ? .boldSystemFont(ofSize: NSFont.systemFontSize) : .systemFont(ofSize: NSFont.systemFontSize)
        detail.stringValue = theme.isBuiltIn ? String(localized: "Built-in") : String(localized: "Custom")
    }
}

/// 色块预览：主题背景上画一小段着色的代码
private final class ThemeSwatchView: NSView {
    var theme: Theme? { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        guard let theme else { return }
        let appearance = theme.appearance.flatMap(NSAppearance.init(named:)) ?? effectiveAppearance
        appearance.performAsCurrentDrawingAppearance {
            let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
            theme.background.setFill()
            path.fill()
            NSColor.separatorColor.setStroke()
            path.stroke()
            let font = NSFont.monospacedSystemFont(ofSize: 10, weight: .medium)
            let parts: [(String, NSColor)] = [("let ", theme.keyword), ("x", theme.text), (" = ", theme.text), ("\"a\"", theme.string), (" 42", theme.number)]
            let line = NSMutableAttributedString()
            for (text, color) in parts { line.append(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])) }
            line.draw(at: NSPoint(x: 6, y: (bounds.height - line.size().height) / 2))
        }
    }
}
