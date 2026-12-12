import AppKit
import EditorCore

/// 查找与替换窗口：作用于最前面的编辑器（或全部打开的文档），带历史记录、正则片段和「全部查找」结果列表
final class FindPanelController: NSWindowController, NSWindowDelegate, NSTextViewDelegate,
                                 NSOutlineViewDataSource, NSOutlineViewDelegate {
    static let shared = FindPanelController()

    enum Field { case find, replace }

    private let state = FindState.shared
    private let findInput = FindInputView(placeholder: String(localized: "Find (⌥↩ for a new line)"), showsCount: true)
    private let replaceInput = FindInputView(placeholder: String(localized: "Replace with"), showsCount: false)
    private let regexButton = FindPanelController.toggle(".*", tip: String(localized: "Regular Expression"))
    private let caseButton = FindPanelController.toggle("Aa", tip: String(localized: "Case Sensitive"))
    private let wordButton = FindPanelController.toggle("\\b", tip: String(localized: "Whole Words"))
    private let wrapButton = FindPanelController.toggle(symbol: "repeat", tip: String(localized: "Wrap Around"))
    private let dotAllButton = FindPanelController.toggle(".↵", tip: String(localized: "Dot Matches Line Breaks"))
    private let regexMenuButton = NSPopUpButton(frame: .zero, pullsDown: true)
    private let scopeControl = NSSegmentedControl()

    private let topStack = NSStackView()
    private let resultsBox = NSView()
    private let resultsTitle = NSTextField(labelWithString: "")
    private let outline = FindResultsOutlineView()
    private var topToBottom: NSLayoutConstraint!
    private var resultsToBottom: NSLayoutConstraint!
    /// 结果列表的高度：优先级高于窗口保持原大小（500）、低于拖动改变窗口大小（510）
    private var resultsHeight: NSLayoutConstraint!

    private var groups: [ResultGroup] = []
    /// 正在把状态写回输入框（不当作用户输入）
    private var isSyncingFields = false

    private init() {
        let panel = FindPanel(contentRect: NSRect(x: 0, y: 0, width: 620, height: 220),
                              styleMask: [.titled, .closable, .resizable, .utilityWindow],
                              backing: .buffered, defer: true)
        panel.title = String(localized: "Find and Replace")
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.isReleasedWhenClosed = false
        panel.autorecalculatesKeyViewLoop = true
        super.init(window: panel)
        panel.delegate = self
        buildContent()
        syncFieldsFromState()
        panel.initialFirstResponder = findInput.textView
        if !panel.setFrameUsingName("FindPanel") { panel.center() }
        panel.setFrameAutosaveName("FindPanel")
        setResultsVisible(false)

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(stateDidChange(_:)), name: .findStateDidChange, object: nil)
        center.addObserver(self, selector: #selector(mainWindowDidChange(_:)), name: NSWindow.didBecomeMainNotification, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 界面

    private func buildContent() {
        guard let panel = window else { return }
        let root = NSView()

        for input in [findInput, replaceInput] {
            input.textView.delegate = self
            input.historyButton.target = self
            input.historyButton.action = #selector(showHistory(_:))
        }
        let findLabel = Self.label(String(localized: "Find"))
        let replaceLabel = Self.label(String(localized: "Replace"))
        // 标签列宽按译文取最宽的，下面几行与输入框左对齐
        let labelWidth = ceil(max(44, findLabel.fittingSize.width, replaceLabel.fittingSize.width))
        let grid = NSGridView(views: [[findLabel, findInput], [replaceLabel, replaceInput]])
        grid.rowSpacing = 8
        grid.columnSpacing = 10
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 0).width = labelWidth
        grid.rowAlignment = .none
        for row in 0..<2 { grid.cell(atColumnIndex: 0, rowIndex: row).yPlacement = .top }

        for button in [regexButton, caseButton, wordButton, dotAllButton] {
            button.target = self
            button.action = #selector(optionChanged(_:))
        }
        wrapButton.target = self
        wrapButton.action = #selector(optionChanged(_:))
        buildRegexMenu()
        let separator = NSBox()
        separator.boxType = .separator
        separator.heightAnchor.constraint(equalToConstant: 16).isActive = true
        let optionsRow = NSStackView(views: [regexButton, caseButton, wordButton, wrapButton, dotAllButton, separator, regexMenuButton])
        optionsRow.spacing = 6

        scopeControl.segmentCount = 3
        scopeControl.trackingMode = .selectOne
        scopeControl.controlSize = .small
        for (index, title) in [String(localized: "Current Document"), String(localized: "Selection"),
                               String(localized: "All Open Documents")].enumerated() {
            scopeControl.setLabel(title, forSegment: index)
        }
        scopeControl.target = self
        scopeControl.action = #selector(scopeChanged(_:))
        let scopeLabel = NSTextField(labelWithString: String(localized: "Scope"))
        scopeLabel.font = .systemFont(ofSize: 12)
        scopeLabel.textColor = .secondaryLabelColor
        let scopeRow = NSStackView(views: [scopeLabel, scopeControl])
        scopeRow.spacing = 10

        let navigation = NSSegmentedControl(images: [
            NSImage(systemSymbolName: "chevron.left", accessibilityDescription: String(localized: "Previous")) ?? NSImage(),
            NSImage(systemSymbolName: "chevron.right", accessibilityDescription: String(localized: "Next")) ?? NSImage(),
        ], trackingMode: .momentary, target: self, action: #selector(navigate(_:)))
        navigation.setToolTip(String(localized: "Previous (⇧⌘G)"), forSegment: 0)
        navigation.setToolTip(String(localized: "Next (⌘G)"), forSegment: 1)
        let buttonsRow = NSStackView(views: [
            Self.button(String(localized: "Replace All"), self, #selector(replaceAllClicked(_:))),
            Self.button(String(localized: "Replace"), self, #selector(replaceClicked(_:))),
            Self.button(String(localized: "Replace & Find"), self, #selector(replaceAndFindClicked(_:))),
            NSView(),
            Self.button(String(localized: "Select All"), self, #selector(selectAllClicked(_:))),
            Self.button(String(localized: "Find All"), self, #selector(findAllClicked(_:))),
            navigation,
        ])
        buttonsRow.spacing = 6
        buttonsRow.views[3].setContentHuggingPriority(.init(1), for: .horizontal)

        // 选项、范围、按钮三行与输入框左对齐
        let lower = NSStackView(views: [optionsRow, scopeRow, buttonsRow])
        lower.orientation = .vertical
        lower.alignment = .leading
        lower.spacing = 10
        lower.edgeInsets = NSEdgeInsets(top: 0, left: labelWidth + 10, bottom: 0, right: 0)

        topStack.orientation = .vertical
        topStack.alignment = .leading
        topStack.spacing = 12
        topStack.edgeInsets = NSEdgeInsets(top: 10, left: 16, bottom: 14, right: 16)
        topStack.setViews([grid, lower], in: .top)
        topStack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(topStack)

        buildResults()
        resultsBox.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(resultsBox)

        topToBottom = topStack.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        resultsToBottom = resultsBox.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        NSLayoutConstraint.activate([
            topStack.topAnchor.constraint(equalTo: root.topAnchor),
            topStack.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            topStack.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            grid.trailingAnchor.constraint(equalTo: topStack.trailingAnchor, constant: -16),
            lower.trailingAnchor.constraint(equalTo: topStack.trailingAnchor, constant: -16),
            buttonsRow.trailingAnchor.constraint(equalTo: lower.trailingAnchor),
            findInput.trailingAnchor.constraint(equalTo: grid.trailingAnchor),
            resultsBox.topAnchor.constraint(equalTo: topStack.bottomAnchor),
            resultsBox.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            resultsBox.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            root.widthAnchor.constraint(greaterThanOrEqualToConstant: 560),
        ])
        panel.contentView = root
    }

    private func buildResults() {
        let separator = NSBox()
        separator.boxType = .separator
        resultsTitle.font = .systemFont(ofSize: 12, weight: .semibold)
        resultsTitle.lineBreakMode = .byTruncatingTail
        let toggleAll = NSButton(title: String(localized: "Expand / Collapse All"), target: self, action: #selector(toggleExpandAll(_:)))
        toggleAll.isBordered = false
        toggleAll.font = .systemFont(ofSize: 12)
        toggleAll.contentTintColor = .secondaryLabelColor
        let close = NSButton(image: NSImage(systemSymbolName: "xmark", accessibilityDescription: String(localized: "Close")) ?? NSImage(),
                             target: self, action: #selector(closeResults(_:)))
        close.isBordered = false
        close.symbolConfiguration = .init(pointSize: 10, weight: .medium)
        close.toolTip = String(localized: "Close")
        let header = NSStackView(views: [resultsTitle, NSView(), toggleAll, close])
        header.edgeInsets = NSEdgeInsets(top: 0, left: 14, bottom: 0, right: 12)

        let column = NSTableColumn(identifier: .init("result"))
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        outline.style = .plain
        outline.rowHeight = 20
        outline.indentationPerLevel = 12
        outline.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        outline.dataSource = self
        outline.delegate = self
        outline.target = self
        outline.action = #selector(resultClicked(_:))
        outline.onReplace = { [weak self] in self?.replaceSelectedResult() }
        let scroll = NSScrollView()
        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        resultsHeight = scroll.heightAnchor.constraint(equalToConstant: 260)
        resultsHeight.priority = .init(505)

        let hint = NSTextField(labelWithString: String(localized: "Click or use ↑↓ to jump. ⌘↩ replaces only the selected result."))
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        hint.lineBreakMode = .byTruncatingTail

        for view in [separator, header, scroll, hint] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            resultsBox.addSubview(view)
        }
        NSLayoutConstraint.activate([
            separator.topAnchor.constraint(equalTo: resultsBox.topAnchor),
            separator.leadingAnchor.constraint(equalTo: resultsBox.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: resultsBox.trailingAnchor),
            header.topAnchor.constraint(equalTo: separator.bottomAnchor),
            header.leadingAnchor.constraint(equalTo: resultsBox.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: resultsBox.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: 28),
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: resultsBox.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: resultsBox.trailingAnchor),
            scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 80),
            resultsHeight,
            hint.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: 5),
            hint.leadingAnchor.constraint(equalTo: resultsBox.leadingAnchor, constant: 14),
            hint.trailingAnchor.constraint(lessThanOrEqualTo: resultsBox.trailingAnchor, constant: -14),
            hint.bottomAnchor.constraint(equalTo: resultsBox.bottomAnchor, constant: -6),
        ])
    }

    /// 显示或收起结果列表：收起时窗口只有上半部分高，不能纵向拉伸
    private func setResultsVisible(_ visible: Bool) {
        guard let panel = window, let root = panel.contentView else { return }
        resultsBox.isHidden = !visible
        // 先停用再启用，免得两条底边约束同时生效
        if visible { topToBottom.isActive = false; resultsToBottom.isActive = true } else { resultsToBottom.isActive = false; topToBottom.isActive = true }
        root.layoutSubtreeIfNeeded()
        let topHeight = topStack.fittingSize.height
        panel.contentMaxSize = NSSize(width: 4000, height: visible ? 4000 : topHeight)
        panel.contentMinSize = NSSize(width: 560, height: visible ? topHeight + 150 : topHeight)
        let height = visible ? max(root.frame.height, root.fittingSize.height) : topHeight
        guard abs(height - root.frame.height) > 0.5 else { return }
        let old = panel.frame
        var frame = panel.frameRect(forContentRect: NSRect(x: 0, y: 0, width: root.frame.width, height: height))
        frame.origin = NSPoint(x: old.minX, y: old.maxY - frame.height)
        panel.setFrame(frame, display: true, animate: panel.isVisible)
    }

    /// 用户拖动窗口改变高度后，记住结果列表的高度
    func windowDidEndLiveResize(_ notification: Notification) {
        guard !resultsBox.isHidden, let scroll = outline.enclosingScrollView else { return }
        resultsHeight.constant = scroll.frame.height
    }

    private func buildRegexMenu() {
        regexMenuButton.controlSize = .small
        regexMenuButton.font = .systemFont(ofSize: 12)
        regexMenuButton.bezelStyle = .recessed
        regexMenuButton.toolTip = String(localized: "Insert a regular expression token")
        let menu = NSMenu()
        menu.addItem(withTitle: String(localized: "Insert Regex"), action: nil, keyEquivalent: "")
        let tab = NSTextTab(textAlignment: .right, location: 230)
        let style = NSMutableParagraphStyle()
        style.tabStops = [tab]
        for group in Self.regexTokens {
            if menu.items.count > 1 { menu.addItem(.separator()) }
            for token in group {
                let item = NSMenuItem(title: token.title, action: #selector(insertRegexToken(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = [token.prefix, token.suffix]
                let title = NSMutableAttributedString(string: token.title + "\t", attributes: [.font: NSFont.menuFont(ofSize: 0), .paragraphStyle: style])
                title.append(NSAttributedString(string: token.prefix + token.suffix, attributes: [
                    .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
                    .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: style,
                ]))
                item.attributedTitle = title
                menu.addItem(item)
            }
        }
        menu.addItem(.separator())
        let reference = NSMenuItem(title: String(localized: "Regular Expression Reference…"), action: #selector(openRegexReference(_:)), keyEquivalent: "")
        reference.target = self
        menu.addItem(reference)
        regexMenuButton.menu = menu
    }

    private struct RegexToken {
        let title: String
        let prefix: String
        let suffix: String
        init(_ title: String, _ prefix: String, _ suffix: String = "") {
            self.title = title
            self.prefix = prefix
            self.suffix = suffix
        }
    }

    /// 「插入正则」菜单：有 suffix 的包住选中的文字
    private static let regexTokens: [[RegexToken]] = [
        [
            RegexToken(String(localized: "Any Character"), "."),
            RegexToken(String(localized: "Digit"), "\\d"),
            RegexToken(String(localized: "Word Character"), "\\w"),
            RegexToken(String(localized: "Whitespace"), "\\s"),
            RegexToken(String(localized: "Chinese Character"), "\\p{Han}"),
            RegexToken(String(localized: "Character Set"), "[", "]"),
        ],
        [
            RegexToken(String(localized: "Beginning of Line"), "^"),
            RegexToken(String(localized: "End of Line"), "$"),
            RegexToken(String(localized: "Word Boundary"), "\\b"),
        ],
        [
            RegexToken(String(localized: "Zero or More"), "*"),
            RegexToken(String(localized: "One or More"), "+"),
            RegexToken(String(localized: "Zero or One"), "?"),
            RegexToken(String(localized: "Zero or More (Lazy)"), "*?"),
            RegexToken(String(localized: "n to m Times"), "{n,m}"),
        ],
        [
            RegexToken(String(localized: "Capture Group"), "(", ")"),
            RegexToken(String(localized: "Named Group"), "(?<name>", ")"),
            RegexToken(String(localized: "Non-capturing Group"), "(?:", ")"),
            RegexToken(String(localized: "Lookahead"), "(?=", ")"),
            RegexToken(String(localized: "Lookbehind"), "(?<=", ")"),
            RegexToken(String(localized: "Or"), "|"),
        ],
    ]

    // MARK: 打开、关闭

    /// 打开窗口；focus 为要放光标的输入框（nil 不改焦点）
    func show(focus: Field?) {
        syncFieldsFromState()
        showWindow(nil)
        state.isActive = true
        if let focus {
            let textView = focus == .find ? findInput.textView : replaceInput.textView
            window?.makeFirstResponder(textView)
            textView.selectAll(nil)
        }
        targetEditor?.updateFindStatus()
    }

    func windowWillClose(_ notification: Notification) {
        state.isActive = false
        groups = []
        outline.reloadData()
        setResultsVisible(false)
    }

    /// 查找命令作用的编辑器：主窗口里有焦点的那一栏，没有就取窗口的主编辑器
    var targetEditor: EditorViewController? {
        guard let window = NSApp.mainWindow else { return nil }
        var responder = window.firstResponder
        while let current = responder {
            if let editor = current as? EditorViewController { return editor }
            responder = current.nextResponder
        }
        return Self.firstEditor(in: window.contentViewController)
    }

    private static func firstEditor(in controller: NSViewController?) -> EditorViewController? {
        guard let controller else { return nil }
        if let editor = controller as? EditorViewController, editor.view.window != nil { return editor }
        for child in controller.children {
            if let editor = firstEditor(in: child) { return editor }
        }
        return nil
    }

    /// 编辑器报告「当前/总数」等状态；只显示目标编辑器的
    func editor(_ editor: EditorViewController, didUpdateStatus text: String, isError: Bool) {
        guard isWindowLoaded, editor === targetEditor else { return }
        setStatus(text, isError: isError)
    }

    private func setStatus(_ text: String, isError: Bool = false) {
        findInput.countLabel.stringValue = text
        findInput.countLabel.textColor = isError ? .systemRed : .secondaryLabelColor
    }

    @objc private func mainWindowDidChange(_ notification: Notification) {
        guard state.isActive else { return }
        if let editor = targetEditor { editor.updateFindStatus() } else { setStatus("") }
    }

    // MARK: 状态同步

    private func syncFieldsFromState() {
        isSyncingFields = true
        defer { isSyncingFields = false }
        if findInput.textView.string != state.query { findInput.textView.string = state.query }
        if replaceInput.textView.string != state.replacement { replaceInput.textView.string = state.replacement }
        let options = state.options
        regexButton.state = options.usesRegex ? .on : .off
        caseButton.state = options.ignoresCase ? .off : .on
        wordButton.state = options.wholeWord ? .on : .off
        dotAllButton.state = options.dotMatchesLineSeparators ? .on : .off
        dotAllButton.isEnabled = options.usesRegex
        wrapButton.state = state.wrapsAround ? .on : .off
        scopeControl.selectedSegment = state.scope.rawValue
    }

    @objc private func stateDidChange(_ notification: Notification) {
        syncFieldsFromState()
    }

    func textDidChange(_ notification: Notification) {
        guard !isSyncingFields, let textView = notification.object as? NSTextView else { return }
        if textView === findInput.textView {
            state.query = textView.string
        } else if textView === replaceInput.textView {
            state.replacement = textView.string
        }
    }

    func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.insertNewline(_:)):
            if textView === replaceInput.textView {
                replace(thenFind: true)
            } else {
                let backward = NSApp.currentEvent?.modifierFlags.contains(.shift) ?? false
                find(forward: !backward)
            }
            return true
        case #selector(NSResponder.insertTab(_:)):
            window?.selectNextKeyView(nil)
            return true
        case #selector(NSResponder.insertBacktab(_:)):
            window?.selectPreviousKeyView(nil)
            return true
        case #selector(NSResponder.cancelOperation(_:)), #selector(NSResponder.complete(_:)):
            window?.performClose(nil)
            return true
        default:
            return false
        }
    }

    // MARK: 选项

    @objc private func optionChanged(_ sender: NSButton) {
        if sender === wrapButton {
            state.wrapsAround = sender.state == .on
            return
        }
        state.options = FindOptions(usesRegex: regexButton.state == .on,
                                    ignoresCase: caseButton.state == .off,
                                    wholeWord: wordButton.state == .on,
                                    dotMatchesLineSeparators: dotAllButton.state == .on)
    }

    @objc private func scopeChanged(_ sender: NSSegmentedControl) {
        let scope = FindScope(rawValue: sender.selectedSegment) ?? .document
        if scope == .selection, targetEditor?.captureFindScope() != true {
            // 没有选区就没法限定范围
            NSSound.beep()
            sender.selectedSegment = state.scope.rawValue
            return
        }
        state.scope = scope
    }

    @objc private func insertRegexToken(_ sender: NSMenuItem) {
        guard let parts = sender.representedObject as? [String], parts.count == 2 else { return }
        let textView = findInput.textView
        window?.makeFirstResponder(textView)
        let selection = textView.selectedRange()
        let selected = (textView.string as NSString).substring(with: selection)
        let text = parts[0] + selected + parts[1]
        guard textView.shouldChangeText(in: selection, replacementString: text) else { return }
        textView.replaceCharacters(in: selection, with: text)
        textView.didChangeText()
        // 包住选中文字时选中原文；否则光标放在前缀之后
        let caret = selection.location + (parts[0] as NSString).length
        textView.setSelectedRange(NSRange(location: caret, length: (selected as NSString).length))
        if regexButton.state == .off {
            regexButton.state = .on
            optionChanged(regexButton)
        }
    }

    @objc private func openRegexReference(_ sender: Any?) {
        if let url = URL(string: "https://unicode-org.github.io/icu/userguide/strings/regexp.html") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: 历史记录

    @objc private func showHistory(_ sender: NSButton) {
        let isFind = sender === findInput.historyButton
        let items = isFind ? state.findHistory : state.replaceHistory
        let menu = NSMenu()
        if items.isEmpty {
            let empty = NSMenuItem(title: String(localized: "No History"), action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        }
        for entry in items {
            let item = NSMenuItem(title: FindHistory.title(for: entry), action: #selector(pickHistory(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = entry
            item.tag = isFind ? 0 : 1
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let clear = NSMenuItem(title: String(localized: "Clear History"), action: #selector(clearHistory(_:)), keyEquivalent: "")
        clear.target = self
        clear.tag = isFind ? 0 : 1
        clear.isEnabled = !items.isEmpty
        menu.addItem(clear)
        menu.autoenablesItems = false
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY + 4), in: sender)
    }

    @objc private func pickHistory(_ sender: NSMenuItem) {
        guard let entry = sender.representedObject as? String else { return }
        if sender.tag == 0 {
            state.query = entry
            window?.makeFirstResponder(findInput.textView)
        } else {
            state.replacement = entry
            syncFieldsFromState()
            window?.makeFirstResponder(replaceInput.textView)
        }
    }

    @objc private func clearHistory(_ sender: NSMenuItem) {
        if sender.tag == 0 { state.clearFindHistory() } else { state.clearReplaceHistory() }
    }

    // MARK: 查找、替换

    @objc private func navigate(_ sender: NSSegmentedControl) {
        find(forward: sender.selectedSegment == 1)
    }

    /// 查找下一处 / 上一处。范围是「所有打开的文档」时，当前文档找完了接着找下一个文档
    func find(forward: Bool, in editor: EditorViewController? = nil) {
        guard let editor = editor ?? targetEditor, !state.query.isEmpty else { return NSSound.beep() }
        state.recordQuery()
        let wraps = state.wrapsAround
        guard state.scope == .allDocuments else {
            if !editor.findMatch(forward: forward, wraps: wraps) { NSSound.beep() }
            return
        }
        if editor.findMatch(forward: forward, wraps: false) { return }
        guard let regex = currentRegex() else { return NSSound.beep() }
        let documents = Self.openDocuments()
        if let index = documents.firstIndex(where: { $0 === editor.document }) {
            var order = forward ? Array(documents[(index + 1)...]) : Array(documents[..<index].reversed())
            if wraps { order += forward ? Array(documents[..<index]) : Array(documents[(index + 1)...].reversed()) }
            for document in order {
                let text = document.textStorage.string
                let matches = regex.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
                    .filter { $0.range.length > 0 }
                if let match = forward ? matches.first : matches.last {
                    reveal(document, range: match.range, keepPanelKey: false)
                    return
                }
            }
        }
        if !(wraps && editor.findMatch(forward: forward, wraps: true)) { NSSound.beep() }
    }

    @objc private func replaceClicked(_ sender: Any?) { replace(thenFind: false) }
    @objc private func replaceAndFindClicked(_ sender: Any?) { replace(thenFind: true) }

    private func replace(thenFind: Bool) {
        guard let editor = targetEditor, !state.query.isEmpty else { return NSSound.beep() }
        state.recordReplacement()
        if !editor.replaceCurrentMatch(thenFind: thenFind) { NSSound.beep() }
    }

    @objc private func replaceAllClicked(_ sender: Any?) {
        guard !state.query.isEmpty else { return NSSound.beep() }
        state.recordReplacement()
        if state.scope == .allDocuments {
            guard let regex = currentRegex() else { return NSSound.beep() }
            let template = TextSearch.template(for: state.replacement, options: state.options)
            var total = 0, files = 0
            for document in Self.openDocuments() {
                let items = TextSearch.replacements(in: document.textStorage.string, regex: regex, template: template)
                guard !items.isEmpty else { continue }
                document.applyReplacements(items, actionName: String(localized: "Replace All"))
                total += items.count
                files += 1
            }
            if total == 0 { NSSound.beep() }
            setStatus(total == 0 ? String(localized: "No results") : String(localized: "Replaced \(total) in \(files) documents"), isError: total == 0)
        } else {
            guard let editor = targetEditor else { return NSSound.beep() }
            let count = editor.replaceAllMatches()
            if count == 0 { NSSound.beep() }
            setStatus(count == 0 ? String(localized: "No results") : String(localized: "Replaced \(count)"), isError: count == 0)
        }
        if !resultsBox.isHidden { findAll() }
    }

    @objc private func selectAllClicked(_ sender: Any?) { selectAll() }

    func selectAll() {
        guard let editor = targetEditor, !state.query.isEmpty else { return NSSound.beep() }
        state.recordQuery()
        if editor.selectAllMatches() {
            editor.view.window?.makeKeyAndOrderFront(nil)
        } else {
            NSSound.beep()
        }
    }

    @objc private func findAllClicked(_ sender: Any?) { findAll() }

    /// 全部查找：结果按文档分组列在窗口下半部
    func findAll() {
        guard !state.query.isEmpty else { return NSSound.beep() }
        state.recordQuery()
        let current = targetEditor
        var groups: [ResultGroup] = []
        var truncated = false
        if state.scope == .allDocuments {
            guard let regex = currentRegex() else { return NSSound.beep() }
            for document in Self.openDocuments() {
                let found = FindAll.results(in: document.textStorage.string, regex: regex)
                truncated = truncated || found.truncated
                if !found.results.isEmpty { groups.append(ResultGroup(document: document, results: found.results, isCurrent: document === current?.document)) }
            }
        } else {
            guard let editor = current, let found = editor.findAllResults() else { return NSSound.beep() }
            truncated = found.truncated
            if !found.results.isEmpty { groups.append(ResultGroup(document: editor.document, results: found.results, isCurrent: true)) }
        }
        self.groups = groups
        let total = groups.reduce(0) { $0 + $1.items.count }
        let count = truncated ? "\(total)+" : "\(total)"
        resultsTitle.stringValue = groups.count > 1
            ? String(localized: "\(count) results in \(groups.count) documents")
            : String(localized: "\(count) results")
        outline.reloadData()
        outline.expandItem(nil, expandChildren: true)
        setResultsVisible(true)
        if total == 0 { NSSound.beep() }
    }

    @objc private func closeResults(_ sender: Any?) {
        groups = []
        outline.reloadData()
        setResultsVisible(false)
    }

    @objc private func toggleExpandAll(_ sender: Any?) {
        let anyExpanded = groups.contains { outline.isItemExpanded($0) }
        if anyExpanded { outline.collapseItem(nil, collapseChildren: true) } else { outline.expandItem(nil, expandChildren: true) }
    }

    private func currentRegex() -> NSRegularExpression? {
        try? TextSearch.regex(pattern: state.query, options: state.options)
    }

    /// 所有打开的文档（按打开顺序）
    static func openDocuments() -> [Document] {
        NSDocumentController.shared.documents.compactMap { $0 as? Document }
    }

    /// 显示文档（切到它的窗口或标签）并选中 range
    private func reveal(_ document: Document, range: NSRange, keepPanelKey: Bool) {
        var editor: EditorViewController?
        if let project = ProjectWindowController.owner(of: document) {
            project.show(document)
            editor = project.existingEditor(for: document)
        } else {
            if document.windowControllers.isEmpty { document.makeWindowControllers() }
            let controller = document.windowControllers.compactMap { $0 as? DocumentWindowController }.first
            controller?.showWindow(nil)
            editor = controller?.editor
        }
        editor?.select(range: range)
        if keepPanelKey { window?.makeKey() }
    }

    // MARK: 结果列表

    @objc private func resultClicked(_ sender: Any?) {
        let row = outline.clickedRow >= 0 ? outline.clickedRow : outline.selectedRow
        revealResult(at: row)
    }

    private func revealResult(at row: Int) {
        guard let item = outline.item(atRow: row) as? ResultItem, let document = item.group.document else { return }
        reveal(document, range: item.result.range, keepPanelKey: true)
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        // 键盘上下移动时也跳转
        guard NSApp.currentEvent?.type == .keyDown else { return }
        revealResult(at: outline.selectedRow)
    }

    /// ⌘↩：只替换选中的这一条结果
    private func replaceSelectedResult() {
        let row = outline.selectedRow
        guard let item = outline.item(atRow: row) as? ResultItem, let document = item.group.document,
              let regex = currentRegex() else { return NSSound.beep() }
        let text = document.textStorage.string as NSString
        let range = item.result.range
        guard NSMaxRange(range) <= text.length,
              let match = regex.firstMatch(in: text as String, options: [.anchored, .withTransparentBounds, .withoutAnchoringBounds],
                                           range: NSRange(location: range.location, length: text.length - range.location)),
              match.range == range else { return NSSound.beep() }
        state.recordReplacement()
        let replacement = TextSearch.template(for: state.replacement, options: state.options).bound(to: regex).expand(match, in: text)
        document.applyReplacements([(range, replacement)], actionName: String(localized: "Replace"))
        // 同一文档里后面的结果跟着平移
        let delta = (replacement as NSString).length - range.length
        let group = item.group
        group.items.removeAll { $0 === item }
        for other in group.items where other.result.range.location > range.location {
            other.result.range.location += delta
        }
        if group.items.isEmpty { groups.removeAll { $0 === group } }
        outline.reloadData()
        outline.selectRowIndexes([min(row, outline.numberOfRows - 1)], byExtendingSelection: false)
    }

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        if let group = item as? ResultGroup { return group.items.count }
        return item == nil ? groups.count : 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        if let group = item as? ResultGroup { return group.items[index] }
        return groups[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        item is ResultGroup
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        let field = NSTextField(labelWithString: "")
        field.lineBreakMode = .byTruncatingTail
        if let group = item as? ResultGroup {
            let title = NSMutableAttributedString(string: group.document?.displayName ?? "", attributes: [
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.labelColor,
            ])
            var details: [String] = []
            if group.isCurrent { details.append(String(localized: "Current")) }
            if group.document?.isDocumentEdited == true { details.append(String(localized: "Unsaved")) }
            details.append("\(group.items.count)")
            title.append(NSAttributedString(string: "  " + details.joined(separator: " · "), attributes: [
                .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor,
            ]))
            field.attributedStringValue = title
        } else if let item = item as? ResultItem {
            let result = item.result
            let font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
            let text = NSMutableAttributedString(string: "\(result.line):\(result.column)\t", attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular), .foregroundColor: NSColor.secondaryLabelColor,
            ])
            let context = NSMutableAttributedString(string: result.context, attributes: [.font: font, .foregroundColor: NSColor.labelColor])
            if NSMaxRange(result.contextRange) <= context.length {
                context.addAttributes([.font: NSFont.monospacedSystemFont(ofSize: 11, weight: .bold),
                                       .backgroundColor: NSColor.findHighlightColor.withAlphaComponent(0.45)],
                                      range: result.contextRange)
            }
            text.append(context)
            let style = NSMutableParagraphStyle()
            style.tabStops = [NSTextTab(textAlignment: .left, location: 64)]
            style.lineBreakMode = .byTruncatingTail
            text.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: text.length))
            field.attributedStringValue = text
        }
        return field
    }

    // MARK: 控件工厂

    private static func label(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 13)
        label.alignment = .right
        return label
    }

    private static func toggle(_ title: String, tip: String) -> NSButton {
        let button = NSButton(title: title, target: nil, action: nil)
        button.setButtonType(.pushOnPushOff)
        button.bezelStyle = .recessed
        button.showsBorderOnlyWhileMouseInside = false
        button.controlSize = .small
        button.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
        button.toolTip = tip
        button.setAccessibilityLabel(tip)
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: 30).isActive = true
        return button
    }

    private static func toggle(symbol: String, tip: String) -> NSButton {
        let button = toggle("", tip: tip)
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
        button.imagePosition = .imageOnly
        button.symbolConfiguration = .init(pointSize: 11, weight: .medium)
        return button
    }

    private static func button(_ title: String, _ target: AnyObject, _ action: Selector) -> NSButton {
        let button = NSButton(title: title, target: target, action: action)
        button.bezelStyle = .push
        button.controlSize = .regular
        return button
    }
}

// MARK: - 结果模型

private final class ResultGroup {
    weak var document: Document?
    let isCurrent: Bool
    var items: [ResultItem] = []

    init(document: Document, results: [FindResult], isCurrent: Bool) {
        self.document = document
        self.isCurrent = isCurrent
        items = results.map { ResultItem(group: self, result: $0) }
    }
}

private final class ResultItem {
    unowned let group: ResultGroup
    var result: FindResult

    init(group: ResultGroup, result: FindResult) {
        self.group = group
        self.result = result
    }
}

// MARK: - 视图

/// Esc 关闭的查找面板
private final class FindPanel: NSPanel {
    override func cancelOperation(_ sender: Any?) {
        performClose(sender)
    }
}

/// 结果列表：⌘↩ 替换选中的结果
final class FindResultsOutlineView: NSOutlineView {
    var onReplace: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command, event.keyCode == 36 || event.keyCode == 76 {
            onReplace?()
            return
        }
        super.keyDown(with: event)
    }
}

/// 多行查找 / 替换输入框：左侧历史记录按钮，右上角可显示计数
final class FindInputView: NSView {
    let textView = FindTextView()
    let historyButton: NSButton
    let countLabel = NSTextField(labelWithString: "")
    private var isFocused = false { didSet { needsDisplay = true } }

    init(placeholder: String, showsCount: Bool) {
        let image = NSImage(systemSymbolName: "clock", accessibilityDescription: String(localized: "History")) ?? NSImage()
        historyButton = NSButton(image: image, target: nil, action: nil)
        super.init(frame: .zero)
        historyButton.isBordered = false
        historyButton.symbolConfiguration = .init(pointSize: 12, weight: .regular)
        historyButton.contentTintColor = .secondaryLabelColor
        historyButton.toolTip = String(localized: "History")

        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 0, height: 5)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
            .font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.placeholderTextColor,
        ])
        textView.onFocusChange = { [weak self] focused in self?.isFocused = focused }

        let scroll = NSScrollView()
        scroll.documentView = textView
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true

        countLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        countLabel.textColor = .secondaryLabelColor
        countLabel.alignment = .right
        countLabel.isHidden = !showsCount
        countLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        for view in [historyButton, scroll, countLabel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 48),
            widthAnchor.constraint(greaterThanOrEqualToConstant: 320),
            historyButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            historyButton.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            historyButton.widthAnchor.constraint(equalToConstant: 20),
            historyButton.heightAnchor.constraint(equalToConstant: 18),
            scroll.leadingAnchor.constraint(equalTo: historyButton.trailingAnchor, constant: 4),
            scroll.topAnchor.constraint(equalTo: topAnchor, constant: 1),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -1),
            countLabel.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            countLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            countLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: showsCount ? 56 : 0),
            scroll.trailingAnchor.constraint(equalTo: showsCount ? countLabel.leadingAnchor : trailingAnchor,
                                             constant: showsCount ? -6 : -4),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)
        NSColor.textBackgroundColor.setFill()
        path.fill()
        (isFocused ? NSColor.keyboardFocusIndicatorColor : NSColor.separatorColor).setStroke()
        path.lineWidth = isFocused ? 2 : 1
        path.stroke()
    }
}

/// 输入框里的文本视图：AppKit 会读 placeholderAttributedString 画占位文字
final class FindTextView: NSTextView {
    @objc var placeholderAttributedString: NSAttributedString?
    var onFocusChange: ((Bool) -> Void)?

    override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder()
        if result { onFocusChange?(true) }
        return result
    }

    override func resignFirstResponder() -> Bool {
        let result = super.resignFirstResponder()
        if result { onFocusChange?(false) }
        return result
    }
}
