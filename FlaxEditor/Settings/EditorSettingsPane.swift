import AppKit
import EditorCore

/// 「编辑器」：字体、行高、缩进、显示、输入、保存时处理
final class EditorSettingsPane: SettingsPane {
    private let fontPicker = FontFamilyPicker()
    private let weightNote = NSTextField(labelWithString: "")

    override func loadView() {
        title = String(localized: "Editor")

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
        let indentKind = popup([(String(localized: "Spaces"), true), (String(localized: "Tabs"), false)], get: { [settings] in settings.insertsSpaces },
                               set: { [settings] in settings.insertsSpaces = $0 })
        let detect = checkbox(String(localized: "Detect from the file’s existing indentation"), \.detectsIndentation)

        let reflowWidth = popup([60, 72, 76, 80, 88, 100, 120].map { ("\($0)", $0) },
                                get: { [settings] in settings.reflowWidth }, set: { [settings] in settings.reflowWidth = $0 })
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
            (String(localized: "Font"), fontPicker),
            (String(localized: "Weight"), row([weight, weightNote], spacing: 8)),
            (String(localized: "Size"), row([sizeField, sizeStepper], spacing: 4)),
            (String(localized: "Line Height"), row([lineHeight, label(String(localized: "×"), secondary: true)], spacing: 4)),
            (String(localized: "Tab Width"), tabWidth),
            (String(localized: "Indent Using"), row([indentKind, detect], spacing: 12)),
            (String(localized: "Display"), column([
                checkbox(String(localized: "Wrap Lines"), \.wrapsLines),
                checkbox(String(localized: "Show Line Numbers"), \.showsLineNumbers),
                checkbox(String(localized: "Highlight Current Line"), \.highlightsCurrentLine),
                checkbox(String(localized: "Show invisibles (space ·, tab →, line break ¬)"), \.showsInvisibles),
                checkbox(String(localized: "Show Indent Guides"), \.showsIndentGuides),
                checkbox(String(localized: "Sticky scroll: keep the enclosing function, type or heading at the top"), \.showsStickyScroll),
                checkbox(String(localized: "Show Text Statistics in the Status Bar"), \.showsStatistics),
            ])),
            (String(localized: "Matching Text"), column([
                checkbox(String(localized: "Highlight Other Instances of Selected Text"), \.highlightsSelectionInstances),
                row([checkbox(String(localized: "Also for partial words, at least"), \.selectionInstancePartial), instanceMinLength, label(String(localized: "characters"))], spacing: 4),
                checkbox(String(localized: "Case Sensitive"), \.selectionInstanceCaseSensitive),
                row([label(String(localized: "Start highlighting")), instanceDelay, label(String(localized: "seconds after the selection stops"))], spacing: 4),
            ])),
            (String(localized: "Typing"), column([
                checkbox(String(localized: "Auto-close brackets and quotes"), \.autoPairsBrackets),
                checkbox(String(localized: "Typing a quote or bracket wraps the selected text"), \.surroundsSelection),
                checkbox(String(localized: "Smart indent (by language, on Return and closing brackets)"), \.smartIndent),
                row([label(String(localized: "Reflow Paragraph wraps at")), reflowWidth, label(String(localized: "columns"))], spacing: 4),
            ])),
            (String(localized: "Word Completion"), column([
                row([checkbox(String(localized: "Show while typing, after"), \.completionEnabled), minPrefix, label(String(localized: "characters typed"))], spacing: 4),
                checkbox(String(localized: "Return also accepts (otherwise only Tab)"), \.completionAcceptsReturn),
                checkbox(String(localized: "Also in strings and comments"), \.completionInStringsAndComments),
                label(String(localized: "Press ⌥Esc to show it at any time"), secondary: true),
            ])),
            (String(localized: "On Save"), column([
                checkbox(String(localized: "Trim Trailing Whitespace"), \.trimsTrailingWhitespaceOnSave),
                checkbox(String(localized: "Ensure a final newline"), \.ensuresFinalNewlineOnSave),
                label(String(localized: "Applied only on ⌘S and Save As; autosave doesn’t change the text"), secondary: true),
            ])),
            (String(localized: "Markdown Preview"), column([
                checkbox(String(localized: "Load remote images"), \.markdownLoadsRemoteImages),
                label(String(localized: "Scripts never run in the preview. Change the ⇧⌘V shortcut under Shortcuts."), secondary: true),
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
        weightNote.stringValue = actual == settings.fontWeight ? "" : String(localized: "This font doesn’t have that weight; using \(actual) \(FontWeight.name(of: actual))")
    }
}
