import AppKit
import EditorCore

/// 对比的一侧：磁盘文件、编辑中的文档，或文档对应的磁盘版本
enum DiffSource {
    case file(URL)
    case document(Document)
    case savedVersion(Document)

    var title: String {
        switch self {
        case .file(let url): return url.lastPathComponent
        case .document(let document): return document.displayName ?? ""
        case .savedVersion(let document):
            return String(localized: "\(document.displayName ?? "") (Saved)")
        }
    }

    var path: String? {
        switch self {
        case .file(let url): return url.path
        case .document(let document), .savedVersion(let document): return document.fileURL?.path
        }
    }

    /// 换行统一为 LF 的文本；读不了时返回 nil
    func text() -> String? {
        switch self {
        case .file(let url):
            guard let data = try? Data(contentsOf: url) else { return nil }
            return FileEncoding.detect(data, prefersGB18030: EditorSettings.shared.prefersGB18030).0.normalizingLineEndings()
        case .document(let document):
            return document.textStorage.string
        case .savedVersion(let document):
            guard let url = document.fileURL, let data = try? Data(contentsOf: url) else { return nil }
            let decoded = FileEncoding.decode(data, as: document.fileEncoding.encoding)?.0
                ?? FileEncoding.detect(data, prefersGB18030: EditorSettings.shared.prefersGB18030).0
            return decoded.normalizingLineEndings()
        }
    }

    var document: Document? {
        switch self {
        case .file: return nil
        case .document(let document), .savedVersion(let document): return document
        }
    }
}

/// 并排对比窗口：左右两栏按行对齐，高亮增删改，滚动同步
final class DiffWindowController: NSWindowController, NSWindowDelegate {
    private static var open: [DiffWindowController] = []

    static func show(left: DiffSource, right: DiffSource) {
        let controller = DiffWindowController(left: left, right: right)
        open.append(controller)
        controller.showWindow(nil)
    }

    private let left: DiffSource
    private let right: DiffSource
    private let leftPane = DiffPane(side: .left)
    private let rightPane = DiffPane(side: .right)
    private let summaryLabel = NSTextField(labelWithString: "")
    private let previousButton = NSButton()
    private let nextButton = NSButton()
    private var hunks: [Range<Int>] = []
    private var currentHunk = -1
    private var isSyncingScroll = false
    private var refreshPending = false

    private init(left: DiffSource, right: DiffSource) {
        self.left = left
        self.right = right
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 720),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: true)
        window.title = String(localized: "\(left.title) ↔ \(right.title)")
        window.minSize = NSSize(width: 500, height: 300)
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        super.init(window: window)
        window.delegate = self
        buildContent()
        window.center()
        window.setFrameAutosaveName("DiffWindow")
        reload()
        observeSources()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func buildContent() {
        guard let window else { return }
        for (button, symbol, tip, action) in [
            (previousButton, "chevron.up", String(localized: "Previous Change"), #selector(previousChange(_:))),
            (nextButton, "chevron.down", String(localized: "Next Change"), #selector(nextChange(_:))),
        ] {
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
            button.bezelStyle = .texturedRounded
            button.toolTip = tip
            button.target = self
            button.action = action
        }
        previousButton.keyEquivalent = String(Character(UnicodeScalar(NSUpArrowFunctionKey)!))
        previousButton.keyEquivalentModifierMask = [.command, .option]
        nextButton.keyEquivalent = String(Character(UnicodeScalar(NSDownArrowFunctionKey)!))
        nextButton.keyEquivalentModifierMask = [.command, .option]
        summaryLabel.font = .systemFont(ofSize: 12)
        summaryLabel.textColor = .secondaryLabelColor

        let leftTitle = Self.titleLabel(left)
        let rightTitle = Self.titleLabel(right)
        // 两半各对齐下面的一栏：左栏标题 | 右栏标题 … 差异数 ↑ ↓
        let leftHalf = NSStackView(views: [leftTitle])
        leftHalf.edgeInsets = NSEdgeInsets(top: 0, left: 10, bottom: 0, right: 10)
        let rightHalf = NSStackView(views: [rightTitle, summaryLabel, previousButton, nextButton])
        rightHalf.spacing = 6
        rightHalf.edgeInsets = NSEdgeInsets(top: 0, left: 10, bottom: 0, right: 10)
        rightHalf.setCustomSpacing(12, after: rightTitle)
        summaryLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        let header = NSStackView(views: [leftHalf, rightHalf])
        header.orientation = .horizontal
        header.distribution = .fillEqually
        header.spacing = 0
        header.edgeInsets = NSEdgeInsets(top: 6, left: 0, bottom: 6, right: 0)

        let split = NSSplitView()
        split.isVertical = true
        split.dividerStyle = .thin
        split.addArrangedSubview(leftPane.scrollView)
        split.addArrangedSubview(rightPane.scrollView)

        let content = NSView()
        for view in [header, split] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: content.topAnchor),
            header.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            split.topAnchor.constraint(equalTo: header.bottomAnchor),
            split.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            split.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            split.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            leftPane.scrollView.widthAnchor.constraint(equalTo: rightPane.scrollView.widthAnchor),
        ])
        window.contentView = content

        for pane in [leftPane, rightPane] {
            pane.scrollView.contentView.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(scrolled(_:)),
                                                   name: NSView.boundsDidChangeNotification, object: pane.scrollView.contentView)
        }
    }

    private static func titleLabel(_ source: DiffSource) -> NSTextField {
        let label = NSTextField(labelWithString: source.title)
        label.font = .systemFont(ofSize: 12, weight: .semibold)
        label.lineBreakMode = .byTruncatingMiddle
        label.toolTip = source.path
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return label
    }

    // MARK: 计算与刷新

    private func reload() {
        let oldText = left.text() ?? ""
        let newText = right.text() ?? ""
        let oldLines = LineDiff.lines(oldText)
        let newLines = LineDiff.lines(newText)
        let rows = LineDiff.rows(old: oldLines, new: newLines)
        hunks = LineDiff.hunks(rows)
        currentHunk = min(currentHunk, hunks.count - 1)

        let font = EditorSettings.shared.font
        leftPane.show(rows: rows, lines: oldLines, other: newLines, font: font)
        rightPane.show(rows: rows, lines: newLines, other: oldLines, font: font)

        if left.text() == nil || right.text() == nil {
            summaryLabel.stringValue = String(localized: "Couldn’t read the file")
        } else if hunks.isEmpty {
            summaryLabel.stringValue = String(localized: "No differences")
        } else {
            summaryLabel.stringValue = String(localized: "\(hunks.count) changes")
        }
        previousButton.isEnabled = !hunks.isEmpty
        nextButton.isEnabled = !hunks.isEmpty
    }

    /// 编辑中的文档改动或保存后自动刷新
    private func observeSources() {
        for document in [left.document, right.document].compactMap({ $0 }) {
            NotificationCenter.default.addObserver(self, selector: #selector(sourceChanged(_:)),
                                                   name: NSTextStorage.didProcessEditingNotification, object: document.textStorage)
            NotificationCenter.default.addObserver(self, selector: #selector(sourceChanged(_:)),
                                                   name: .documentEditedDidChange, object: document)
        }
    }

    @objc private func sourceChanged(_ notification: Notification) {
        guard !refreshPending else { return }
        refreshPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self else { return }
            self.refreshPending = false
            self.reload()
        }
    }

    // MARK: 跳转

    @objc private func nextChange(_ sender: Any?) {
        guard !hunks.isEmpty else { return }
        currentHunk = (currentHunk + 1) % hunks.count
        reveal(hunk: currentHunk)
    }

    @objc private func previousChange(_ sender: Any?) {
        guard !hunks.isEmpty else { return }
        currentHunk = currentHunk <= 0 ? hunks.count - 1 : currentHunk - 1
        reveal(hunk: currentHunk)
    }

    private func reveal(hunk index: Int) {
        let row = hunks[index].lowerBound
        let y = leftPane.textView.yPosition(ofRow: row)
        let visible = leftPane.scrollView.contentView.bounds
        let target = NSPoint(x: visible.minX, y: max(0, y - visible.height / 3))
        leftPane.scrollView.contentView.scroll(to: target)
        leftPane.scrollView.reflectScrolledClipView(leftPane.scrollView.contentView)
        summaryLabel.stringValue = String(localized: "Change \(index + 1) of \(hunks.count)")
    }

    // MARK: 滚动同步

    @objc private func scrolled(_ notification: Notification) {
        guard !isSyncingScroll, let clip = notification.object as? NSClipView else { return }
        let other = clip === leftPane.scrollView.contentView ? rightPane.scrollView : leftPane.scrollView
        isSyncingScroll = true
        other.contentView.scroll(to: clip.bounds.origin)
        other.reflectScrolledClipView(other.contentView)
        isSyncingScroll = false
    }

    func windowWillClose(_ notification: Notification) {
        NotificationCenter.default.removeObserver(self)
        Self.open.removeAll { $0 === self }
    }
}

/// 对比窗口的一栏
private final class DiffPane {
    enum Side { case left, right }

    let side: Side
    let scrollView = NSScrollView()
    let textView: DiffTextView

    init(side: Side) {
        self.side = side
        let container = NSTextContainer(size: NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = false
        let layoutManager = NSLayoutManager()
        layoutManager.addTextContainer(container)
        let storage = NSTextStorage()
        storage.addLayoutManager(layoutManager)
        textView = DiffTextView(frame: NSRect(x: 0, y: 0, width: 500, height: 500), textContainer: container)
        textView.side = side
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.isHorizontallyResizable = true
        textView.isVerticallyResizable = true
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.minSize = .zero
        textView.autoresizingMask = [.width, .height]
        textView.drawsBackground = true
        textView.backgroundColor = .textBackgroundColor
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
    }

    func show(rows: [LineDiff.Row], lines: [Substring], other: [Substring], font: NSFont) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byClipping
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.textColor, .paragraphStyle: paragraph]
        let highlight = (side == .left ? NSColor.systemRed : NSColor.systemGreen).withAlphaComponent(0.32)

        let text = NSMutableAttributedString()
        var info: [DiffTextView.RowInfo] = []
        info.reserveCapacity(rows.count)
        for (index, row) in rows.enumerated() {
            let start = text.length
            let lineIndex = side == .left ? row.left : row.right
            if let lineIndex {
                let line = lines[lineIndex]
                text.append(NSAttributedString(string: String(line), attributes: attributes))
                if row.kind == .changed, let otherIndex = side == .left ? row.right : row.left {
                    let change = side == .left
                        ? LineDiff.inlineChange(old: line, new: other[otherIndex]).old
                        : LineDiff.inlineChange(old: other[otherIndex], new: line).new
                    if change.length > 0, change.length < (line.utf16.count) {
                        text.addAttribute(.backgroundColor, value: highlight,
                                          range: NSRange(location: start + change.location, length: change.length))
                    }
                }
            }
            if index < rows.count - 1 {
                text.append(NSAttributedString(string: "\n", attributes: attributes))
            }
            info.append(DiffTextView.RowInfo(start: start, kind: row.kind, line: lineIndex))
        }
        textView.rows = info
        textView.font = font
        textView.textStorage?.setAttributedString(text)
        textView.needsDisplay = true
    }
}

/// 绘制整行背景色和左侧行号的只读文本视图
private final class DiffTextView: NSTextView {
    struct RowInfo {
        let start: Int
        let kind: LineDiff.Kind
        let line: Int?
    }

    var side: DiffPane.Side = .left
    var rows: [RowInfo] = [] { didSet { updateGutter() } }
    private var gutterWidth: CGFloat = 40

    override var textContainerOrigin: NSPoint { NSPoint(x: gutterWidth, y: 4) }

    private func updateGutter() {
        let digits = max(3, String((rows.compactMap(\.line).max() ?? 0) + 1).count)
        let width = CGFloat(digits) * numberFont.maximumAdvancement.width + 16
        if width != gutterWidth {
            gutterWidth = width
            invalidateTextContainerOrigin()
        }
    }

    private var numberFont: NSFont {
        .monospacedDigitSystemFont(ofSize: max(9, (font?.pointSize ?? 12) - 2), weight: .regular)
    }

    /// 第 row 行顶部在视图中的 y 坐标
    func yPosition(ofRow row: Int) -> CGFloat {
        guard let layoutManager, rows.indices.contains(row) else { return 0 }
        let glyph = layoutManager.glyphIndexForCharacter(at: rows[row].start)
        return layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY + textContainerOrigin.y
    }

    private func rowIndex(atCharacter location: Int) -> Int {
        var low = 0, high = rows.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if rows[mid].start <= location { low = mid } else { high = mid - 1 }
        }
        return low
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard let layoutManager, let textContainer, !rows.isEmpty else { return }
        let origin = textContainerOrigin
        let visible = NSRect(x: 0, y: rect.minY - origin.y, width: 1, height: rect.height)
        let glyphs = layoutManager.glyphRange(forBoundingRectWithoutAdditionalLayout: visible, in: textContainer)
        let firstChar = layoutManager.characterIndexForGlyph(at: glyphs.location)
        let tint = side == .left ? NSColor.systemRed : NSColor.systemGreen
        let numberAttributes: [NSAttributedString.Key: Any] = [.font: numberFont, .foregroundColor: NSColor.tertiaryLabelColor]

        var index = rowIndex(atCharacter: firstChar)
        while index < rows.count {
            let row = rows[index]
            var lineRect: NSRect
            if layoutManager.numberOfGlyphs == 0 {
                lineRect = NSRect(x: 0, y: 0, width: 1, height: layoutManager.defaultLineHeight(for: font ?? numberFont))
            } else if row.start >= (textStorage?.length ?? 0) {
                lineRect = layoutManager.extraLineFragmentRect
                if lineRect.isEmpty {
                    lineRect = layoutManager.lineFragmentRect(forGlyphAt: max(0, layoutManager.numberOfGlyphs - 1), effectiveRange: nil)
                }
            } else {
                lineRect = layoutManager.lineFragmentRect(forGlyphAt: layoutManager.glyphIndexForCharacter(at: row.start), effectiveRange: nil)
            }
            lineRect.origin.y += origin.y
            if lineRect.minY > rect.maxY { break }
            let full = NSRect(x: 0, y: lineRect.minY, width: bounds.width, height: lineRect.height)
            if row.line == nil {
                NSColor.secondaryLabelColor.withAlphaComponent(0.07).setFill()
                full.fill()
            } else if row.kind != .same {
                tint.withAlphaComponent(0.13).setFill()
                full.fill()
            }
            if let line = row.line {
                let number = NSAttributedString(string: "\(line + 1)", attributes: numberAttributes)
                let size = number.size()
                number.draw(at: NSPoint(x: gutterWidth - 8 - size.width, y: lineRect.midY - size.height / 2))
            }
            index += 1
        }
    }
}
