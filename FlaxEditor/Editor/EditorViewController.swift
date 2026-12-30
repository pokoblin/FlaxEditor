import AppKit
import EditorCore

extension Notification.Name {
    /// 编辑器的大纲更新（object 为 EditorViewController）
    static let editorOutlineDidChange = Notification.Name("FlaxEditorOutlineDidChange")
    /// 编辑器的光标移动（object 为 EditorViewController）
    static let editorSelectionDidChange = Notification.Name("FlaxEditorSelectionDidChange")
}

/// 单个文档的编辑区：文本视图（含行号）+ 状态栏
final class EditorViewController: NSViewController, NSTextViewDelegate, NSMenuItemValidation {
    let document: Document

    private(set) var textView: EditorTextView!
    private(set) var scrollView: NSScrollView!
    /// 编辑区与 Markdown 预览的分栏
    private(set) var splitView: NSSplitView!
    /// Markdown 预览（显示时才有）
    var markdownPreview: MarkdownPreviewController?
    /// 本文档选的预览模式（只对 Markdown 生效）
    var previewMode: MarkdownPreviewMode = EditorSettings.shared.markdownPreviewMode
    /// 正在按预览的位置滚动编辑器（这时不反过来同步预览）
    var isScrollingFromPreview = false
    var needsPreviewSync = false
    var needsPreviewDividerPosition = false
    private var lineNumberView: LineNumberRulerView!
    let noticeBar = NoticeBarView()
    /// 用户关掉的提示（本次打开期间不再显示）
    var dismissedNotices: Set<EditorNotice> = []
    /// 从磁盘重新读入前的选区和滚动位置
    private var positionBeforeReload: (selection: NSRange, scrollOrigin: NSPoint)?
    let statusBar = StatusBarView()
    private let settings = EditorSettings.shared

    private(set) var highlighter: SyntaxHighlighter!
    private(set) var completion: CompletionController!
    private(set) var selectionInstances: SelectionInstanceHighlighter!
    /// 状态栏里「N 处相同」
    private var selectionInstanceCount: (value: Int, truncated: Bool)?
    private(set) var folding: FoldingController!
    /// 行号栏的 Git 改动标记
    private(set) var gitGutter: GitGutterController!
    /// 显示某处 Git 改动的浮层
    var gitChangePopover: NSPopover?
    /// 粘性滚动：顶部固定的函数、类型、标题
    private(set) var stickyScroll: StickyScrollView!
    /// 能固定在顶部的块（折叠块或大纲变化时重算）
    var stickyBlocks: [StickyScroll.Block] = []
    /// 智能扩选的历史（收缩用）
    var selectionExpansion = SelectionExpansionHistory()
    /// 上次整篇设到 textStorage 上的字体、文字颜色、段落样式
    private var appliedBaseAttributes: (NSFont, NSColor, NSParagraphStyle)?
    private var columnCache: (generation: Int, lineStart: Int, location: Int, column: Int)?
    private lazy var outlinePalette = OutlinePaletteController { [weak self] item in self?.jump(to: item) }
    /// 当前文档的大纲（后台随高亮一起提取）
    private(set) var outline: [OutlineItem] = []
    private(set) var lineIndex = LineIndex()
    private var findMatches: [NSTextCheckingResult] = []
    private var findRegex: NSRegularExpression?
    private var needsFindRefresh = false
    private var findRefreshWork: DispatchWorkItem?
    /// 后台查找的代数：每次重新查找或文本改动都加一，过期的结果丢掉
    private let findGeneration = AtomicCounter()
    private static let findQueue = DispatchQueue(label: "FlaxEditor.Find", qos: .userInitiated)
    private var findState: FindState { .shared }
    /// 查找窗口打开、且本编辑器在窗口中时才查找和高亮
    var isFindActive: Bool { findState.isActive && view.window != nil }
    /// 「仅在选区内」查找的范围（打开选项时的选区，随编辑平移）
    private var findScopes: [NSRange]?
    /// 多重替换「高亮」的范围（编辑后清除）
    var batchHighlights: [NSRange] = [] {
        didSet {
            if batchHighlights.isEmpty, !oldValue.isEmpty { clearFindHighlights(); applyFindHighlights() } else { applyFindHighlights() }
        }
    }
    /// 字数统计（后台计算）
    var statisticsWork: DispatchWorkItem?
    let statisticsCounter = AtomicCounter()

    /// 专注写作窗口里的编辑器：只有正文，没有状态栏、行号和预览
    let isWriting: Bool
    /// 仅预览时读到的位置（字符）
    var previewPosition: Int?
    private(set) lazy var outlineCard = OutlineCardController { [weak self] item in self?.jumpToHeading(item) }

    init(document: Document, isWriting: Bool = false) {
        self.document = document
        self.isWriting = isWriting
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 编辑器不再使用（关闭分屏、关闭标签）：把自己的 layoutManager 从文档的 textStorage 上摘下，
    /// 否则文档还开着时每次编辑都会在这个看不见的 layoutManager 上排版
    func detachFromDocument() {
        highlighter?.detach()
        guard isViewLoaded, let layoutManager = textView.layoutManager,
              document.textStorage.layoutManagers.contains(layoutManager) else { return }
        document.textStorage.removeLayoutManager(layoutManager)
    }

    // MARK: 视图搭建

    override func loadView() {
        // TextKit 1：手动搭建 storage → layoutManager → container → textView
        let layoutManager = EditorLayoutManager()
        layoutManager.allowsNonContiguousLayout = true
        document.textStorage.addLayoutManager(layoutManager)

        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layoutManager.addTextContainer(container)

        let textView = EditorTextView(frame: NSRect(x: 0, y: 0, width: 600, height: 400), textContainer: container)
        let folding = FoldingController(layoutManager: layoutManager)
        layoutManager.folding = folding
        textView.folding = folding
        self.folding = folding
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = false
        textView.usesFontPanel = false
        textView.smartInsertDeleteEnabled = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.textContainerInset = NSSize(width: 2, height: 4)
        textView.delegate = self
        textView.textSource = self
        self.textView = textView
        completion = CompletionController(editor: self)
        textView.completion = completion
        selectionInstances = SelectionInstanceHighlighter(textView: textView, completion: completion)
        selectionInstances.onChange = { [weak self] count, truncated in
            self?.selectionInstanceCount = count.map { ($0, truncated) }
            self?.updateStatus()
        }

        let scrollView = NSScrollView()
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.documentView = textView
        scrollView.contentView.postsBoundsChangedNotifications = true
        self.scrollView = scrollView

        let splitView = ChromeSplitView()
        splitView.isVertical = true
        splitView.dividerStyle = .thin
        splitView.delegate = self
        splitView.addArrangedSubview(scrollView)
        self.splitView = splitView

        let ruler = LineNumberRulerView(textView: textView, scrollView: scrollView)
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = true
        lineNumberView = ruler
        ruler.folding = folding
        folding.onChange = { [weak self] in
            guard let self else { return }
            self.textView.needsDisplay = true
            self.lineNumberView.needsDisplay = true
            self.updateStickyScroll()
        }

        let sticky = StickyScrollView(textView: textView, ruler: ruler)
        sticky.onSelect = { [weak self] block, row in self?.jumpToStickyHeader(block, row: row) }
        scrollView.addSubview(sticky)
        stickyScroll = sticky

        statusBar.syntaxPopup.target = self
        statusBar.syntaxPopup.action = #selector(changeSyntax(_:))
        statusBar.lineEndingPopup.target = self
        statusBar.lineEndingPopup.action = #selector(changeLineEnding(_:))
        statusBar.encodingPopup.target = self
        statusBar.encodingPopup.action = #selector(changeEncoding(_:))
        statusBar.statisticsButton.target = self
        statusBar.statisticsButton.action = #selector(cycleStatisticsMetric(_:))
        statusBar.readOnlyButton.action = #selector(AppDelegate.toggleReadOnly(_:))
        setUpOutlineRing()
        statusBar.previewModeControl.target = self
        statusBar.previewModeControl.action = #selector(changeMarkdownPreviewMode(_:))

        // 根视图：提示条 / 编辑区 / 状态栏
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 860, height: 620))
        for subview in (isWriting ? [noticeBar, splitView] : [noticeBar, splitView, statusBar]) as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(subview)
            NSLayoutConstraint.activate([
                subview.leadingAnchor.constraint(equalTo: root.leadingAnchor),
                subview.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            ])
        }
        NSLayoutConstraint.activate([
            noticeBar.topAnchor.constraint(equalTo: root.topAnchor),
            splitView.topAnchor.constraint(equalTo: noticeBar.bottomAnchor),
            splitView.bottomAnchor.constraint(equalTo: isWriting ? root.bottomAnchor : statusBar.topAnchor),
            (isWriting ? splitView : statusBar).bottomAnchor.constraint(equalTo: root.bottomAnchor),
            splitView.heightAnchor.constraint(greaterThanOrEqualToConstant: 60),
        ])
        view = root
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(settingsDidChange(_:)), name: .editorSettingsDidChange, object: nil)
        center.addObserver(self, selector: #selector(documentDidReloadText(_:)), name: .documentDidReloadText, object: document)
        center.addObserver(self, selector: #selector(documentFormatDidChange(_:)), name: .documentFormatDidChange, object: document)
        center.addObserver(self, selector: #selector(documentWillReloadFromDisk(_:)), name: .documentWillReloadFromDisk, object: document)
        center.addObserver(self, selector: #selector(documentChangedOnDiskDidChange(_:)), name: .documentChangedOnDiskDidChange, object: document)
        center.addObserver(self, selector: #selector(documentSyntaxDidChange(_:)), name: .documentSyntaxDidChange, object: document)
        center.addObserver(self, selector: #selector(syntaxDefinitionsDidChange(_:)), name: .syntaxDefinitionsDidChange, object: nil)
        center.addObserver(self, selector: #selector(findStateDidChange(_:)), name: .findStateDidChange, object: nil)
        center.addObserver(self, selector: #selector(storageDidProcessEditing(_:)), name: NSTextStorage.didProcessEditingNotification, object: document.textStorage)
        center.addObserver(self, selector: #selector(scrollViewDidScroll(_:)), name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
        scrollView.contentView.postsFrameChangedNotifications = true
        center.addObserver(self, selector: #selector(scrollViewDidScroll(_:)), name: NSView.frameDidChangeNotification, object: scrollView.contentView)

        highlighter = SyntaxHighlighter(textView: textView, storage: document.textStorage)
        highlighter.colors = settings.theme.syntaxColors
        highlighter.tabWidth = tabWidth
        highlighter.onOutlineChange = { [weak self] items in
            guard let self, items != self.outline else { return }
            self.outline = items
            self.updateOutlineRing()
            NotificationCenter.default.post(name: .editorOutlineDidChange, object: self)
        }
        highlighter.onFoldRegionsChange = { [weak self] regions in
            guard let self else { return }
            // 大纲与折叠块同一轮送到（大纲在前），在这里重算粘性滚动的块
            self.stickyBlocks = StickyScroll.blocks(regions: regions, outline: self.outline, in: self.document.textStorage.string as NSString)
            self.folding.setRegions(regions)
        }
        highlighter.fileExtension = document.fileURL?.pathExtension
        highlighter.definition = document.syntax
        highlighter.textDidReload()
        statusBar.update(syntax: document.syntax)

        gitGutter = GitGutterController(document: document)
        gitGutter.onChange = { [weak self] marks in self?.lineNumberView.gitMarks = marks }
        gitGutter.onBranchChange = { [weak self] branch in self?.statusBar.setBranch(branch) }
        lineNumberView.onGitMarkClick = { [weak self] line in self?.showGitChange(atLine: line) }
        center.addObserver(self, selector: #selector(documentFileURLDidChange(_:)), name: .documentFileURLDidChange, object: document)
        center.addObserver(self, selector: #selector(documentConventionsDidChange(_:)), name: .documentConventionsDidChange, object: document)
        center.addObserver(self, selector: #selector(documentFormattingProblemDidChange(_:)), name: .documentFormattingProblemDidChange, object: document)
        statusBar.editorConfigButton.target = self
        statusBar.editorConfigButton.action = #selector(openEditorConfig(_:))

        rebuildLineIndex()
        applySettings()
        gitGutter.reload()
        statusBar.setEditorConfig(document.editorConfig.sources)
        updateStatus()
        scheduleStatistics()
        updateMarkdownPreview()
        updateNotice()
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        applyPreviewDividerPositionIfNeeded()
        if isWriting { updateWritingLayout() }
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        applyAppearance()
        if let markdownPreview, previewMode == .preview, isMarkdown {
            markdownPreview.focus()
        } else {
            view.window?.makeFirstResponder(textView)
        }
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        // 切换标签回来时，查找窗口开着就重新标出匹配
        if isFindActive { scheduleFindRefresh() }
    }

    /// 选中并滚动到指定范围（文件夹搜索结果跳转用）
    // MARK: 窗口恢复

    func restorationSnapshot() -> (selection: NSRange, scrollOrigin: NSPoint) {
        (textView.selectedRange(), scrollView.contentView.bounds.origin)
    }

    func applyRestoration(selection: NSRange, scrollOrigin: NSPoint) {
        let length = document.textStorage.length
        let location = min(selection.location, length)
        let range = NSRange(location: location, length: min(selection.length, length - location))
        folding.reveal(range)
        textView.setSelectedRange(range)
        // 窗口显示、排版完成后再滚动，否则会被打开时的滚动位置覆盖
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, let container = self.textView.textContainer else { return }
            let visible = NSRect(origin: scrollOrigin, size: self.scrollView.contentView.bounds.size)
            self.textView.layoutManager?.ensureLayout(forBoundingRect: visible, in: container)
            self.textView.scroll(scrollOrigin)
            // 记下的滚动位置看不到光标时（排版宽度变了等），以光标为准
            if let layoutManager = self.textView.layoutManager {
                let glyphs = layoutManager.glyphRange(forCharacterRange: NSRange(location: range.location, length: range.location < length ? 1 : 0), actualCharacterRange: nil)
                var caret = layoutManager.boundingRect(forGlyphRange: glyphs, in: container)
                caret.origin.y += self.textView.textContainerOrigin.y
                if !self.textView.visibleRect.intersects(caret.insetBy(dx: 0, dy: -1)) { self.textView.scrollRangeToVisible(range) }
            }
        }
    }

    /// 选区、滚动位置变了：让系统在下次保存窗口状态时重新记录
    private func invalidateRestoration() {
        view.window?.invalidateRestorableState()
        document.invalidateRestorableState()
    }

    func reveal(range: NSRange) {
        let length = document.textStorage.length
        let location = min(range.location, length)
        let target = NSRange(location: location, length: min(range.length, length - location))
        // 仅预览时编辑区不在窗口里：滚动预览
        if effectivePreviewMode == .preview, let markdownPreview {
            textView.setSelectedRange(target)
            let line = Double(lineIndex.line(at: location))
            markdownPreview.scroll(toLine: line, atBottom: false)
            // 程序滚动时预览不会报来位置
            previewDidScroll(line: line, atBottom: false)
            return
        }
        view.window?.makeFirstResponder(textView)
        folding.reveal(target)
        textView.setSelectedRange(target)
        textView.scrollRangeToVisible(target)
        if target.length > 0 { textView.showFindIndicator(for: target) }
    }

    // MARK: 设置 / 主题

    private func applyAppearance() {
        view.window?.appearance = settings.theme.appearance.flatMap { NSAppearance(named: $0) }
    }

    private func applySettings() {
        let theme = settings.theme
        let font = settings.font

        applyAppearance()

        let paragraph = NSMutableParagraphStyle()
        paragraph.tabStops = []
        paragraph.defaultTabInterval = CGFloat(tabWidth) * (" " as NSString).size(withAttributes: [.font: font]).width

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: theme.text,
            .paragraphStyle: paragraph,
        ]
        textView.backgroundColor = theme.background
        textView.insertionPointColor = theme.text
        textView.bracketHighlightColor = theme.bracketHighlight
        textView.selectedTextAttributes = [.backgroundColor: theme.selection]
        textView.currentLineColor = settings.highlightsCurrentLine ? theme.currentLine : nil
        textView.indentGuideColors = settings.showsIndentGuides ? Self.indentGuideColors(theme) : nil
        textView.selectionInstanceColor = theme.selectionInstance
        textView.defaultParagraphStyle = paragraph
        textView.typingAttributes = attributes
        scrollView.backgroundColor = theme.background
        stickyScroll.backgroundColor = theme.background
        stickyScroll.separatorColor = theme.lineNumber.withAlphaComponent(0.35)

        // 整篇重设属性很贵：只在字体、文字颜色、段落样式真的变了时做（其他设置变化不必）
        let storage = document.textStorage
        let baseAttributes = (font, theme.text, paragraph.copy() as! NSParagraphStyle)
        if appliedBaseAttributes.map({ !($0.0.isEqual(baseAttributes.0) && $0.1.isEqual(baseAttributes.1) && $0.2.isEqual(baseAttributes.2)) }) ?? true
            || storage.length > 0 && !(storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont == font) {
            appliedBaseAttributes = baseAttributes
            storage.beginEditing()
            storage.setAttributes(attributes, range: NSRange(location: 0, length: storage.length))
            storage.endEditing()
        }

        lineNumberView.font = .monospacedDigitSystemFont(ofSize: max(8, font.pointSize - 1.5), weight: .regular)
        lineNumberView.textColor = theme.lineNumber
        lineNumberView.currentTextColor = theme.currentLineNumber
        lineNumberView.backgroundColor = theme.background
        lineNumberView.showsGitColumn = settings.showsGitChanges
        lineNumberView.gitColors = (theme.gitAdded, theme.gitModified, theme.gitDeleted)
        scrollView.rulersVisible = settings.showsLineNumbers && !isWriting
        textView.isEditable = !settings.isReadOnly
        statusBar.readOnlyButton.isHidden = !settings.isReadOnly

        folding.lineHeightMultiple = CGFloat(settings.lineHeight)
        if let layoutManager = textView.layoutManager as? EditorLayoutManager {
            layoutManager.invisiblesFont = font
            layoutManager.invisiblesColor = theme.invisibles
            layoutManager.showsInvisibles = settings.showsInvisibles
            layoutManager.marksHiddenCharacters = settings.marksHiddenCharacters
        }
        folding.hiddenCharacterWidth = max(4, (font.pointSize * 0.5).rounded())
        folding.marksHiddenCharacters = settings.marksHiddenCharacters

        setWrapsLines(settings.wrapsLines || isWriting)
        if isWriting { applyWritingSettings() }
        highlighter?.colors = theme.syntaxColors
        highlighter?.tabWidth = tabWidth
        if isFindActive { scheduleFindRefresh() }
    }

    func setWrapsLines(_ wraps: Bool) {
        guard let container = textView.textContainer else { return }
        let huge = CGFloat.greatestFiniteMagnitude
        if wraps {
            scrollView.hasHorizontalScroller = false
            textView.isHorizontallyResizable = false
            textView.autoresizingMask = [.width]
            container.widthTracksTextView = true
            // 宽度取可见区：显示行号时行号栏占在剪裁视图的左边（bounds.minX 为负），要扣掉；文本容器再减去左右的 inset
            let clip = scrollView.contentView.bounds
            let width = clip.width - max(0, -clip.minX)
            textView.setFrameSize(NSSize(width: width, height: textView.frame.height))
            container.containerSize = NSSize(width: max(0, width - 2 * textView.textContainerInset.width), height: huge)
        } else {
            scrollView.hasHorizontalScroller = true
            textView.isHorizontallyResizable = true
            textView.autoresizingMask = []
            container.widthTracksTextView = false
            container.containerSize = NSSize(width: huge, height: huge)
        }
        textView.sizeToFit()
    }

    @objc private func settingsDidChange(_ notification: Notification) {
        applySettings()
        selectionInstances.settingsDidChange()
        highlighter.treeSitterSettingDidChange()
        gitGutter.settingsOrFileDidChange()
        scheduleStatistics()
        markdownPreview?.settingsDidChange()
        updateStickyScroll()
    }

    // MARK: 文本变化

    @objc private func documentDidReloadText(_ notification: Notification) {
        textView.resetEditingState()
        folding.reset()
        applySettings()
        highlighter.textDidReload()
        gitGutter.reload()
        markdownPreview?.setText(self.document.textStorage.string, immediately: true)
        updateNotice()
        // 别的程序改了文件后重新读入：留在原来的位置
        if let position = positionBeforeReload {
            positionBeforeReload = nil
            applyRestoration(selection: position.selection, scrollOrigin: position.scrollOrigin)
        }
    }

    @objc private func documentFileURLDidChange(_ notification: Notification) {
        gitGutter.settingsOrFileDidChange()
    }

    /// 生效的 .editorconfig 变了
    @objc private func documentConventionsDidChange(_ notification: Notification) {
        applySettings()
        textView.needsDisplay = true
        statusBar.setEditorConfig(document.editorConfig.sources)
        updateNotice()
    }

    @objc private func documentFormattingProblemDidChange(_ notification: Notification) {
        updateNotice()
    }

    /// 状态栏里点 .editorconfig：打开离文档最近的那份
    @objc private func openEditorConfig(_ sender: Any?) {
        guard let directory = document.editorConfig.sources.first else { return }
        let url = URL(fileURLWithPath: directory).appendingPathComponent(EditorConfigStore.fileName)
        NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, error in
            if let error, (error as? CocoaError)?.code != .userCancelled { NSApp.presentError(error) }
        }
    }

    /// 格式化会改动很多行：替换之后把光标放回原来的字旁边，折叠和屏幕上看到的内容也保持原样。
    /// 替换前调用，返回的闭包在替换后执行
    func keepPosition(through mapping: ReplacementMapping) -> () -> Void {
        guard isViewLoaded, let layoutManager = textView.layoutManager, let container = textView.textContainer else { return {} }
        let selections = textView.cursorSelections.map {
            TextSelection(anchor: mapping.map($0.anchor), head: mapping.map($0.head))
        }
        let folds = folding.folded
        let clip = scrollView.contentView
        let origin = clip.bounds.origin
        let inset = textView.textContainerOrigin.y
        // 可见区最上面一行的行首字符，和它离可见区上沿的距离
        var anchor: (location: Int, offset: CGFloat)?
        if origin.y > 0, layoutManager.numberOfGlyphs > 0 {
            let glyph = layoutManager.glyphIndex(for: NSPoint(x: 0, y: origin.y - inset), in: container)
            let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            anchor = (mapping.map(layoutManager.characterIndexForGlyph(at: glyph)), origin.y - fragment.minY)
        }
        return { [weak self] in
            guard let self else { return }
            // 格式化改到折叠里面时那一块会展开，折回去
            let string = self.document.textStorage.string as NSString
            self.folding.restore(folds.compactMap { mapping.map($0, in: string) })
            self.textView.setCursorSelections(selections, scroll: false)
            var target = origin
            let length = self.document.textStorage.length
            if let anchor, length > 0 {
                let range = NSRange(location: min(anchor.location, length - 1), length: 1)
                layoutManager.ensureLayout(forCharacterRange: range)
                let glyph = layoutManager.glyphIndexForCharacter(at: range.location)
                target.y = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY + anchor.offset
            }
            clip.scroll(to: clip.constrainBoundsRect(NSRect(origin: target, size: clip.bounds.size)).origin)
            self.scrollView.reflectScrolledClipView(clip)
        }
    }

    @objc private func documentWillReloadFromDisk(_ notification: Notification) {
        positionBeforeReload = restorationSnapshot()
    }

    @objc private func documentChangedOnDiskDidChange(_ notification: Notification) {
        if document.changedOnDisk { dismissedNotices.remove(.changedOnDisk) }
        updateNotice()
    }

    @objc private func documentSyntaxDidChange(_ notification: Notification) {
        highlighter.fileExtension = document.fileURL?.pathExtension
        highlighter.definition = document.syntax
        statusBar.update(syntax: document.syntax)
        updateMarkdownPreview()
    }

    @objc private func syntaxDefinitionsDidChange(_ notification: Notification) {
        statusBar.rebuildSyntaxItems()
        statusBar.update(syntax: document.syntax)
    }

    @objc private func documentFormatDidChange(_ notification: Notification) {
        updateStatus()
        updateNotice()
    }

    @objc private func storageDidProcessEditing(_ notification: Notification) {
        guard document.textStorage.editedMask.contains(.editedCharacters) else { return }
        // 行索引按编辑范围增量更新，大文件不必每次整篇重扫
        let storage = document.textStorage
        // 编辑来自同一文档的另一个窗格（或不经文本视图的替换）：自己的折叠也要跟着平移
        if !textView.hasPendingChanges {
            let edited = storage.editedRange
            folding.adjust(for: [RangeTracking.Change(range: NSRange(location: edited.location, length: edited.length - storage.changeInLength),
                                                      newLength: edited.length)])
        }
        lineNumberView.releaseLineIndex()
        lineIndex.update(editedRange: storage.editedRange, changeInLength: storage.changeInLength, in: storage.string as NSString)
        lineNumberView.lineIndex = lineIndex
        highlighter.textDidChange(editedRange: storage.editedRange, changeInLength: storage.changeInLength)
        completion.textDidChange()
        selectionInstances.textDidChange()
        gitGutter.textDidChange()
        markdownPreview?.setText(storage.string, immediately: false)
        // 改到首行（如新文档里写下 #!）时重新识别语言
        let firstLineEnd = lineIndex.count > 1 ? lineIndex.start(ofLine: 1) : Int.max
        if document.syntax == nil, document.textStorage.editedRange.location < firstLineEnd {
            DispatchQueue.main.async { [weak self] in self?.document.detectSyntax() }
        }
        if let scopes = findScopes {
            // 范围随编辑平移：编辑在前面的整体移动，落在范围里的跟着伸缩
            findScopes = RangeShifting.shift(scopes, editedRange: storage.editedRange, changeInLength: storage.changeInLength)
        }
        if !batchHighlights.isEmpty { batchHighlights = [] }
        if isFindActive { scheduleFindRefresh() }
        scheduleStatistics()
        // storage 处理编辑期间布局尚未更新，状态栏放到下一轮刷新
        DispatchQueue.main.async { [weak self] in
            self?.updateStatus()
            self?.updateStickyScroll()
            self?.updateOutlineRing()
        }
    }

    @objc private func scrollViewDidScroll(_ notification: Notification) {
        lineNumberView.needsDisplay = true
        highlighter?.visibleRangeDidChange()
        completion?.editorDidScroll()
        selectionInstances?.visibleRangeDidChange()
        if (isFindActive && !needsFindRefresh) || !batchHighlights.isEmpty { applyFindHighlights() }
        if markdownPreview != nil, !isScrollingFromPreview { schedulePreviewSync() }
        updateStickyScroll()
        updateOutlineRing()
        invalidateRestoration()
    }

    // MARK: 粘性滚动

    func updateStickyScroll() {
        stickyScroll?.update(blocks: stickyBlocks, lineIndex: lineIndex, enabled: settings.showsStickyScroll && !isWriting)
    }

    /// 点了顶部固定的一行：滚到那一行（它上面的各层仍固定着），光标放到行内容开头
    private func jumpToStickyHeader(_ block: StickyScroll.Block, row: Int) {
        guard let layoutManager = textView.layoutManager else { return }
        let text = document.textStorage.string as NSString
        guard block.lineStart < text.length else { return }
        var caret = block.lineStart
        while caret < text.length, [0x20, 0x09].contains(text.character(at: caret)) { caret += 1 }
        let glyph = layoutManager.glyphIndexForCharacter(at: block.lineStart)
        let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        let y = fragment.minY + textView.textContainerOrigin.y - CGFloat(row) * fragment.height
        textView.setSelectedRange(NSRange(location: caret, length: 0))
        let clip = scrollView.contentView
        clip.scroll(to: NSPoint(x: clip.bounds.minX, y: max(0, y)))
        scrollView.reflectScrolledClipView(clip)
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        if folding.hasFolds {
            // 编辑时选区先于折叠位置调整，等这一轮处理完再判断选区是否进了折叠
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                for selection in self.textView.cursorSelections { self.folding.reveal(selection.range) }
            }
        }
        invalidateRestoration()
        updateBracketHighlight()
        completion.selectionDidChange()
        selectionInstances.selectionDidChange()
        lineNumberView.needsDisplay = true
        updateStatus()
        if isWriting { writingSelectionDidChange() }
        if settings.showsStatistics { scheduleStatistics() }
        NotificationCenter.default.post(name: .editorSelectionDidChange, object: self)
    }

    func undoManager(for view: NSTextView) -> UndoManager? {
        document.undoManager
    }

    private func rebuildLineIndex() {
        lineIndex = LineIndex(string: document.textStorage.string as NSString)
        lineNumberView?.lineIndex = lineIndex
    }

    func updateStatus() {
        let text = document.textStorage.string as NSString
        let selection = textView.selectedRange()
        let location = min(selection.location, text.length)
        let line = lineIndex.line(at: location)
        let lineStart = lineIndex.start(ofLine: line)
        let column = column(at: location, lineStart: lineStart, in: text)

        var status = String(localized: "Line \(line + 1)  Column \(column)")
        if let cursors = textView.multiSelections {
            let selected = cursors.reduce(0) { $0 + $1.range.length }
            status += String(localized: "  ·  \(cursors.count) cursors") + (selected > 0 ? String(localized: ", \(selected) characters selected") : "")
        } else if selection.length > 0 {
            let lastLine = lineIndex.line(at: max(selection.location, NSMaxRange(selection) - 1))
            let lines = lastLine - line + 1
            status += String(localized: "  ·  \(selection.length) characters selected") + (lines > 1 ? String(localized: ", \(lines) lines") : "")
        }
        if let count = selectionInstanceCount {
            status += String(localized: "  ·  \(count.truncated ? "\(SelectionInstanceHighlighter.limit)+" : "\(count.value)") matches")
        }
        status += String(localized: "  ·  \(lineIndex.count) lines")
        statusBar.positionLabel.stringValue = status
        statusBar.update(lineEnding: document.lineEnding, encoding: document.fileEncoding)
    }

    /// 列号（按字素数，从 1 起）。很长的行（如压缩过的单行文件）每次都从行首数太慢：
    /// 文本没变、还在同一行时只数上次位置和这次位置之间的部分
    private func column(at location: Int, lineStart: Int, in text: NSString) -> Int {
        let generation = document.textGeneration
        let column: Int
        if let cache = columnCache, cache.generation == generation, cache.lineStart == lineStart {
            if location >= cache.location {
                column = cache.column + text.substring(with: NSRange(location: cache.location, length: location - cache.location)).count
            } else {
                column = cache.column - text.substring(with: NSRange(location: location, length: cache.location - location)).count
            }
        } else {
            column = text.substring(with: NSRange(location: lineStart, length: location - lineStart)).count + 1
        }
        columnCache = (generation, lineStart, location, column)
        return column
    }

    // MARK: 大纲

    /// 光标所在的大纲项（光标所在行上的项也算，哪怕光标在名称前面）
    var currentOutlineIndex: Int? {
        guard !outline.isEmpty else { return nil }
        let text = document.textStorage.string as NSString
        let location = min(textView.selectedRange().location, text.length)
        var lineEnd = 0
        text.getLineStart(nil, end: nil, contentsEnd: &lineEnd, for: NSRange(location: location, length: 0))
        return outlineIndex(at: max(location, lineEnd - 1), in: outline)
    }

    /// 跳到大纲项：选中名称并滚动到可见
    func jump(to item: OutlineItem) {
        reveal(range: item.range)
    }

    @objc func showOutlinePalette(_ sender: Any?) {
        guard let window = view.window else { return }
        outlinePalette.show(items: outline, current: currentOutlineIndex, attachedTo: window) { [weak self] location in
            (self?.lineIndex.line(at: location) ?? 0) + 1
        }
    }

    // MARK: 语法

    @objc func changeSyntax(_ sender: Any?) {
        let name: String?
        if let popup = sender as? NSPopUpButton {
            name = popup.selectedItem?.representedObject as? String
        } else {
            name = (sender as? NSMenuItem)?.representedObject as? String
        }
        document.selectSyntax(name.flatMap(SyntaxDefinitions.named))
    }

    // MARK: 换行符 / 编码

    @objc func changeLineEnding(_ sender: Any?) {
        guard let tag = Self.tag(of: sender), let ending = LineEnding(tag: tag) else { return }
        guard !settings.isReadOnly else {
            NSSound.beep()
            return updateStatus()
        }
        document.setLineEnding(ending)
    }

    @objc func changeEncoding(_ sender: Any?) {
        guard let tag = Self.tag(of: sender), FileEncoding.presets.indices.contains(tag) else {
            updateStatus()
            return
        }
        let target = FileEncoding.presets[tag]
        guard target != document.fileEncoding else { return }

        // 未修改的已存盘文件：询问是「按新编码重新解读」还是「转换为新编码」
        if document.fileURL != nil, !document.isDocumentEdited, target.encoding != document.fileEncoding.encoding,
           let window = view.window {
            let alert = NSAlert()
            alert.messageText = String(localized: "Switch to \(target.name)")
            alert.informativeText = String(localized: "“Reinterpret” reads the file again as \(target.name) (to fix garbled text).\n“Convert” keeps the text and saves it as \(target.name).")
            alert.addButton(withTitle: String(localized: "Reinterpret"))
            alert.addButton(withTitle: String(localized: "Convert"))
            alert.addButton(withTitle: String(localized: "Cancel"))
            alert.beginSheetModal(for: window) { [weak self] response in
                guard let self else { return }
                switch response {
                case .alertFirstButtonReturn:
                    do { try self.document.reinterpret(as: target.encoding) } catch { self.presentError(error) }
                case .alertSecondButtonReturn:
                    self.convertEncoding(to: target)
                default:
                    break
                }
                self.updateStatus()
            }
            return
        }
        convertEncoding(to: target)
    }

    private func convertEncoding(to target: FileEncoding) {
        guard !settings.isReadOnly else {
            NSSound.beep()
            return updateStatus()
        }
        if target.encode(document.textStorage.string) == nil {
            let alert = NSAlert()
            alert.messageText = String(localized: "Some characters can’t be represented in \(target.name)")
            alert.informativeText = String(localized: "If you switch anyway, saving will fail. UTF-8 is recommended.")
            alert.addButton(withTitle: String(localized: "Cancel"))
            alert.addButton(withTitle: String(localized: "Switch Anyway"))
            if let window = view.window {
                alert.beginSheetModal(for: window) { [weak self] response in
                    if response == .alertSecondButtonReturn { self?.document.setFileEncoding(target) }
                    self?.updateStatus()
                }
            }
            return
        }
        document.setFileEncoding(target)
    }

    /// 缩进参考线：普通的用不可见字符色再淡一些，光标所在块的用行号色
    static func indentGuideColors(_ theme: Theme) -> (normal: NSColor, active: NSColor) {
        (theme.invisibles.withAlphaComponent(0.45), theme.lineNumber.withAlphaComponent(0.75))
    }

    private static func tag(of sender: Any?) -> Int? {
        if let popup = sender as? NSPopUpButton { return popup.selectedTag() }
        if let item = sender as? NSMenuItem { return item.tag }
        return nil
    }

    // MARK: 查找菜单动作

    @objc func showFind(_ sender: Any?) {
        openFindPanel(focus: .find)
    }

    @objc func showReplace(_ sender: Any?) {
        openFindPanel(focus: .replace)
    }

    @objc func findNextMatch(_ sender: Any?) {
        if findState.query.isEmpty { return openFindPanel(focus: .find) }
        FindPanelController.shared.find(forward: true, in: self)
    }

    @objc func findPreviousMatch(_ sender: Any?) {
        if findState.query.isEmpty { return openFindPanel(focus: .find) }
        FindPanelController.shared.find(forward: false, in: self)
    }

    @objc func useSelectionForFind(_ sender: Any?) {
        let selection = textView.selectedRange()
        guard selection.length > 0 else { return }
        findState.query = (document.textStorage.string as NSString).substring(with: selection)
    }

    /// ⇧⌘E：所选文字填进「替换为」，并打开查找与替换窗口
    @objc func useSelectionForReplace(_ sender: Any?) {
        let selection = textView.selectedRange()
        guard selection.length > 0 else { return }
        findState.replacement = (document.textStorage.string as NSString).substring(with: selection)
        FindPanelController.shared.show(focus: .replace)
    }

    @objc func findAllMatches(_ sender: Any?) {
        if findState.query.isEmpty { return openFindPanel(focus: .find) }
        FindPanelController.shared.show(focus: nil)
        FindPanelController.shared.findAll()
    }

    @objc func selectAllFindMatches(_ sender: Any?) {
        if findState.query.isEmpty { return openFindPanel(focus: .find) }
        FindPanelController.shared.selectAll()
    }

    /// 打开查找与替换窗口：选中的单行文字作为查找词；范围是「选区」时，多行选区作为查找范围
    private func openFindPanel(focus: FindPanelController.Field) {
        let selection = textView.selectedRange()
        if selection.length > 0 {
            let selected = (document.textStorage.string as NSString).substring(with: selection)
            if findState.scope == .selection, selected.contains("\n") {
                _ = captureFindScope()
            } else if selection.length < 500, !selected.contains("\n") {
                findState.query = selected
            }
        }
        FindPanelController.shared.show(focus: focus)
    }

    // MARK: 查找实现

    /// 编辑后刷新匹配：在后台全文匹配，结果回来前查找、替换等命令仍会当场同步计算。
    /// 大文件打字时推迟到停顿之后，避免每次按键都复制全文。
    private func scheduleFindRefresh() {
        needsFindRefresh = true
        findGeneration.increment()
        findRefreshWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.needsFindRefresh else { return }
            self.refreshFindMatchesInBackground()
        }
        findRefreshWork = work
        let delay = document.textStorage.length > Self.largeTextLength ? 0.3 : 0
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private static let largeTextLength = 300_000

    /// 给可见区附近的匹配加背景色；全部匹配可能有上万处，只在滚动到时才上色
    func applyFindHighlights() {
        let ranges = batchHighlights.isEmpty ? (isFindActive ? findMatches.map(\.range) : []) : batchHighlights
        guard !ranges.isEmpty, let layoutManager = textView.layoutManager,
              let range = textView.visibleCharacterRange(margin: 4_000) else { return }
        layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: range)
        let color = settings.theme.findHighlight
        var low = 0, high = ranges.count
        while low < high {
            let mid = (low + high) / 2
            if NSMaxRange(ranges[mid]) <= range.location { low = mid + 1 } else { high = mid }
        }
        let end = NSMaxRange(range)
        var index = low
        while index < ranges.count, ranges[index].location < end {
            let match = ranges[index]
            if match.length > 0 {
                layoutManager.addTemporaryAttribute(.backgroundColor, value: color, forCharacterRange: NSIntersectionRange(match, range))
            }
            index += 1
        }
    }

    private func refreshFindMatchesIfNeeded() {
        if needsFindRefresh || findRegex == nil { refreshFindMatches() }
    }

    func clearFindHighlights() {
        guard let layoutManager = textView.layoutManager else { return }
        let fullRange = NSRange(location: 0, length: document.textStorage.length)
        layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: fullRange)
    }

    /// 重新计算所有匹配并高亮（当场算完，供需要立即拿到结果的命令用）
    private func refreshFindMatches() {
        guard let (regex, string, scopes) = prepareFindRefresh() else { return }
        showFindMatches(Self.matches(of: regex, in: string, scopes: scopes, isCancelled: { false }), regex: regex)
    }

    /// 在后台计算匹配，算完时文本和查询都没变才采用；completion 只在采用时调用
    private func refreshFindMatchesInBackground(completion: (@MainActor () -> Void)? = nil) {
        guard let (regex, string, scopes) = prepareFindRefresh(keepingMatches: true) else { return }
        // prepareFindRefresh 清掉了标记；结果回来前仍算作需要刷新，命令会同步重算
        needsFindRefresh = true
        let counter = findGeneration
        let generation = counter.value
        Self.findQueue.async { [weak self] in
            let matches = Self.matches(of: regex, in: string, scopes: scopes, isCancelled: { counter.value != generation })
            DispatchQueue.main.async {
                guard let self, counter.value == generation else { return }
                self.needsFindRefresh = false
                self.clearFindHighlights()
                self.showFindMatches(matches, regex: regex)
                completion?()
            }
        }
    }

    /// 重新查找前的准备：作废进行中的后台查找，编译查询；查询为空或无效时清空结果并返回 nil。
    /// keepingMatches 为 true 时先保留旧的匹配和高亮，等新结果回来再替换，免得闪烁。
    private func prepareFindRefresh(keepingMatches: Bool = false) -> (NSRegularExpression, String, [NSRange])? {
        needsFindRefresh = false
        findRefreshWork?.cancel()
        findGeneration.increment()
        let query = findState.query
        var regex: NSRegularExpression?
        var failure: String?
        if !query.isEmpty {
            do { regex = try TextSearch.regex(pattern: query, options: findState.options) } catch {
                failure = String(localized: "Invalid regular expression")
            }
        }
        guard let regex else {
            clearFindHighlights()
            findMatches = []
            findRegex = nil
            reportFindStatus(failure ?? "", isError: failure != nil)
            return nil
        }
        if !keepingMatches {
            clearFindHighlights()
            findMatches = []
            findRegex = nil
        }
        // 交给后台前复制：textStorage.string 是内部可变字符串
        let string = (document.textStorage.string as NSString).copy() as? String ?? ""
        let length = (string as NSString).length
        let scopes = findState.scope == .selection ? (findScopes ?? []) : [NSRange(location: 0, length: length)]
        return (regex, string, scopes.map { NSIntersectionRange($0, NSRange(location: 0, length: length)) })
    }

    nonisolated private static func matches(of regex: NSRegularExpression, in string: String, scopes: [NSRange],
                                isCancelled: () -> Bool) -> [NSTextCheckingResult] {
        var results: [NSTextCheckingResult] = []
        for scope in scopes {
            var count = 0
            regex.enumerateMatches(in: string, range: scope) { match, _, stop in
                if let match { results.append(match) }
                count += 1
                if count & 1023 == 0, isCancelled() { stop.pointee = true }
            }
            if isCancelled() { return [] }
        }
        return results
    }

    private func showFindMatches(_ matches: [NSTextCheckingResult], regex: NSRegularExpression) {
        findRegex = regex
        findMatches = matches
        applyFindHighlights()
        updateFindStatus()
    }

    /// 「当前/总数」交给查找窗口显示
    func updateFindStatus() {
        let total = findMatches.count
        guard total > 0 else {
            let query = findState.query
            if !query.isEmpty, (try? TextSearch.regex(pattern: query, options: findState.options)) == nil {
                reportFindStatus(String(localized: "Invalid regular expression"), isError: true)
            } else {
                reportFindStatus(query.isEmpty ? "" : String(localized: "No results"), isError: false)
            }
            return
        }
        let selection = textView.selectedRange()
        if let index = findMatches.firstIndex(where: { $0.range == selection }) {
            reportFindStatus("\(index + 1) / \(total)", isError: false)
        } else {
            reportFindStatus(String(localized: "\(total) matches"), isError: false)
        }
    }

    private func reportFindStatus(_ text: String, isError: Bool) {
        FindPanelController.shared.editor(self, didUpdateStatus: text, isError: isError)
    }

    /// 选中下一处 / 上一处匹配；wraps 为 false 时到头就停，返回是否找到
    @discardableResult
    private func selectMatch(forward: Bool, wraps: Bool) -> Bool {
        // 零宽匹配（^、$、前瞻）也能跳到：光标落在那里
        let candidates = findMatches.map(\.range)
        guard !candidates.isEmpty else { return false }
        let selection = textView.selectedRange()
        let found = forward
            ? candidates.first(where: { $0.location >= NSMaxRange(selection) && $0 != selection })
            : candidates.last(where: { NSMaxRange($0) <= selection.location && $0 != selection })
        guard let target = found ?? (wraps ? (forward ? candidates.first : candidates.last) : nil) else { return false }
        select(range: target)
        return true
    }

    /// 选中并显示一处匹配
    func select(range: NSRange) {
        let length = document.textStorage.length
        let location = min(range.location, length)
        let target = NSRange(location: location, length: min(range.length, length - location))
        folding.reveal(target)
        textView.setSelectedRange(target)
        textView.scrollRangeToVisible(target)
        textView.showFindIndicator(for: target)
        updateFindStatus()
    }

    private func replacementString(for match: NSTextCheckingResult, in string: String) -> String {
        guard let regex = findRegex else { return "" }
        let template = TextSearch.template(for: findState.replacement, options: findState.options).bound(to: regex)
        return template.expand(match, in: string as NSString)
    }

    @objc private func findStateDidChange(_ notification: Notification) {
        guard let reason = notification.userInfo?["reason"] as? FindState.Change else { return }
        if !findState.isActive {
            // 查找窗口关了：去掉高亮，下次用时重算
            guard reason == .activity else { return }
            findRefreshWork?.cancel()
            findGeneration.increment()
            needsFindRefresh = false
            findMatches = []
            findRegex = nil
            clearFindHighlights()
            applyFindHighlights()
            return
        }
        guard view.window != nil else { return }
        let isTarget = FindPanelController.shared.targetEditor === self
        guard isTarget, reason == .query, findState.searchesIncrementally else {
            if isTarget, document.textStorage.length <= Self.largeTextLength { refreshFindMatches() } else { scheduleFindRefresh() }
            return
        }
        // 增量查找：从当前选区起点开始找第一个匹配。大文件在后台算，输入查询时不卡
        let selectFirst: @MainActor () -> Void = { [weak self] in
            guard let self else { return }
            let selection = self.textView.selectedRange()
            let ranges = self.findMatches.map(\.range)
            if let match = ranges.first(where: { $0.location >= selection.location }) ?? (self.findState.wrapsAround ? ranges.first : nil) {
                self.select(range: match)
            }
        }
        if document.textStorage.length > Self.largeTextLength {
            refreshFindMatchesInBackground(completion: selectFirst)
        } else {
            refreshFindMatches()
            selectFirst()
        }
    }
}

// MARK: - 查找与替换窗口调用的操作

extension EditorViewController {
    /// 查找下一处 / 上一处，返回是否找到（wraps 为 false 时到头不回绕）
    func findMatch(forward: Bool, wraps: Bool) -> Bool {
        refreshFindMatchesIfNeeded()
        return selectMatch(forward: forward, wraps: wraps)
    }

    /// 替换当前选中的匹配。选区不是匹配时只查找下一处。thenFind：替换后接着选中下一处
    func replaceCurrentMatch(thenFind: Bool) -> Bool {
        guard textView.isEditable else { return false }
        refreshFindMatchesIfNeeded()
        let string = document.textStorage.string
        let selection = textView.selectedRange()
        guard let match = findMatches.first(where: { $0.range == selection }) else {
            return selectMatch(forward: true, wraps: findState.wrapsAround)
        }
        let replacement = replacementString(for: match, in: string)
        let length = (replacement as NSString).length
        let newSelection = thenFind ? NSRange(location: selection.location + length, length: 0)
                                    : NSRange(location: selection.location, length: length)
        textView.replace(ranges: [selection], with: [replacement], selectedRanges: [newSelection], actionName: String(localized: "Replace"))
        refreshFindMatches()
        if thenFind { selectMatch(forward: true, wraps: findState.wrapsAround) }
        return true
    }

    /// 全部替换（一步撤销），返回替换数
    func replaceAllMatches() -> Int {
        guard textView.isEditable else { return 0 }
        refreshFindMatches()
        let string = document.textStorage.string
        // 零宽匹配是在那里插入（如 ^ 给每行加前缀）；插入空串的跳过
        let items = findMatches.map { ($0.range, replacementString(for: $0, in: string)) }
            .filter { $0.0.length > 0 || !$0.1.isEmpty }
        guard !items.isEmpty else { return 0 }
        let ranges = items.map(\.0)
        let replacements = items.map(\.1)
        textView.replace(ranges: ranges, with: replacements, actionName: String(localized: "Replace All"))
        refreshFindMatches()
        return ranges.count
    }

    /// 用多光标选中全部匹配
    func selectAllMatches() -> Bool {
        refreshFindMatches()
        let ranges = findMatches.map(\.range)
        guard !ranges.isEmpty else { return false }
        view.window?.makeFirstResponder(textView)
        textView.setCursorSelections(ranges.map { TextSelection(range: $0) })
        updateFindStatus()
        return true
    }

    /// 「全部查找」的结果（在当前范围内）
    func findAllResults() -> (results: [FindResult], truncated: Bool)? {
        refreshFindMatchesIfNeeded()
        guard let regex = findRegex else { return nil }
        let scopes = findState.scope == .selection ? (findScopes ?? []) : nil
        return FindAll.results(in: document.textStorage.string, regex: regex, scopes: scopes)
    }

    /// 记下当前选区作为「选区」范围，没有选区时返回 false
    func captureFindScope() -> Bool {
        let selected = textView.cursorSelections.map(\.range).filter { $0.length > 0 }
        guard !selected.isEmpty else { return findScopes != nil }
        findScopes = selected
        if isFindActive { refreshFindMatches() }
        return true
    }

}

// MARK: - 菜单校验

extension EditorViewController {
    /// 分屏副栏显示的是别的文档时，保存、打印、版本等文档命令交给这一栏的文档，而不是窗口的文档
    override func supplementalTarget(forAction action: Selector, sender: Any?) -> Any? {
        // 专注写作窗口不属于任何文档，也走这里
        if view.window?.windowController?.document as? Document !== document, document.responds(to: action) {
            return document
        }
        return super.supplementalTarget(forAction: action, sender: sender)
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(toggleWritingMode(_:)):
            menuItem.state = isWriting ? .on : .off
        case #selector(changeLineEnding(_:)):
            menuItem.state = menuItem.tag == document.lineEnding.tag ? .on : .off
            return !settings.isReadOnly
        case #selector(changeEncoding(_:)):
            menuItem.state = menuItem.tag == document.fileEncoding.presetTag ? .on : .off
        case #selector(changeSyntax(_:)):
            menuItem.state = (menuItem.representedObject as? String) == document.syntax?.name ? .on : .off
        case #selector(showOutlinePalette(_:)):
            return !outline.isEmpty
        case #selector(compareWithSaved(_:)), #selector(showVersionHistory(_:)):
            return document.fileURL != nil
        case #selector(nextGitChange(_:)), #selector(previousGitChange(_:)), #selector(showGitChangeAtCursor(_:)),
             #selector(compareWithLastCommit(_:)):
            return document.fileURL != nil && GitRepository.executable != nil
        case #selector(revertGitChange(_:)), #selector(revertFileToLastCommit(_:)):
            return textView.isEditable && document.fileURL != nil && GitRepository.executable != nil
        case #selector(useSelectionForFind(_:)), #selector(useSelectionForReplace(_:)):
            return textView.selectedRange().length > 0
        default:
            if let valid = validateTextCommand(menuItem) { return valid }
            if let valid = validateBatchCommand(menuItem) { return valid }
            if let valid = validateFoldingCommand(menuItem) { return valid }
            if let valid = validateMarkdownPreviewCommand(menuItem) { return valid }
            if let valid = validateMarkdownFormatCommand(menuItem) { return valid }
            if let valid = validateReadOnlyCommand(menuItem) { return valid }
        }
        return true
    }
}
