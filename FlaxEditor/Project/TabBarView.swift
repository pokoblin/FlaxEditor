import AppKit

/// 标签栏上一个标签的显示内容
struct TabBarItem: Equatable {
    let id: String
    let title: String
    let toolTip: String
    let isPreview: Bool
    let isEdited: Bool
}

protocol TabBarViewDelegate: AnyObject {
    func tabBar(_ bar: TabBarView, select id: String)
    func tabBar(_ bar: TabBarView, close ids: [String])
    func tabBar(_ bar: TabBarView, openInSplit id: String)
    func tabBar(_ bar: TabBarView, pin id: String)
    func tabBar(_ bar: TabBarView, moveFrom source: Int, to destination: Int)
}

/// 编辑区顶部的打开文件标签栏：横向滚动 + 溢出菜单
final class TabBarView: NSView {
    static let height: CGFloat = 26

    weak var delegate: TabBarViewDelegate? {
        didSet { strip.bar = self }
    }

    private let scrollView = NSScrollView()
    private let strip = TabStripView()
    private let overflowButton = NSButton()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        scrollView.drawsBackground = false
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = false
        scrollView.horizontalScrollElasticity = .none
        scrollView.verticalScrollElasticity = .none
        scrollView.documentView = strip
        addSubview(scrollView)

        overflowButton.bezelStyle = .accessoryBarAction
        overflowButton.isBordered = false
        overflowButton.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: String(localized: "All Tabs"))?
            .withSymbolConfiguration(.init(pointSize: 9, weight: .semibold))
        overflowButton.contentTintColor = .secondaryLabelColor
        overflowButton.toolTip = String(localized: "All Tabs")
        overflowButton.target = self
        overflowButton.action = #selector(showOverflowMenu(_:))
        addSubview(overflowButton)

        NotificationCenter.default.addObserver(self, selector: #selector(settingsDidChange(_:)), name: .editorSettingsDidChange, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private(set) var items: [TabBarItem] = []
    private(set) var current: String?

    func update(items: [TabBarItem], current: String?) {
        self.items = items
        self.current = current
        strip.update(items: items, current: current)
        needsLayout = true
        layoutSubtreeIfNeeded()
        strip.scrollCurrentToVisible()
    }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        let buttonWidth: CGFloat = 22
        let overflowing = strip.contentWidth > bounds.width
        overflowButton.isHidden = !overflowing
        overflowButton.frame = NSRect(x: bounds.width - buttonWidth, y: 0, width: buttonWidth, height: bounds.height - 1)
        scrollView.frame = NSRect(x: 0, y: 0, width: bounds.width - (overflowing ? buttonWidth : 0), height: bounds.height)
        strip.fitWidth(scrollView.contentSize.width)
    }

    override func draw(_ dirtyRect: NSRect) {
        let colors = TabColors.current
        colors.bar.setFill()
        bounds.fill()
        colors.separator.setFill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }

    @objc private func settingsDidChange(_ notification: Notification) {
        needsDisplay = true
        strip.needsDisplay = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
        strip.needsDisplay = true
    }

    // MARK: 溢出菜单

    @objc private func showOverflowMenu(_ sender: NSButton) {
        let menu = NSMenu()
        for item in items {
            let menuItem = NSMenuItem(title: item.title, action: #selector(selectFromMenu(_:)), keyEquivalent: "")
            menuItem.target = self
            menuItem.representedObject = item.id
            menuItem.state = item.id == current ? .on : .off
            if item.isEdited { menuItem.title += " ●" }
            menu.addItem(menuItem)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 2), in: sender)
    }

    @objc private func selectFromMenu(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        delegate?.tabBar(self, select: id)
    }

    // MARK: 右键菜单

    fileprivate func contextMenu(for id: String) -> NSMenu {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector, enabled: Bool = true) {
            let item = NSMenuItem(title: title, action: enabled ? action : nil, keyEquivalent: "")
            item.target = self
            item.representedObject = id
            menu.addItem(item)
        }
        let index = items.firstIndex { $0.id == id } ?? 0
        add(String(localized: "Close"), #selector(closeFromMenu(_:)))
        add(String(localized: "Close Others"), #selector(closeOthersFromMenu(_:)), enabled: items.count > 1)
        add(String(localized: "Close Tabs to the Right"), #selector(closeRightFromMenu(_:)), enabled: index < items.count - 1)
        menu.addItem(.separator())
        add(String(localized: "Open in Split"), #selector(openInSplitFromMenu(_:)))
        menu.addItem(.separator())
        let isFile = id.hasPrefix("/")
        add(String(localized: "Show in Finder"), #selector(revealInFinder(_:)), enabled: isFile)
        add(String(localized: "Copy Path"), #selector(copyPath(_:)), enabled: isFile)
        return menu
    }

    @objc private func closeFromMenu(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        delegate?.tabBar(self, close: [id])
    }

    @objc private func openInSplitFromMenu(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        delegate?.tabBar(self, openInSplit: id)
    }

    @objc private func closeOthersFromMenu(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        delegate?.tabBar(self, close: items.map(\.id).filter { $0 != id })
    }

    @objc private func closeRightFromMenu(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String, let index = items.firstIndex(where: { $0.id == id }) else { return }
        delegate?.tabBar(self, close: items[(index + 1)...].map(\.id))
    }

    @objc private func revealInFinder(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: id)])
    }

    @objc private func copyPath(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(id, forType: .string)
    }
}

// MARK: - 配色

/// 跟随编辑器主题（在绘制时取值，系统主题的动态颜色按当前外观解析）
private struct TabColors {
    let bar: NSColor
    let active: NSColor
    let text: NSColor
    let dimText: NSColor
    let separator: NSColor
    let hover: NSColor

    static var current: TabColors {
        let theme = EditorSettings.shared.theme
        let background = theme.background.usingColorSpace(.deviceRGB) ?? theme.background
        let text = theme.text.usingColorSpace(.deviceRGB) ?? theme.text
        return TabColors(
            bar: background.blended(withFraction: 0.06, of: text) ?? background,
            active: background,
            text: text,
            dimText: text.withAlphaComponent(0.6),
            separator: text.withAlphaComponent(0.12),
            hover: background.blended(withFraction: 0.03, of: text) ?? background
        )
    }
}

// MARK: - 标签条

private final class TabStripView: NSView {
    weak var bar: TabBarView?

    private var items: [TabBarItem] = []
    private var current: String?
    private var frames: [NSRect] = []
    private(set) var contentWidth: CGFloat = 0

    private var hoverIndex: Int?
    private var hoverClose = false
    private var pressedClose: Int?
    /// 拖动排序中：被拖的标签 id、鼠标在标签内的横向偏移、当前绘制位置
    private var dragID: String?
    private var dragGrab: CGFloat = 0
    private var dragX: CGFloat = 0
    private var mouseDownPoint: NSPoint?
    private var mouseDownID: String?

    private static let font = NSFont.systemFont(ofSize: 11.5)
    private static let italicFont: NSFont = {
        let descriptor = font.fontDescriptor.withSymbolicTraits(.italic)
        return NSFont(descriptor: descriptor, size: 11.5) ?? font
    }()
    private static let minWidth: CGFloat = 72
    private static let maxWidth: CGFloat = 220
    private static let padding: CGFloat = 10
    private static let closeSize: CGFloat = 16

    override var isFlipped: Bool { true }

    func update(items: [TabBarItem], current: String?) {
        self.items = items
        self.current = current
        if let hoverIndex, hoverIndex >= items.count { self.hoverIndex = nil }
        relayout()
        updateToolTips()
        needsDisplay = true
    }

    private func relayout() {
        var x: CGFloat = 0
        frames = items.map { item in
            let font = item.isPreview ? Self.italicFont : Self.font
            let textWidth = ceil((item.title as NSString).size(withAttributes: [.font: font]).width)
            let width = min(Self.maxWidth, max(Self.minWidth, Self.padding + textWidth + 4 + Self.closeSize + 6))
            defer { x += width }
            return NSRect(x: x, y: 0, width: width, height: TabBarView.height)
        }
        contentWidth = x
    }

    func fitWidth(_ visibleWidth: CGFloat) {
        let size = NSSize(width: max(contentWidth, visibleWidth), height: TabBarView.height)
        if frame.size != size { setFrameSize(size) }
    }

    func scrollCurrentToVisible() {
        guard let current, let index = items.firstIndex(where: { $0.id == current }) else { return }
        scrollToVisible(frames[index])
    }

    private func updateToolTips() {
        removeAllToolTips()
        for (index, item) in items.enumerated() {
            addToolTip(frames[index], owner: item.toolTip as NSString, userData: nil)
        }
    }

    // MARK: 绘制

    override func draw(_ dirtyRect: NSRect) {
        let colors = TabColors.current
        for index in items.indices where items[index].id != dragID {
            drawTab(index, in: frames[index], colors: colors)
        }
        if let dragID, let index = items.firstIndex(where: { $0.id == dragID }) {
            var rect = frames[index]
            rect.origin.x = dragX
            colors.active.withAlphaComponent(0.92).setFill()
            rect.fill()
            drawTab(index, in: rect, colors: colors)
        }
    }

    private func drawTab(_ index: Int, in rect: NSRect, colors: TabColors) {
        let item = items[index]
        let isCurrent = item.id == current
        let isHovered = hoverIndex == index && dragID == nil

        if isCurrent {
            colors.active.setFill()
            rect.fill()
            NSColor.controlAccentColor.setFill()
            NSRect(x: rect.minX, y: 0, width: rect.width, height: 2).fill()
        } else {
            if isHovered {
                colors.hover.setFill()
                rect.fill()
            }
            colors.separator.setFill()
            NSRect(x: rect.minX, y: rect.height - 1, width: rect.width, height: 1).fill()
        }
        colors.separator.setFill()
        NSRect(x: rect.maxX - 1, y: 5, width: 1, height: rect.height - 10).fill()

        // 标题
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingMiddle
        let attributes: [NSAttributedString.Key: Any] = [
            .font: item.isPreview ? Self.italicFont : Self.font,
            .foregroundColor: isCurrent ? colors.text : colors.dimText,
            .paragraphStyle: paragraph,
        ]
        let textRect = NSRect(x: rect.minX + Self.padding, y: (rect.height - 15) / 2,
                              width: rect.width - Self.padding - Self.closeSize - 8, height: 15)
        (item.title as NSString).draw(with: textRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attributes)

        // 关闭按钮 / 未保存圆点
        let closeRect = Self.closeRect(in: rect)
        if isHovered || (isCurrent && !item.isEdited) {
            if isHovered && hoverClose {
                colors.separator.setFill()
                NSBezierPath(roundedRect: closeRect, xRadius: 3, yRadius: 3).fill()
            }
            let path = NSBezierPath()
            let inset = closeRect.insetBy(dx: 5, dy: 5)
            path.move(to: NSPoint(x: inset.minX, y: inset.minY))
            path.line(to: NSPoint(x: inset.maxX, y: inset.maxY))
            path.move(to: NSPoint(x: inset.maxX, y: inset.minY))
            path.line(to: NSPoint(x: inset.minX, y: inset.maxY))
            path.lineWidth = 1.2
            (isCurrent || isHovered ? colors.text : colors.dimText).withAlphaComponent(0.7).setStroke()
            path.stroke()
        } else if item.isEdited {
            let dot = NSRect(x: closeRect.midX - 3.5, y: closeRect.midY - 3.5, width: 7, height: 7)
            (isCurrent ? colors.text : colors.dimText).withAlphaComponent(0.75).setFill()
            NSBezierPath(ovalIn: dot).fill()
        }
    }

    private static func closeRect(in rect: NSRect) -> NSRect {
        NSRect(x: rect.maxX - closeSize - 6, y: (rect.height - closeSize) / 2, width: closeSize, height: closeSize)
    }

    // MARK: 鼠标

    private func index(at point: NSPoint) -> Int? {
        frames.firstIndex { $0.contains(point) }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseMoved(with event: NSEvent) {
        updateHover(convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        hoverIndex = nil
        hoverClose = false
        needsDisplay = true
    }

    private func updateHover(_ point: NSPoint) {
        let index = index(at: point)
        let onClose = index.map { Self.closeRect(in: frames[$0]).contains(point) } ?? false
        if index != hoverIndex || onClose != hoverClose {
            hoverIndex = index
            hoverClose = onClose
            needsDisplay = true
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let index = index(at: point) else { return }
        let id = items[index].id
        if Self.closeRect(in: frames[index]).contains(point) {
            pressedClose = index
            return
        }
        if event.clickCount == 2 {
            bar.map { $0.delegate?.tabBar($0, pin: id) }
            return
        }
        mouseDownPoint = point
        mouseDownID = id
        dragGrab = point.x - frames[index].minX
        if id != current { bar.map { $0.delegate?.tabBar($0, select: id) } }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownPoint, let id = mouseDownID, items.count > 1 else { return }
        let point = convert(event.locationInWindow, from: nil)
        if dragID == nil {
            guard abs(point.x - start.x) > 4 else { return }
            dragID = id
        }
        autoscroll(with: event)
        guard var index = items.firstIndex(where: { $0.id == id }) else { return }
        dragX = max(0, min(point.x - dragGrab, contentWidth - frames[index].width))
        let center = dragX + frames[index].width / 2
        let target = frames.indices.filter { $0 != index && frames[$0].midX < center }.count
        if target != index, let bar {
            bar.delegate?.tabBar(bar, moveFrom: index, to: target)
            index = target
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let pressed = pressedClose, pressed < items.count, Self.closeRect(in: frames[pressed]).contains(point) {
            let id = items[pressed].id
            bar.map { $0.delegate?.tabBar($0, close: [id]) }
        }
        pressedClose = nil
        mouseDownPoint = nil
        mouseDownID = nil
        if dragID != nil {
            dragID = nil
            needsDisplay = true
        }
        updateHover(point)
    }

    override func otherMouseUp(with event: NSEvent) {
        guard event.buttonNumber == 2 else { return super.otherMouseUp(with: event) }
        let point = convert(event.locationInWindow, from: nil)
        guard let index = index(at: point) else { return }
        let id = items[index].id
        bar.map { $0.delegate?.tabBar($0, close: [id]) }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        guard let index = index(at: point), let bar else { return nil }
        return bar.contextMenu(for: items[index].id)
    }

    /// 竖向滚轮也横向滚动标签
    override func scrollWheel(with event: NSEvent) {
        guard let clip = enclosingScrollView?.contentView, abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX) else {
            return super.scrollWheel(with: event)
        }
        var origin = clip.bounds.origin
        let maxX = max(0, frame.width - clip.bounds.width)
        origin.x = max(0, min(maxX, origin.x - event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 8)))
        clip.scroll(to: origin)
        enclosingScrollView?.reflectScrolledClipView(clip)
    }
}
