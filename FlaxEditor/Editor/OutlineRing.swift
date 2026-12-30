import AppKit
import EditorCore

/// 状态栏里的大纲环：按主要标题分段，填到读到的位置；指针停在上面或点击时弹出标题列表
final class OutlineRingView: ChromeView {
    static let size: CGFloat = 14

    var progress: ReadingProgress? {
        didSet {
            guard progress != oldValue else { return }
            isHidden = progress == nil
            setAccessibilityValue(progress.map { "\(Int(($0.fraction * 100).rounded()))%" })
            needsDisplay = true
        }
    }
    var onHover: (() -> Void)?
    var onExit: (() -> Void)?
    var onPress: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isHidden = true
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(String(localized: "Outline"))
        NSLayoutConstraint.activate([widthAnchor.constraint(equalToConstant: Self.size), heightAnchor.constraint(equalToConstant: Self.size)])
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { onHover?() }
    override func mouseExited(with event: NSEvent) { onExit?() }
    override func mouseDown(with event: NSEvent) { onPress?() }
    override func accessibilityPerformPress() -> Bool { onPress?(); return onPress != nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let progress else { return }
        let chrome = ChromeColors.current
        let width: CGFloat = 2.5
        let radius = (min(bounds.width, bounds.height) - width) / 2 - 0.5
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        let starts = progress.segments
        // 段与段之间留一点空隙
        let gap = starts.count > 1 ? 0.022 : 0
        func arc(from start: Double, to end: Double, color: NSColor) {
            guard end > start else { return }
            let path = NSBezierPath()
            path.appendArc(withCenter: center, radius: radius, startAngle: 90 - start * 360, endAngle: 90 - end * 360, clockwise: true)
            path.lineWidth = width
            color.setStroke()
            path.stroke()
        }
        for (index, start) in starts.enumerated() {
            let end = index + 1 < starts.count ? starts[index + 1] : 1
            // 很短的段至少看得见一点
            let inset = min(gap / 2, (end - start) / 4)
            let from = start + inset, to = end - inset
            arc(from: from, to: to, color: chrome.tertiaryText.withAlphaComponent(0.3))
            arc(from: from, to: min(to, progress.fraction), color: chrome.accent)
        }
    }
}

/// 大纲环弹出的标题列表：当前所在的标题选中，点击跳转；指针离开环和列表后收起
final class OutlineCardController: NSViewController, NSPopoverDelegate, NSTableViewDataSource, NSTableViewDelegate {
    private static let rowHeight: CGFloat = 22
    private let tableView = NSTableView()
    private let popover = NSPopover()
    private var items: [OutlineItem] = []
    private weak var anchor: NSView?
    private var pending: DispatchWorkItem?
    private let onChoose: (OutlineItem) -> Void

    init(onChoose: @escaping (OutlineItem) -> Void) {
        self.onChoose = onChoose
        super.init(nibName: nil, bundle: nil)
        popover.contentViewController = self
        popover.behavior = .semitransient
        popover.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        tableView.addTableColumn(NSTableColumn(identifier: .init("item")))
        tableView.headerView = nil
        tableView.style = .plain
        tableView.rowHeight = Self.rowHeight
        tableView.intercellSpacing = .zero
        tableView.backgroundColor = .clear
        tableView.refusesFirstResponder = true
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.action = #selector(rowClicked(_:))
        let scrollView = NSScrollView()
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = NSEdgeInsets(top: 6, left: 0, bottom: 6, right: 0)
        scrollView.addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        view = scrollView
    }

    /// delay：指针停多久才弹出
    func show(_ items: [OutlineItem], current: Int?, from anchor: NSView, after delay: TimeInterval) {
        pending?.cancel()
        guard !popover.isShown else { return }
        let work = DispatchWorkItem { [weak self, weak anchor] in
            guard let self, let anchor, anchor.window != nil else { return }
            self.present(items, current: current, from: anchor)
        }
        pending = work
        if delay > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work) } else { work.perform() }
    }

    private func present(_ items: [OutlineItem], current: Int?, from anchor: NSView) {
        _ = view
        self.items = items
        self.anchor = anchor
        let widest = items.prefix(200).map { item in
            (item.title as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12)]).width + CGFloat(min(item.level, 8)) * 12
        }.max() ?? 0
        let height = min(CGFloat(items.count) * Self.rowHeight + 12, 380)
        popover.contentSize = NSSize(width: min(max(widest + 60, 180), 340), height: height)
        tableView.reloadData()
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
        select(current)
        if let current { tableView.scrollRowToVisible(min(current + 4, items.count - 1)); tableView.scrollRowToVisible(current) }
    }

    /// 滚动时跟着更新当前标题
    func select(_ index: Int?) {
        guard popover.isShown else { return }
        if let index, items.indices.contains(index) {
            tableView.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        } else {
            tableView.deselectAll(nil)
        }
    }

    /// 指针离开后稍等一下再收起，好让它移到列表上
    func closeSoon() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.popover.isShown, !self.isMouseInside else { return }
            self.popover.performClose(nil)
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    func close() {
        pending?.cancel()
        popover.close()
    }

    private var isMouseInside: Bool {
        let point = NSEvent.mouseLocation
        if view.window?.frame.contains(point) == true { return true }
        guard let anchor, let window = anchor.window else { return false }
        return window.convertToScreen(anchor.convert(anchor.bounds, to: nil)).contains(point)
    }

    override func mouseEntered(with event: NSEvent) { pending?.cancel() }
    override func mouseExited(with event: NSEvent) { closeSoon() }

    @objc private func rowClicked(_ sender: Any?) {
        guard items.indices.contains(tableView.clickedRow) else { return }
        onChoose(items[tableView.clickedRow])
    }

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("OutlineCard")
        let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? OutlineCellView ?? OutlineCellView(identifier: identifier, showsIcon: false)
        cell.configure(items[row], theme: EditorSettings.shared.theme)
        return cell
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { ChromeTableRowView() }
}

// MARK: - 编辑器接入

extension EditorViewController {
    /// 大纲里的标题（函数、类型等不算）
    private var headings: [OutlineItem] { outline.filter { $0.kind == "heading" } }

    func setUpOutlineRing() {
        let ring = statusBar.outlineRing
        ring.onHover = { [weak self] in self?.showOutlineCard(after: 0.15) }
        ring.onExit = { [weak self] in self?.outlineCard.closeSoon() }
        ring.onPress = { [weak self] in self?.showOutlineCard(after: 0) }
    }

    private func showOutlineCard(after delay: TimeInterval) {
        guard !headings.isEmpty else { return }
        outlineCard.show(headings, current: statusBar.outlineRing.progress?.current, from: statusBar.outlineRing, after: delay)
    }

    func updateOutlineRing() {
        guard !isWriting else { return }
        guard outline.contains(where: { $0.kind == "heading" }) else {
            statusBar.outlineRing.progress = nil
            return outlineCard.close()
        }
        let length = document.textStorage.length
        // 标题按行首算：滚到顶上的标题就是当前标题
        let positions = headings.map { (level: $0.level, location: lineIndex.start(ofLine: lineIndex.line(at: min($0.range.location, length)))) }
        let progress = ReadingProgress(headings: positions, position: readingPosition(length: length), length: length)
        statusBar.outlineRing.progress = progress
        outlineCard.select(progress?.current)
    }

    private func readingPosition(length: Int) -> Int {
        // 刚切到仅预览、还没滚动过时，预览停在编辑区原来的位置
        if effectivePreviewMode == .preview {
            if let previewPosition { return min(previewPosition, length) }
            if scrollView.contentView.bounds.height < 1 { return 0 }
        }
        guard let layoutManager = textView.layoutManager, let container = textView.textContainer else { return 0 }
        let clip = scrollView.contentView.bounds
        let hidden = textView.frame.height - clip.height
        guard hidden > 1 else { return length }
        var rect = clip
        rect.origin.y -= textView.textContainerOrigin.y
        let glyphs = layoutManager.glyphRange(forBoundingRectWithoutAdditionalLayout: rect, in: container)
        let visible = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        return ReadingProgress.position(first: visible.location, last: NSMaxRange(visible), scrolled: Double(clip.minY / hidden))
    }

    /// 仅预览时读到的位置由预览报来
    func previewDidScroll(line: Double, atBottom: Bool) {
        guard effectivePreviewMode == .preview else { return }
        previewPosition = atBottom ? document.textStorage.length
            // 滚到标题时报来的行号会略小一点（标题上方的空白算在前一块里）
            : lineIndex.start(ofLine: min(max(Int(line + 0.25), 0), max(lineIndex.count - 1, 0)))
        updateOutlineRing()
    }

    /// 跳到标题，并把它放到可见区顶部
    func jumpToHeading(_ item: OutlineItem) {
        let line = lineIndex.line(at: min(item.range.location, document.textStorage.length))
        reveal(range: item.range)
        guard effectivePreviewMode != .preview else { return }
        scrollEditor(toLine: Double(line), atTop: false, atBottom: false)
        schedulePreviewSync()
    }
}
