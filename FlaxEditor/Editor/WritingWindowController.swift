import AppKit
import EditorCore

/// 专注写作：全屏窗口里只有正文，Esc 退出。
/// 用的是同一文档的另一个编辑器，原来的窗口（侧栏、标签、分屏）不受影响
final class WritingWindowController: NSWindowController, NSWindowDelegate {
    private static var open: [WritingWindowController] = []

    let editor: EditorViewController
    private weak var origin: EditorViewController?
    private var isClosing = false

    /// 文档的专注写作窗口（没有时为 nil）
    static func window(for document: Document) -> NSWindow? {
        open.first { $0.editor.document === document }?.window
    }

    /// fullScreen 为 false 时只开窗口、不进全屏（测试用）
    static func show(from origin: EditorViewController, fullScreen: Bool = true) {
        if let existing = open.first(where: { $0.editor.document === origin.document }) {
            existing.window?.makeKeyAndOrderFront(nil)
            return
        }
        let controller = WritingWindowController(origin: origin)
        open.append(controller)
        controller.start(fullScreen: fullScreen)
    }

    private init(origin: EditorViewController) {
        self.origin = origin
        editor = EditorViewController(document: origin.document, isWriting: true)
        let frame = origin.view.window?.frame ?? NSRect(x: 0, y: 0, width: 1000, height: 700)
        let window = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = origin.document.displayName ?? ""
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.tabbingMode = .disallowed
        window.collectionBehavior = [.fullScreenPrimary]
        super.init(window: window)
        window.contentViewController = editor
        window.setFrame(frame, display: false)
        window.delegate = self
        editor.textView.onCancel = { [weak self] in self?.finish() }
        NotificationCenter.default.addObserver(self, selector: #selector(documentWillClose(_:)), name: .documentWillClose, object: origin.document)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func start(fullScreen: Bool) {
        window?.backgroundColor = EditorSettings.shared.theme.background
        showWindow(nil)
        if let selection = origin?.textView.selectedRange() { editor.textView.setSelectedRange(selection) }
        editor.writingLayoutDidChange()
        if fullScreen { window?.toggleFullScreen(nil) }
    }

    /// 退出：先离开全屏，动画结束后关窗口
    func finish() {
        guard let window, !isClosing else { return }
        if window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) } else { window.close() }
    }

    override func cancelOperation(_ sender: Any?) { finish() }

    @objc private func documentWillClose(_ notification: Notification) { finish() }

    // MARK: 窗口

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { editor.document.undoManager }

    func windowDidEnterFullScreen(_ notification: Notification) { editor.writingLayoutDidChange() }

    /// 不管怎么离开全屏，都回到原来的窗口
    func windowDidExitFullScreen(_ notification: Notification) { window?.close() }

    func windowWillClose(_ notification: Notification) {
        guard !isClosing else { return }
        isClosing = true
        let selection = editor.textView.selectedRange()
        editor.textView.onCancel = nil
        editor.completion.close()
        editor.detachFromDocument()
        if let origin, let window = origin.view.window {
            window.makeKeyAndOrderFront(nil)
            origin.showCaret(at: selection)
        }
        // 窗口还在处理关闭，等这一轮结束再放手
        DispatchQueue.main.async { Self.open.removeAll { $0 === self } }
    }
}

// MARK: - 编辑器在专注写作里的样子

extension EditorViewController {
    /// 正文宽度：72 个半角字符（36 个汉字）
    private static let writingColumn = 72.0

    @objc func toggleWritingMode(_ sender: Any?) {
        if isWriting {
            (view.window?.windowController as? WritingWindowController)?.finish()
        } else {
            WritingWindowController.show(from: self)
        }
    }

    func applyWritingSettings() {
        textView.currentLineColor = nil
        textView.indentGuideColors = nil
        view.window?.backgroundColor = EditorSettings.shared.theme.background
        updateWritingLayout()
        writingSelectionDidChange()
    }

    /// 正文居中；打字机滚动时上下各留半屏，第一行和最后一行也能停在中间
    func updateWritingLayout() {
        let clip = scrollView.contentView.bounds.size
        guard clip.width > 0, clip.height > 0 else { return }
        let settings = EditorSettings.shared
        let column = Self.writingColumn * ("0" as NSString).size(withAttributes: [.font: settings.font]).width
        let inset = NSSize(width: max(24, ((clip.width - column) / 2).rounded(.down)),
                           height: settings.typewriterScrolling ? (clip.height / 2).rounded(.down) : 72)
        guard inset != textView.textContainerInset else { return }
        textView.textContainerInset = inset
        setWrapsLines(true)
    }

    func writingLayoutDidChange() {
        view.layoutSubtreeIfNeeded()
        updateWritingLayout()
        centerCaret()
        writingSelectionDidChange()
    }

    func writingSelectionDidChange() {
        let settings = EditorSettings.shared
        textView.focusedRange = settings.dimsOtherParagraphs ? textView.text.paragraphRange(for: textView.selectedRange()) : nil
        guard settings.typewriterScrolling else { return }
        // 用鼠标点选时不滚动，免得选到一半文字跑掉
        if let type = NSApp.currentEvent?.type, [.leftMouseDown, .leftMouseDragged, .leftMouseUp].contains(type) { return }
        DispatchQueue.main.async { [weak self] in self?.centerCaret() }
    }

    /// 把光标所在的行滚到窗口中间
    private func centerCaret() {
        guard EditorSettings.shared.typewriterScrolling, let layoutManager = textView.layoutManager else { return }
        let length = document.textStorage.length
        let location = min(textView.cursorSelections.last?.head ?? 0, length)
        let line: NSRect
        if location == length, layoutManager.extraLineFragmentTextContainer != nil || length == 0 {
            line = layoutManager.extraLineFragmentRect
        } else {
            let character = min(location, length - 1)
            layoutManager.ensureLayout(forCharacterRange: NSRange(location: character, length: 1))
            line = layoutManager.lineFragmentRect(forGlyphAt: layoutManager.glyphIndexForCharacter(at: character), effectiveRange: nil)
        }
        let clip = scrollView.contentView
        let y = (line.midY + textView.textContainerOrigin.y - clip.bounds.height / 2).rounded()
        guard abs(clip.bounds.minY - y) >= 1 else { return }
        clip.scroll(to: clip.constrainBoundsRect(NSRect(x: clip.bounds.minX, y: y, width: clip.bounds.width, height: clip.bounds.height)).origin)
        scrollView.reflectScrolledClipView(clip)
    }

    /// 从专注写作回来：光标放到刚才写的地方
    func showCaret(at selection: NSRange) {
        let length = document.textStorage.length
        let location = min(selection.location, length)
        let range = NSRange(location: location, length: min(selection.length, length - location))
        guard range != textView.selectedRange() else { return }
        folding.reveal(range)
        textView.setSelectedRange(range)
        textView.scrollRangeToVisible(range)
    }
}
