import AppKit
import EditorCore

/// 单词补全：候选来自当前文档（离光标近的优先）、语言词表、同窗口其他标签、代码片段。
/// 输入单词的第 N 个字符后停顿约 80ms 自动弹出，⌥Esc 手动弹出；弹出后继续输入即时过滤。
final class CompletionController: NSObject {
    /// 用过的补全（全应用共享），给排序加权
    static var usage = CompletionUsage()

    private weak var editor: EditorViewController?
    private var textView: EditorTextView? { editor?.textView }
    private let popup = CompletionPopup()
    private var pending: DispatchWorkItem?
    /// 弹出时的单词开头位置；光标离开这个单词就关闭
    private var wordStart: Int?
    private var matches: [CompletionMatch] = []
    /// 正在补全 [[文件名]]（而不是单词）
    private var isWikiLink = false
    private var snippetsByName: [String: Snippet] = [:]
    /// 候选（不含过滤），同一单词开头内复用
    /// 上次收集的候选（已按当时的查询粗筛过）：同一个单词里继续输入、查询只变长时直接接着用
    private var cachedCandidates: (start: Int, query: String, version: Int, items: [CompletionCandidate])?
    private var textVersion = 0
    /// 最近一次收集候选和过滤的耗时（毫秒）
    /// 最近一次弹出 / 过滤的耗时（毫秒）：收集候选、排序、显示，以及从开始判断到显示完的总时间
    private(set) var lastTimings: (collect: Double, rank: Double, show: Double, total: Double) = (0, 0, 0, 0)

    var isVisible: Bool { popup.isVisible }

    init(editor: EditorViewController) {
        self.editor = editor
        super.init()
        popup.onAccept = { [weak self] index in self?.accept(index) }
        NotificationCenter.default.addObserver(self, selector: #selector(windowDidResignKey(_:)),
                                               name: NSWindow.didResignKeyNotification, object: nil)
    }

    @objc private func windowDidResignKey(_ notification: Notification) {
        if isVisible, (notification.object as? NSWindow) === textView?.window { close() }
    }

    /// 编辑器滚动了：弹出中则跟着挪位置
    func editorDidScroll() {
        guard isVisible, let textView, let start = wordStart else { return }
        let caret = textView.selectedRange().location
        guard caret >= start else { return close() }
        popup.reposition(for: textView, at: NSRange(location: start, length: caret - start))
    }

    private var settings: EditorSettings { .shared }

    // MARK: 事件

    /// 文本改动（输入、删除、撤销等）
    func textDidChange() {
        textVersion += 1
    }

    /// 键盘输入了文本：单词字符时安排弹出，弹出中则即时过滤
    func didInsert(_ text: String) {
        guard let textView, !textView.hasMarkedText() else { return close() }
        if isVisible {
            refresh(manual: false)
            return
        }
        if settings.completionEnabled, wikiPrefix() != nil { return refresh(manual: false) }
        guard settings.completionEnabled, text.utf16.count == 1, let c = text.utf16.first,
              rule.isWordCharacter(c) else { return }
        schedule()
    }

    /// 删除后：弹出中则重新过滤（单词删完就关闭）
    func didDelete() {
        if isVisible { refresh(manual: false) }
    }

    /// 选区变了：离开了正在补全的单词就关闭
    func selectionDidChange() {
        if isWikiLink {
            if isVisible, wikiPrefix()?.location != wordStart { close() }
            return
        }
        guard isVisible || pending != nil, let textView, let start = wordStart ?? currentPrefix()?.location else { return }
        let caret = textView.selectedRange()
        let prefix = rule.prefixRange(before: caret.location, in: textView.text)
        if caret.length > 0 || prefix.location != start || prefix.length == 0 { close() }
    }

    /// ⌥Esc：手动弹出（不看触发字数和是否在字符串里）
    func trigger() {
        pending?.cancel()
        pending = nil
        refresh(manual: true)
        if !isVisible { NSSound.beep() }
    }

    /// 弹出中时处理导航和确认键；返回 true 表示已处理
    func handle(_ selector: Selector) -> Bool {
        guard isVisible else {
            // 还没弹出就移动光标或换行：取消待弹出
            if pending != nil, selector != #selector(NSResponder.insertText(_:)) { cancelPending() }
            return false
        }
        switch selector {
        case #selector(NSResponder.moveUp(_:)): popup.move(by: -1)
        case #selector(NSResponder.moveDown(_:)): popup.move(by: 1)
        case #selector(NSResponder.scrollPageUp(_:)), #selector(NSResponder.pageUp(_:)): popup.move(by: -CompletionPopup.maxRows)
        case #selector(NSResponder.scrollPageDown(_:)), #selector(NSResponder.pageDown(_:)): popup.move(by: CompletionPopup.maxRows)
        case #selector(NSResponder.insertTab(_:)): accept(popup.selectedIndex)
        case #selector(NSResponder.insertNewline(_:)):
            guard settings.completionAcceptsReturn else { close(); return false }
            accept(popup.selectedIndex)
        case #selector(NSResponder.cancelOperation(_:)): close()
        case #selector(NSResponder.deleteBackward(_:)), #selector(NSResponder.deleteForward(_:)):
            return false
        default:
            close()
            return false
        }
        return true
    }

    func close() {
        cancelPending()
        wordStart = nil
        isWikiLink = false
        matches = []
        cachedCandidates = nil
        popup.hide()
    }

    private func cancelPending() {
        pending?.cancel()
        pending = nil
    }

    private func schedule() {
        cancelPending()
        // 等待弹出的 80ms 里先把要用的备好：浮窗、全文索引、片段库
        popup.prepare()
        editor?.document.words.prepare()
        _ = SnippetStore.shared.library.snippets(for: editor?.document.syntax?.name)
        let item = DispatchWorkItem { [weak self] in
            self?.pending = nil
            self?.refresh(manual: false)
        }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: item)
    }

    // MARK: 候选

    private var rule: CompletionWordRule { CompletionWordRule.rule(for: editor?.document.syntax?.name) }

    private func currentPrefix() -> NSRange? {
        guard let textView else { return nil }
        let caret = textView.selectedRange()
        guard caret.length == 0 else { return nil }
        return rule.prefixRange(before: caret.location, in: textView.text)
    }

    // MARK: [[文件名]]

    /// 光标前没写完的 [[ 后面已输入的部分
    private func wikiPrefix() -> NSRange? {
        guard let editor, editor.isMarkdown, let textView, textView.isEditable, textView.multiSelections == nil else { return nil }
        let caret = textView.selectedRange()
        guard caret.length == 0 else { return nil }
        return WikiLink.completionRange(in: textView.text, at: caret.location)
    }

    private func refreshWikiLinks() {
        guard let editor else { return close() }
        editor.wikiFiles { [weak self] files, source in
            // 列文件是异步的：回来时按当时的光标重新取
            guard let self, let textView = self.textView, textView.window != nil, !textView.hasMarkedText(),
                  let prefix = self.wikiPrefix() else { self?.close(); return }
            let query = textView.text.substring(with: prefix)
            let found = WikiLink.completions(query: query, files: files, from: source)
            guard !found.isEmpty else { return self.close() }
            self.matches = found
            self.isWikiLink = true
            self.wordStart = prefix.location
            self.popup.show(found, theme: self.settings.theme, font: self.settings.font, for: textView, at: prefix)
        }
    }

    /// 写入文件名，补上（或跳过已有的）右方括号
    private func acceptWikiLink(_ index: Int) {
        guard matches.indices.contains(index), let textView, let prefix = wikiPrefix() else { return close() }
        let name = matches[index].candidate.text
        close()
        let text = textView.text
        var end = NSMaxRange(prefix)
        while end < text.length, end < NSMaxRange(prefix) + 2, text.character(at: end) == 0x5D { end += 1 }
        let range = NSRange(location: prefix.location, length: end - prefix.location)
        let piece = MultiCursor.Piece(range: range, string: name + "]]", selection: NSRange(location: (name as NSString).length + 2, length: 0))
        guard let edit = MultiCursor.makeEdit(pieces: [piece]) else { return }
        textView.applyEdit(edit, actionName: String(localized: "Completion"))
    }

    private func refresh(manual: Bool) {
        if wikiPrefix() != nil { return refreshWikiLinks() }
        if isWikiLink { return close() }
        let refreshStart = CFAbsoluteTimeGetCurrent()
        guard let editor, let textView, textView.window != nil, !textView.hasMarkedText() else { return close() }
        let selections = textView.cursorSelections
        guard selections.allSatisfy(\.isEmpty), let prefix = currentPrefix(), prefix.length > 0 else { return close() }
        let text = textView.text
        let caret = NSMaxRange(prefix)
        if !manual, !isVisible {
            guard prefix.length >= settings.completionMinPrefix else { return close() }
            // 光标在单词中间时不自动弹出
            if caret < text.length, rule.isWordCharacter(text.character(at: caret)) { return close() }
            if !settings.completionInStringsAndComments, isInStringOrComment(caret) { return close() }
        }
        let query = text.substring(with: prefix)

        let collectStart = CFAbsoluteTimeGetCurrent()
        let candidates: [CompletionCandidate]
        if let cached = cachedCandidates, cached.start == prefix.location, query.hasPrefix(cached.query),
           cached.version == textVersion || isVisible {
            candidates = cached.items
        } else {
            candidates = collect(query: query, prefix: prefix, editor: editor, multiCursor: selections.count > 1)
            cachedCandidates = (prefix.location, query, textVersion, candidates)
        }
        let rankStart = CFAbsoluteTimeGetCurrent()
        matches = CompletionRanker.rank(query: query, candidates: candidates, usage: Self.usage)
        let showStart = CFAbsoluteTimeGetCurrent()
        guard !matches.isEmpty else { return close() }
        wordStart = prefix.location
        popup.show(matches, theme: settings.theme, font: settings.font, for: textView, at: prefix)
        let end = CFAbsoluteTimeGetCurrent()
        lastTimings = ((rankStart - collectStart) * 1000, (showStart - rankStart) * 1000, (end - showStart) * 1000,
                       (end - refreshStart) * 1000)
    }

    /// 光标前是否在字符串或注释里：当前行现场分词（输入中的行注释、单行字符串），
    /// 加上高亮器上一次的结果（跨行的块注释、多行字符串）
    private func isInStringOrComment(_ caret: Int) -> Bool {
        guard caret > 0, let editor else { return false }
        let location = caret - 1
        let text = editor.textView.text
        if let definition = editor.document.syntax {
            // 只拿出这一行来分词（整篇转成 String 会复制全文）
            let line = text.lineRange(for: NSRange(location: location, length: 0))
            let tokens = definition.tokenize(text.substring(with: line))
            let offset = location - line.location
            if tokens.contains(where: { [.comment, .string, .character].contains($0.kind) && NSLocationInRange(offset, $0.range) }) {
                return true
            }
        }
        guard let ranges = editor.highlighter.protectedRanges else { return false }
        // protectedRanges 按位置排好序，二分查找
        var low = 0, high = ranges.count - 1
        while low <= high {
            let mid = (low + high) / 2
            let range = ranges[mid]
            if location < range.location { high = mid - 1 }
            else if location >= NSMaxRange(range) { low = mid + 1 }
            else { return true }
        }
        return false
    }

    /// 收集候选：首字母相同、查询字符按顺序都出现（不分大小写）的才收
    private func collect(query: String, prefix: NSRange, editor: EditorViewController, multiCursor: Bool) -> [CompletionCandidate] {
        let text = editor.textView.text
        let rule = self.rule
        func sameStart(_ word: String) -> Bool { CompletionRanker.couldMatch(query, word) }

        // 当前文档：光标附近 ±8000 字符按距离（再远距离加分已经是 0）；全文索引补上远处的词
        let nearby = CompletionRanker.nearbyWords(in: text, around: NSMaxRange(prefix), window: 8_000, rule: rule,
                                                  startingLike: query).filter { sameStart($0.text) }
        let currentWord = text.substring(with: rule.wordRange(at: NSMaxRange(prefix), in: text))
        let words = editor.document.words
        words.prepare()
        let indexed = words.current.words(startingLike: query).compactMap { word -> CompletionCandidate? in
            guard sameStart(word) else { return nil }
            // 只出现在光标处的就是正在输入的这个词
            if word == currentWord, (words.current.counts[word] ?? 0) <= 1 { return nil }
            return CompletionCandidate(text: word, kind: .word)
        }

        // 语言词表
        let keywords = (editor.document.syntax?.vocabulary ?? [:]).compactMap { word, kind -> CompletionCandidate? in
            sameStart(word) ? CompletionCandidate(text: word, kind: .keyword, detail: Self.kindTitle(kind)) : nil
        }

        // 同一窗口里其他已打开的文档
        var others: [CompletionCandidate] = []
        let window = editor.view.window
        for case let document as Document in NSDocumentController.shared.documents where document !== editor.document {
            guard document.windowForSheet === window || window == nil else { continue }
            document.words.prepare()
            others += document.words.current.words(startingLike: query).filter(sameStart).map {
                CompletionCandidate(text: $0, kind: .otherDocument, detail: document.displayName)
            }
        }

        // 代码片段（多光标时不提供）
        var snippets: [CompletionCandidate] = []
        snippetsByName = [:]
        if !multiCursor {
            for snippet in SnippetStore.shared.library.snippets(for: editor.document.syntax?.name) where sameStart(snippet.prefix) {
                snippets.append(CompletionCandidate(text: snippet.prefix, kind: .snippet, detail: snippet.name))
                snippetsByName[snippet.prefix] = snippet
            }
        }
        return CompletionRanker.merge([nearby, indexed, keywords, others, snippets])
    }

    static func kindTitle(_ kind: TokenKind) -> String {
        switch kind {
        case .keyword: return String(localized: "Keyword")
        case .type: return String(localized: "Type")
        case .command: return String(localized: "Command")
        case .value: return String(localized: "Constant")
        case .attribute: return String(localized: "Attribute")
        case .variable: return String(localized: "Variable")
        default: return kind.rawValue
        }
    }

    // MARK: 确认

    private func accept(_ index: Int) {
        if isWikiLink { return acceptWikiLink(index) }
        guard matches.indices.contains(index), let textView, let prefix = currentPrefix() else { return close() }
        let candidate = matches[index].candidate
        Self.usage.record(candidate.text)
        close()
        if candidate.kind == .snippet, let snippet = snippetsByName[candidate.text] {
            textView.insertSnippet(snippet, replacing: prefix)
            return
        }
        let edit = CompletionEdit.apply(candidate.text, in: textView.text,
                                        at: textView.cursorSelections, rule: rule)
        textView.applyEdit(edit, actionName: String(localized: "Completion"))
    }
}

// MARK: - 浮窗

/// 补全列表：贴在光标下方的无边框子窗口（不抢键盘焦点），按主题配色
final class CompletionPopup: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    static let maxRows = 9
    static let rowHeight: CGFloat = 22

    var onAccept: ((Int) -> Void)?

    private var window: NSWindow?
    private let table = NSTableView()
    private let scroll = NSScrollView()
    private var matches: [CompletionMatch] = []
    private var theme: Theme = .system
    private var font: NSFont = .monospacedSystemFont(ofSize: 12, weight: .regular)
    private var boldFont: NSFont = .monospacedSystemFont(ofSize: 12, weight: .bold)

    var isVisible: Bool { window?.isVisible == true }
    var selectedIndex: Int { max(table.selectedRow, 0) }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.hasShadow = true
        window.isOpaque = false
        window.backgroundColor = .clear

        let container = NSView()
        container.wantsLayer = true
        container.layer?.cornerRadius = 6
        container.layer?.borderWidth = 1
        container.layer?.masksToBounds = true
        window.contentView = container

        let column = NSTableColumn(identifier: .init("item"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = Self.rowHeight
        table.intercellSpacing = .zero
        table.style = .plain
        table.selectionHighlightStyle = .none
        table.backgroundColor = .clear
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(clicked(_:))
        table.refusesFirstResponder = true

        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.frame = container.bounds
        scroll.autoresizingMask = [.width, .height]
        container.addSubview(scroll)
        return window
    }

    /// 提前建好窗口（输入第一个字符时），弹出时不用现建
    func prepare() {
        if window == nil { window = makeWindow() }
    }

    func show(_ matches: [CompletionMatch], theme: Theme, font: NSFont, for textView: NSTextView, at prefix: NSRange) {
        let window = self.window ?? makeWindow()
        self.window = window
        self.matches = matches
        self.theme = theme
        let size = min(max(font.pointSize, 11), 14)
        self.font = NSFont(descriptor: font.fontDescriptor, size: size) ?? .monospacedSystemFont(ofSize: size, weight: .regular)
        boldFont = NSFontManager.shared.convert(self.font, toHaveTrait: .boldFontMask)

        let appearance = NSAppearance(named: theme.isDark ? .darkAqua : .aqua)
        window.appearance = appearance
        if let container = window.contentView {
            appearance?.performAsCurrentDrawingAppearance {
                container.layer?.backgroundColor = Self.popupBackground(theme).cgColor
                container.layer?.borderColor = theme.lineNumber.withAlphaComponent(0.35).cgColor
            }
        }

        // 宽度按最长的一项估算
        let longest = matches.prefix(40).map { match -> CGFloat in
            let title = NSMutableAttributedString(string: match.candidate.text, attributes: [.font: boldFont])
            WideGlyphFontFixer.fix(title, in: NSRange(location: 0, length: title.length), font: self.font)
            let text = title.size().width
            let detail = (match.candidate.detail ?? "").isEmpty ? 0 : ((match.candidate.detail ?? "") as NSString)
                .size(withAttributes: [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)]).width + 16
            return text + min(detail, 160)
        }.max() ?? 100
        let width = min(max(longest + 52, 200), 460)
        let rows = min(matches.count, Self.maxRows)
        let height = CGFloat(rows) * Self.rowHeight + 2

        // 贴在单词开头的下方；下方放不下时翻到上方
        guard let parent = textView.window else { return }
        let caret = textView.firstRect(forCharacterRange: NSRange(location: prefix.location, length: 0), actualRange: nil)
        let screen = parent.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        var origin = NSPoint(x: caret.minX - 26, y: caret.minY - height - 3)
        if origin.y < screen.minY { origin.y = caret.maxY + 3 }
        origin.x = min(max(origin.x, screen.minX), screen.maxX - width)
        window.setFrame(NSRect(origin: origin, size: NSSize(width: width, height: height)), display: false)

        table.reloadData()
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        table.scrollRowToVisible(0)
        if window.parent == nil { parent.addChildWindow(window, ordered: .above) }
        window.orderFront(nil)
    }

    func reposition(for textView: NSTextView, at prefix: NSRange) {
        guard let window, window.isVisible, let parent = textView.window else { return }
        let caret = textView.firstRect(forCharacterRange: NSRange(location: prefix.location, length: 0), actualRange: nil)
        let visible = parent.convertToScreen(textView.convert(textView.visibleRect, to: nil))
        guard visible.intersects(caret.insetBy(dx: -1, dy: -1)) else { return hide() }
        let size = window.frame.size
        let screen = parent.screen?.visibleFrame ?? .zero
        var origin = NSPoint(x: caret.minX - 26, y: caret.minY - size.height - 3)
        if origin.y < screen.minY { origin.y = caret.maxY + 3 }
        origin.x = min(max(origin.x, screen.minX), screen.maxX - size.width)
        window.setFrameOrigin(origin)
    }

    func hide() {
        guard let window, window.isVisible else { return }
        window.parent?.removeChildWindow(window)
        window.orderOut(nil)
    }

    func move(by delta: Int) {
        guard !matches.isEmpty else { return }
        var row = table.selectedRow + delta
        if abs(delta) == 1 {
            row = (row + matches.count) % matches.count
        } else {
            row = min(max(row, 0), matches.count - 1)
        }
        let old = table.selectedRow
        table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        table.scrollRowToVisible(row)
        table.reloadData(forRowIndexes: IndexSet([old, row].filter { $0 >= 0 }), columnIndexes: [0])
    }

    @objc private func clicked(_ sender: Any?) {
        if table.clickedRow >= 0 { onAccept?(table.clickedRow) }
    }

    static func popupBackground(_ theme: Theme) -> NSColor {
        theme.background.blended(withFraction: theme.isDark ? 0.07 : 0.035, of: theme.isDark ? .white : .black) ?? theme.background
    }

    // MARK: 表格

    func numberOfRows(in tableView: NSTableView) -> Int { matches.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("CompletionRow")
        let cell = tableView.makeView(withIdentifier: identifier, owner: nil) as? CompletionRowView ?? {
            let view = CompletionRowView()
            view.identifier = identifier
            return view
        }()
        cell.configure(matches[row], selected: row == tableView.selectedRow, theme: theme, font: font, boldFont: boldFont)
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        table.reloadData(forRowIndexes: IndexSet(integersIn: 0..<matches.count), columnIndexes: [0])
    }
}

/// 一行：种类标记 + 文本（命中字符加粗）+ 右侧说明
final class CompletionRowView: NSView {
    private let badge = NSTextField(labelWithString: "")
    private let label = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    private var background: NSColor?

    override init(frame: NSRect) {
        super.init(frame: frame)
        badge.alignment = .center
        badge.font = .systemFont(ofSize: 9, weight: .bold)
        badge.wantsLayer = true
        badge.layer?.cornerRadius = 3
        label.lineBreakMode = .byTruncatingTail
        detail.lineBreakMode = .byTruncatingTail
        detail.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        detail.alignment = .right
        for view in [badge, label, detail] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        detail.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        NSLayoutConstraint.activate([
            badge.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            badge.centerYAnchor.constraint(equalTo: centerYAnchor),
            badge.widthAnchor.constraint(equalToConstant: 15),
            badge.heightAnchor.constraint(equalToConstant: 14),
            label.leadingAnchor.constraint(equalTo: badge.trailingAnchor, constant: 7),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            detail.leadingAnchor.constraint(greaterThanOrEqualTo: label.trailingAnchor, constant: 12),
            detail.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            detail.centerYAnchor.constraint(equalTo: centerYAnchor),
            detail.widthAnchor.constraint(lessThanOrEqualToConstant: 160),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ match: CompletionMatch, selected: Bool, theme: Theme, font: NSFont, boldFont: NSFont) {
        let (letter, color): (String, NSColor) = {
            switch match.candidate.kind {
            case .word: return ("W", theme.text.withAlphaComponent(0.55))
            case .keyword: return ("K", theme.keyword)
            case .otherDocument: return ("T", theme.type)
            case .snippet: return ("S", theme.command)
            }
        }()
        badge.stringValue = letter
        badge.textColor = color
        badge.layer?.backgroundColor = color.withAlphaComponent(0.16).cgColor

        let text = NSMutableAttributedString(string: match.candidate.text, attributes: [.font: font, .foregroundColor: theme.text])
        let characters = Array(match.candidate.text)
        var offset = 0
        var utf16Offsets: [Int] = []
        for character in characters {
            utf16Offsets.append(offset)
            offset += character.utf16.count
        }
        for index in match.matchedIndices where index < characters.count {
            text.addAttributes([.font: boldFont, .foregroundColor: theme.keyword],
                               range: NSRange(location: utf16Offsets[index], length: characters[index].utf16.count))
        }
        WideGlyphFontFixer.fix(text, in: NSRange(location: 0, length: text.length), font: font)
        label.attributedStringValue = text
        detail.stringValue = match.candidate.detail ?? ""
        detail.textColor = theme.comment
        background = selected ? theme.selection : nil
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        if let background {
            background.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 1), xRadius: 4, yRadius: 4).fill()
        }
    }
}

extension NSTextView {
    /// 直接读文本存储里的字符串，不经 `string`（大文件时每次都会复制一份）
    var text: NSString { textStorage?.mutableString ?? (string as NSString) }
}
