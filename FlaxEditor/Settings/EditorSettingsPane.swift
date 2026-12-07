import AppKit
import EditorCore

/// 「编辑器」：字体、行高、缩进、显示、输入、保存时处理
final class EditorSettingsPane: SettingsPane {
    private let fontPicker = FontFamilyPicker()
    private let weightNote = NSTextField(labelWithString: "")

    override func loadView() {
        title = "编辑器"

        // 字体：按钮显示当前字体，点击弹出带搜索的字体列表（字体族列表在后台读取并缓存）
        fontPicker.widthAnchor.constraint(equalToConstant: 220).isActive = true
        fontPicker.onSelect = { [settings] family in settings.fontFamily = family }
        onRefresh { [weak self] in self?.updateFontControls() }

        let weight = popup(FontWeight.values.map { ("\($0)  \(FontWeight.name(of: $0))", $0) },
                           get: { [settings] in settings.fontWeight }, set: { [settings] in settings.fontWeight = $0 })
        weight.widthAnchor.constraint(equalToConstant: 150).isActive = true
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

        let minPrefix = popup(EditorSettings.completionMinPrefixRange.map { ("\($0)", $0) },
                              get: { [settings] in settings.completionMinPrefix }, set: { [settings] in settings.completionMinPrefix = $0 })
        let instanceMinLength = popup(EditorSettings.selectionInstanceMinLengthRange.map { ("\($0)", $0) },
                                      get: { [settings] in settings.selectionInstanceMinLength },
                                      set: { [settings] in settings.selectionInstanceMinLength = $0 })
        let delays = stride(from: 0.1, through: 1.0001, by: 0.05).map { value -> (String, Double) in
            let rounded = (value * 100).rounded() / 100
            return (String(format: "%g", rounded), rounded)
        }
        let instanceDelay = popup(delays, get: { [settings] in (settings.selectionInstanceDelay * 100).rounded() / 100 },
                                  set: { [settings] in settings.selectionInstanceDelay = $0 })
        let grid = form([
            ("字体", fontPicker),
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
                checkbox("显示缩进参考线", \.showsIndentGuides),
            ])),
            ("相同文本", column([
                checkbox("高亮选中文本的其他实例", \.highlightsSelectionInstances),
                row([checkbox("只选中单词的一部分也高亮，至少", \.selectionInstancePartial), instanceMinLength, label("个字符")], spacing: 4),
                checkbox("区分大小写", \.selectionInstanceCaseSensitive),
                row([label("选区停下"), instanceDelay, label("秒后开始高亮")], spacing: 4),
            ])),
            ("输入", column([
                checkbox("自动补全括号和引号", \.autoPairsBrackets),
                checkbox("智能缩进（按语言在回车和输入右括号时加减缩进）", \.smartIndent),
            ])),
            ("单词补全", column([
                row([checkbox("输入时自动弹出，从第", \.completionEnabled), minPrefix, label("个字符起")], spacing: 4),
                checkbox("回车也能确认（关掉后只用 Tab）", \.completionAcceptsReturn),
                checkbox("在字符串和注释里也弹出", \.completionInStringsAndComments),
                label("⌥Esc 随时手动弹出", secondary: true),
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

    private func updateFontControls() {
        let family = settings.fontFamily
        fontPicker.selection = family
        // 族里没有所选字重时，说明实际用的是哪个
        let actual = FontCatalog.weight(of: settings.font)
        weightNote.stringValue = actual == settings.fontWeight ? "" : "该字体没有这个字重，实际使用 \(actual) \(FontWeight.name(of: actual))"
    }
}
