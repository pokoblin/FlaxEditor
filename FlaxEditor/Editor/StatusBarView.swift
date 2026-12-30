import AppKit
import EditorCore

/// 底部紧凑状态栏：光标位置 | 语言 | 换行符 | 编码
final class StatusBarView: ChromeView {
    static let height: CGFloat = 22

    /// 只读锁定时出现，点击解锁
    let readOnlyButton = NSButton()
    /// 大纲环（没有标题的文档隐藏）
    let outlineRing = OutlineRingView()
    let positionLabel = NSTextField(labelWithString: "")
    /// 字数统计（点击切换字符 / 单词 / 行 / 字节）
    let statisticsButton = NSButton(title: "", target: nil, action: nil)
    private var statisticsSeparator: NSView!
    /// 当前规则来自哪份 .editorconfig（点击打开；没有时隐藏）
    let editorConfigButton = NSButton(title: "", target: nil, action: nil)
    private var editorConfigSeparator: NSView!
    let syntaxPopup = StatusBarView.popup()
    let lineEndingPopup = StatusBarView.popup()
    let encodingPopup = StatusBarView.popup()
    /// Markdown 文档的显示方式：仅编辑 / 分栏 / 仅预览（其他文档隐藏）
    let previewModeControl = NSSegmentedControl()
    private var previewModeSeparator: NSView!
    /// Git 分支（不在仓库里或设置关着时隐藏）
    private let branchIcon = NSImageView()
    private let branchLabel = NSTextField(labelWithString: "")
    private var branchView: NSStackView!
    private var branchSeparator: NSView!

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        // macOS 14 起 NSView 默认不裁剪到 bounds，背景填充会越界盖住相邻的编辑区
        clipsToBounds = true

        let font = NSFont.systemFont(ofSize: 11)
        positionLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        positionLabel.lineBreakMode = .byTruncatingTail
        positionLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        for popup in [syntaxPopup, lineEndingPopup, encodingPopup] {
            popup.isBordered = false
            popup.controlSize = .small
            popup.font = font
            (popup.cell as? NSPopUpButtonCell)?.arrowPosition = .arrowAtBottom
            popup.setContentHuggingPriority(.required, for: .horizontal)
        }
        syntaxPopup.toolTip = String(localized: "Syntax Highlighting")
        lineEndingPopup.toolTip = String(localized: "Line Endings")
        encodingPopup.toolTip = String(localized: "File Encoding")

        rebuildSyntaxItems()

        for ending in LineEnding.allCases {
            lineEndingPopup.addItem(withTitle: ending.label)
            lineEndingPopup.lastItem?.tag = ending.tag
        }
        rebuildEncodingItems(current: nil)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)

        statisticsButton.isBordered = false
        statisticsButton.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        statisticsButton.toolTip = String(localized: "Click to switch between characters, words, lines and bytes")
        statisticsButton.setContentHuggingPriority(.required, for: .horizontal)
        statisticsButton.isHidden = true
        statisticsSeparator = separator()
        statisticsSeparator.isHidden = true

        editorConfigButton.isBordered = false
        editorConfigButton.font = font
        (editorConfigButton.cell as? NSButtonCell)?.lineBreakMode = .byTruncatingMiddle
        editorConfigButton.setContentCompressionResistancePriority(.init(400), for: .horizontal)
        editorConfigButton.isHidden = true
        editorConfigSeparator = separator()
        editorConfigSeparator.isHidden = true

        let symbols = ["text.alignleft", "rectangle.split.2x1", "eye"]
        previewModeControl.segmentCount = MarkdownPreviewMode.allCases.count
        for (index, mode) in MarkdownPreviewMode.allCases.enumerated() {
            previewModeControl.setImage(NSImage(systemSymbolName: symbols[index], accessibilityDescription: mode.title), forSegment: index)
            previewModeControl.setToolTip(mode.title, forSegment: index)
            previewModeControl.setWidth(24, forSegment: index)
        }
        previewModeControl.trackingMode = .selectOne
        previewModeControl.segmentStyle = .rounded
        previewModeControl.controlSize = .mini
        previewModeControl.setContentHuggingPriority(.required, for: .horizontal)
        previewModeControl.isHidden = true
        previewModeSeparator = separator()
        previewModeSeparator.isHidden = true
        branchIcon.image = NSImage(systemSymbolName: "arrow.triangle.branch", accessibilityDescription: String(localized: "Branch"))?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .regular))
        branchLabel.font = font
        branchLabel.lineBreakMode = .byTruncatingMiddle
        branchLabel.setContentCompressionResistancePriority(.init(400), for: .horizontal)
        branchView = NSStackView(views: [branchIcon, branchLabel])
        branchView.spacing = 3
        branchView.isHidden = true
        branchSeparator = separator()
        branchSeparator.isHidden = true
        applyColors()

        readOnlyButton.image = NSImage(systemSymbolName: "lock.fill", accessibilityDescription: String(localized: "Read-Only"))?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold))
        readOnlyButton.isBordered = false
        readOnlyButton.toolTip = String(localized: "Read-Only: click to allow editing")
        readOnlyButton.setContentHuggingPriority(.required, for: .horizontal)
        readOnlyButton.isHidden = true

        let stack = NSStackView(views: [readOnlyButton, outlineRing, positionLabel, spacer, branchView, branchSeparator, statisticsButton, statisticsSeparator, previewModeControl, previewModeSeparator, editorConfigButton, editorConfigSeparator, syntaxPopup, separator(), lineEndingPopup, separator(), encodingPopup])
        stack.detachesHiddenViews = true
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 8, bottom: 0, right: 4)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 1),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: Self.height),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func separator() -> NSView {
        ChromeSeparator(height: 12)
    }

    private static func popup() -> NSPopUpButton {
        let popup = NSPopUpButton(frame: .zero, pullsDown: false)
        let cell = ChromePopUpButtonCell(textCell: "", pullsDown: false)
        cell.titleColor = { ChromeColors.current.secondaryText }
        popup.cell = cell
        return popup
    }

    override func chromeDidChange() {
        super.chromeDidChange()
        applyColors()
    }

    private func applyColors() {
        let chrome = ChromeColors.current
        positionLabel.textColor = chrome.secondaryText
        branchLabel.textColor = chrome.secondaryText
        branchIcon.contentTintColor = chrome.secondaryText
        statisticsButton.contentTintColor = chrome.secondaryText
        readOnlyButton.contentTintColor = chrome.accent
        if !statisticsButton.attributedTitle.string.isEmpty { setStatistics(statisticsButton.attributedTitle.string) }
        if !editorConfigButton.attributedTitle.string.isEmpty { setTitle(editorConfigButton.attributedTitle.string, of: editorConfigButton) }
        previewModeControl.selectedSegmentBezelColor = chrome.accent.withAlphaComponent(0.35)
        for popup in [syntaxPopup, lineEndingPopup, encodingPopup] {
            popup.contentTintColor = chrome.secondaryText
            popup.needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let chrome = ChromeColors.current
        chrome.background.setFill()
        dirtyRect.intersection(bounds).fill()
        chrome.separator.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill() // 顶部分隔线（flipped 坐标）
    }

    override var isFlipped: Bool { true }

    private func rebuildEncodingItems(current: FileEncoding?) {
        encodingPopup.removeAllItems()
        for (index, encoding) in FileEncoding.presets.enumerated() {
            encodingPopup.addItem(withTitle: encoding.name)
            encodingPopup.lastItem?.tag = index
        }
        if let current, current.presetTag < 0 {
            encodingPopup.menu?.insertItem(.separator(), at: 0)
            let item = NSMenuItem(title: current.name, action: nil, keyEquivalent: "")
            item.tag = -1
            encodingPopup.menu?.insertItem(item, at: 0)
        }
    }

    /// 显示统计文字；nil 时隐藏
    func setStatistics(_ text: String?) {
        statisticsButton.isHidden = text == nil
        statisticsSeparator.isHidden = text == nil
        if let text {
            statisticsButton.attributedTitle = NSAttributedString(string: text, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
                .foregroundColor: ChromeColors.current.secondaryText,
            ])
        }
    }

    /// 显示规则来自哪个目录的 .editorconfig（近的在前）；为空时隐藏
    func setEditorConfig(_ directories: [String]) {
        editorConfigButton.isHidden = directories.isEmpty
        editorConfigSeparator.isHidden = directories.isEmpty
        guard let nearest = directories.first else { return }
        setTitle((nearest as NSString).lastPathComponent.appending("/\(EditorConfigStore.fileName)").replacingOccurrences(of: "//", with: "/"), of: editorConfigButton)
        let paths = directories.map { ((($0 as NSString).appendingPathComponent(EditorConfigStore.fileName)) as NSString).abbreviatingWithTildeInPath }
        editorConfigButton.toolTip = String(localized: "Settings for this file come from:") + "\n" + paths.joined(separator: "\n")
    }

    private func setTitle(_ text: String, of button: NSButton) {
        button.attributedTitle = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: ChromeColors.current.secondaryText,
        ])
    }

    /// 显示 Git 分支；nil 时隐藏
    func setBranch(_ name: String?) {
        branchView.isHidden = name == nil
        branchSeparator.isHidden = name == nil
        branchLabel.stringValue = name ?? ""
        branchView.toolTip = name.map { String(localized: "Git branch: \($0)") }
    }

    /// 显示当前的预览模式；nil 时隐藏（不是 Markdown 文档）
    func setPreviewMode(_ mode: MarkdownPreviewMode?) {
        previewModeControl.isHidden = mode == nil
        previewModeSeparator.isHidden = mode == nil
        if let mode { previewModeControl.selectedSegment = MarkdownPreviewMode.allCases.firstIndex(of: mode) ?? 0 }
    }

    static let plainTextTitle = String(localized: "Plain Text")

    /// 语言列表（语法定义重新加载后重建）
    func rebuildSyntaxItems() {
        let selected = syntaxPopup.titleOfSelectedItem
        syntaxPopup.removeAllItems()
        syntaxPopup.addItem(withTitle: Self.plainTextTitle)
        syntaxPopup.menu?.addItem(.separator())
        for definition in SyntaxDefinitions.all {
            syntaxPopup.addItem(withTitle: definition.name)
            syntaxPopup.lastItem?.representedObject = definition.name
        }
        if let selected { syntaxPopup.selectItem(withTitle: selected) }
    }

    func update(syntax: SyntaxDefinition?) {
        syntaxPopup.selectItem(withTitle: syntax?.name ?? Self.plainTextTitle)
    }

    func update(lineEnding: LineEnding, encoding: FileEncoding) {
        lineEndingPopup.selectItem(withTag: lineEnding.tag)
        if encoding.presetTag < 0 || encodingPopup.menu?.item(withTag: -1) != nil {
            rebuildEncodingItems(current: encoding)
        }
        encodingPopup.selectItem(withTag: encoding.presetTag)
    }
}
