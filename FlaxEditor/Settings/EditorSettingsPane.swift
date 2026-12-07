import AppKit
import EditorCore

/// 「编辑器」：字体、行高、缩进、显示、输入、保存时处理
final class EditorSettingsPane: SettingsPane {
    private let fontPicker = FontFamilyPicker()
    private let weightNote = NSTextField(labelWithString: "")
    private var onlyMonospaced = true

    override func loadView() {
        title = "编辑器"

        // 字体：可输入筛选的字体族下拉框；字体族列表在后台读取并缓存
        fontPicker.widthAnchor.constraint(equalToConstant: 260).isActive = true
        fontPicker.onSelect = { [settings] family in settings.fontFamily = family }
        let monospacedOnly = checkbox("只列出等宽字体", get: { [weak self] in self?.onlyMonospaced ?? true },
                                      set: { [weak self] in self?.onlyMonospaced = $0; self?.updateFamilies() })
        onRefresh { [weak self] in self?.updateFontControls() }
        FontCatalog.shared.load { [weak self] _ in self?.updateFamilies() }

        let weight = popup(FontWeight.values.map { ("\($0)  \(FontWeight.name(of: $0))", $0) },
                           get: { [settings] in settings.fontWeight }, set: { [settings] in settings.fontWeight = $0 })
        weightNote.textColor = .secondaryLabelColor
        weightNote.font = .systemFont(ofSize: NSFont.smallSystemFontSize)

        let sizeField = NSTextField()
        sizeField.alignment = .right
        sizeField.widthAnchor.constraint(equalToConstant: 44).isActive = true
        let sizeStepper = NSStepper()
        sizeStepper.minValue = Double(EditorSettings.fontSizeRange.lowerBound)
        sizeStepper.maxValue = Double(EditorSettings.fontSizeRange.upperBound)
        sizeStepper.increment = 1
        connect(sizeField) { [settings] sender in
            if let value = Double((sender as? NSTextField)?.stringValue ?? ""), value > 0 { settings.fontSize = CGFloat(value) }
        }
        connect(sizeStepper) { [settings] sender in settings.fontSize = CGFloat((sender as? NSStepper)?.doubleValue ?? 12) }
        onRefresh { [settings] in
            sizeField.stringValue = String(format: "%g", Double(settings.fontSize))
            sizeStepper.doubleValue = Double(settings.fontSize)
        }

        let lineHeights = stride(from: 1.0, through: 2.0, by: 0.1).map { value -> (String, Double) in
            (String(format: "%.1f", value), (value * 10).rounded() / 10)
        }
        let lineHeight = popup(lineHeights, get: { [settings] in (settings.lineHeight * 10).rounded() / 10 },
                               set: { [settings] in settings.lineHeight = $0 })

        let tabWidth = popup([2, 3, 4, 6, 8].map { ("\($0)", $0) }, get: { [settings] in settings.tabWidth },
                             set: { [settings] in settings.tabWidth = $0 })
        let indentKind = popup([("空格", true), ("制表符", false)], get: { [settings] in settings.insertsSpaces },
                               set: { [settings] in settings.insertsSpaces = $0 })
        let detect = checkbox("按文件已有的缩进自动判断", \.detectsIndentation)

        let grid = form([
            ("字体", row([fontPicker, monospacedOnly], spacing: 12)),
            ("字重", row([weight, weightNote], spacing: 8)),
            ("字号", row([sizeField, sizeStepper], spacing: 4)),
            ("行高", row([lineHeight, label("倍", secondary: true)], spacing: 4)),
            ("Tab 宽度", tabWidth),
            ("缩进使用", row([indentKind, detect], spacing: 12)),
            ("显示", column([
                checkbox("自动换行", \.wrapsLines),
                checkbox("显示行号", \.showsLineNumbers),
                checkbox("高亮当前行", \.highlightsCurrentLine),
                checkbox("显示不可见字符（空格 ·、制表符 →、换行 ¬）", \.showsInvisibles),
            ])),
            ("输入", column([
                checkbox("自动补全括号和引号", \.autoPairsBrackets),
                checkbox("智能缩进（按语言在回车和输入右括号时加减缩进）", \.smartIndent),
            ])),
            ("保存时", column([
                checkbox("删除行尾空白", \.trimsTrailingWhitespaceOnSave),
                checkbox("确保文末有换行", \.ensuresFinalNewlineOnSave),
                label("只在 ⌘S / 另存为时处理，自动保存不改动文本", secondary: true),
            ])),
        ])
        setContent(grid, width: 560)
    }

    // MARK: 字体

    private func updateFamilies() {
        guard let families = FontCatalog.shared.families else {
            fontPicker.field.placeholderString = "正在读取字体…"
            return
        }
        fontPicker.families = families.filter { !onlyMonospaced || $0.isMonospaced }.map(\.name)
    }

    private func updateFontControls() {
        let family = settings.fontFamily
        fontPicker.selection = family
        // 族里没有所选字重时，说明实际用的是哪个
        let actual = FontCatalog.weight(of: settings.font)
        weightNote.stringValue = actual == settings.fontWeight ? "" : "该字体没有这个字重，实际使用 \(actual) \(FontWeight.name(of: actual))"
    }
}
