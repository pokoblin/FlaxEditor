import AppKit

/// 「编辑器」：字体、行高、缩进、显示、输入、保存时处理
final class EditorSettingsPane: SettingsPane, NSFontChanging {
    private let fontPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let fontLabel = NSTextField(labelWithString: "")
    private var onlyMonospaced = true

    override func loadView() {
        title = "编辑器"

        // 字体：等宽字体族列表 + 「其他字体…」打开字体面板选任意字体
        connect(fontPopup) { [weak self] _ in self?.fontPopupChanged() }
        let monospacedOnly = checkbox("只列出等宽字体", get: { [weak self] in self?.onlyMonospaced ?? true },
                                      set: { [weak self] in self?.onlyMonospaced = $0; self?.rebuildFontPopup() })
        let otherFont = button("字体面板…") { [weak self] in self?.showFontPanel() }
        fontLabel.textColor = .secondaryLabelColor
        fontLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        onRefresh { [weak self] in self?.updateFontControls() }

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
            ("字体", column([row([fontPopup, otherFont]), row([monospacedOnly, fontLabel], spacing: 12)], spacing: 6)),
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
        rebuildFontPopup()
        setContent(grid, width: 560)
    }

    // MARK: 字体

    private static let systemFontTitle = "系统等宽字体（SF Mono）"

    private func rebuildFontPopup() {
        fontPopup.removeAllItems()
        fontPopup.addItem(withTitle: Self.systemFontTitle)
        fontPopup.menu?.addItem(.separator())
        let manager = NSFontManager.shared
        let families = manager.availableFontFamilies.filter { family in
            guard onlyMonospaced else { return !family.hasPrefix(".") }
            guard !family.hasPrefix("."), let font = manager.font(withFamily: family, traits: [], weight: 5, size: 12) else { return false }
            return font.isFixedPitch || font.fontDescriptor.symbolicTraits.contains(.monoSpace)
        }
        for family in families {
            fontPopup.addItem(withTitle: family)
            fontPopup.lastItem?.representedObject = family
        }
        updateFontControls()
    }

    private func updateFontControls() {
        let font = settings.font
        if settings.fontName == nil {
            fontPopup.selectItem(at: 0)
        } else if let family = font.familyName, let item = fontPopup.itemArray.first(where: { ($0.representedObject as? String) == family }) {
            fontPopup.select(item)
        } else {
            fontPopup.select(nil)
        }
        fontLabel.stringValue = "\(font.displayName ?? font.fontName) \(String(format: "%g", Double(font.pointSize)))pt"
    }

    private func fontPopupChanged() {
        guard let item = fontPopup.selectedItem else { return }
        guard let family = item.representedObject as? String else {
            settings.fontName = nil
            return
        }
        let font = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: settings.fontSize)
        settings.fontName = font?.fontName
    }

    private func showFontPanel() {
        let manager = NSFontManager.shared
        manager.target = self
        manager.setSelectedFont(settings.font, isMultiple: false)
        manager.orderFrontFontPanel(self)
    }

    func changeFont(_ sender: NSFontManager?) {
        guard let sender else { return }
        let font = sender.convert(settings.font)
        settings.fontName = font.fontName
        settings.fontSize = font.pointSize
    }

    func validModesForFontPanel(_ fontPanel: NSFontPanel) -> NSFontPanel.ModeMask {
        [.collection, .face, .size]
    }
}
