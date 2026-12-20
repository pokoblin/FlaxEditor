import AppKit

/// 分屏编辑：主编辑器（窗口的当前文档）旁边再开一个编辑器，左右或上下排列。
/// 副编辑器可以是同一文档的另一个视图，也可以是别的文件；它的文档只在分屏里打开时，关掉分屏就保存并关闭它。
final class SplitEditorViewController: NSViewController, NSSplitViewDelegate, NSMenuItemValidation {
    /// 所有分屏（判断某个文档还有没有别处在显示）
    private static let all = NSHashTable<SplitEditorViewController>.weakObjects()

    private let splitView = ChromeSplitView()
    private let primaryHost = NSView()
    private let secondaryHost = NSView()
    private let header = SplitPaneHeaderView()

    private(set) var primary: EditorViewController?
    private(set) var secondary: EditorViewController?

    /// 分屏状态改变（项目窗口据此刷新标签栏等）
    var onChange: (() -> Void)?

    init(primary: EditorViewController? = nil) {
        super.init(nibName: nil, bundle: nil)
        if let primary { setPrimary(primary) }
        Self.all.add(self)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        NotificationCenter.default.removeObserver(self)
        if let windowObserver { NotificationCenter.default.removeObserver(windowObserver) }
    }

    override func loadView() {
        splitView.dividerStyle = .thin
        splitView.isVertical = true
        splitView.delegate = self
        splitView.autosaveName = nil
        splitView.addArrangedSubview(primaryHost)
        header.translatesAutoresizingMaskIntoConstraints = false
        header.closeButton.target = self
        header.closeButton.action = #selector(closeSplit(_:))
        secondaryHost.addSubview(header)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: secondaryHost.topAnchor),
            header.leadingAnchor.constraint(equalTo: secondaryHost.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: secondaryHost.trailingAnchor),
        ])
        view = splitView
        NotificationCenter.default.addObserver(self, selector: #selector(documentWillClose(_:)), name: .documentWillClose, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(documentStateDidChange(_:)), name: .documentEditedDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(documentStateDidChange(_:)), name: .documentFileURLDidChange, object: nil)
    }

    nonisolated(unsafe) private var windowObserver: NSObjectProtocol?

    /// 窗口关闭时收起分屏，只在分屏里打开的文档随之保存并关闭
    override func viewDidAppear() {
        super.viewDidAppear()
        guard windowObserver == nil, let window = view.window else { return }
        windowObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.unsplit() }
        }
    }

    // MARK: 主编辑器

    /// 换主编辑器（项目窗口切换标签时）；nil 为没有打开的文档
    func setPrimary(_ editor: EditorViewController?) {
        _ = view
        guard editor !== primary else { return }
        if let old = primary {
            old.view.removeFromSuperview()
            old.removeFromParent()
        }
        primary = editor
        guard let editor else { return }
        addChild(editor)
        embed(editor.view, in: primaryHost, below: nil)
    }

    private func embed(_ child: NSView, in host: NSView, below top: NSView?) {
        child.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(child)
        NSLayoutConstraint.activate([
            child.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            child.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            child.topAnchor.constraint(equalTo: top?.bottomAnchor ?? host.topAnchor),
            child.bottomAnchor.constraint(equalTo: host.bottomAnchor),
        ])
    }

    // MARK: 副编辑器

    var isSplit: Bool { secondary != nil }
    var isVertical: Bool { splitView.isVertical }

    /// 在副栏显示文档（nil：主编辑器的文档）；已分屏时换掉副栏的文档，并按 vertical 调整方向
    func split(vertical: Bool, document: Document? = nil) {
        guard let document = document ?? primary?.document else { return NSSound.beep() }
        _ = view
        splitView.isVertical = vertical
        if let secondary, secondary.document === document {
            splitView.adjustSubviews()
            view.window?.makeFirstResponder(secondary.textView)
            return
        }
        let wasSplit = isSplit
        removeSecondary()
        let editor = EditorViewController(document: document)
        secondary = editor
        addChild(editor)
        embed(editor.view, in: secondaryHost, below: header)
        if !wasSplit { splitView.addArrangedSubview(secondaryHost) }
        updateHeader()
        splitView.layoutSubtreeIfNeeded()
        let total = vertical ? splitView.bounds.width : splitView.bounds.height
        if !wasSplit { splitView.setPosition((total - splitView.dividerThickness) / 2, ofDividerAt: 0) }
        // 新编辑器从主编辑器的光标处开始（同一文档时）
        if document === primary?.document, let primary {
            let selection = primary.textView.selectedRange()
            DispatchQueue.main.async { editor.reveal(range: NSRange(location: selection.location, length: 0)) }
        }
        view.window?.makeFirstResponder(editor.textView)
        onChange?()
    }

    /// 关掉副栏；它的文档没有别处在显示时保存并关闭
    func unsplit() {
        guard isSplit else { return }
        let focusWasSecondary = secondary.map(isFocused) ?? false
        let document = removeSecondary()
        secondaryHost.removeFromSuperview()
        if let document { Self.release(document) }
        if focusWasSecondary, let primary { view.window?.makeFirstResponder(primary.textView) }
        onChange?()
    }

    @discardableResult
    private func removeSecondary() -> Document? {
        guard let editor = secondary else { return nil }
        editor.view.removeFromSuperview()
        editor.removeFromParent()
        editor.detachFromDocument()
        secondary = nil
        return editor.document
    }

    private func isFocused(_ editor: EditorViewController) -> Bool {
        guard let responder = view.window?.firstResponder as? NSView else { return false }
        return responder.isDescendant(of: editor.view)
    }

    private func updateHeader() {
        guard let document = secondary?.document else { return }
        header.titleLabel.stringValue = document.displayName ?? ""
        header.titleLabel.toolTip = document.fileURL?.path
        header.isEdited = document.isDocumentEdited
    }

    /// 文档还在别处显示（自己的窗口、项目标签、其他分屏）就留着，否则保存后关闭
    private static func release(_ document: Document) {
        guard document.windowControllers.isEmpty, ProjectWindowController.owner(of: document) == nil,
              !all.allObjects.contains(where: { $0.secondary?.document === document || $0.primary?.document === document })
        else { return }
        if document.isDocumentEdited, document.fileURL != nil {
            document.autosave(withImplicitCancellability: false) { _ in document.close() }
        } else {
            document.close()
        }
    }

    /// 别处关闭了副栏的文档（如关掉它的标签）：副栏跟着关
    @objc private func documentWillClose(_ notification: Notification) {
        guard let document = notification.object as? Document, secondary?.document === document else { return }
        removeSecondary()
        secondaryHost.removeFromSuperview()
        onChange?()
    }

    @objc private func documentStateDidChange(_ notification: Notification) {
        guard let document = notification.object as? Document, secondary?.document === document else { return }
        updateHeader()
    }

    // MARK: 菜单动作

    @objc func splitEditorRight(_ sender: Any?) { split(vertical: true) }

    @objc func splitEditorDown(_ sender: Any?) { split(vertical: false) }

    @objc func closeSplit(_ sender: Any?) { unsplit() }

    @objc func openFileInSplit(_ sender: Any?) {
        guard let window = view.window else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = String(localized: "Open in Split")
        if let url = primary?.document.fileURL { panel.directoryURL = url.deletingLastPathComponent() }
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.openInSplit(url)
        }
    }

    /// 在副栏打开文件（已打开的文档直接用）
    func openInSplit(_ url: URL) {
        let vertical = isSplit ? isVertical : true
        NSDocumentController.shared.openDocument(withContentsOf: url, display: false) { [weak self] document, _, error in
            if let document = document as? Document {
                self?.split(vertical: vertical, document: document)
            } else if let error, (error as? CocoaError)?.code != .userCancelled {
                self?.presentError(error)
            }
        }
    }

    @objc func focusOtherPane(_ sender: Any?) {
        guard let primary, let secondary else { return NSSound.beep() }
        let target = isFocused(secondary) ? primary : secondary
        view.window?.makeFirstResponder(target.textView)
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(splitEditorRight(_:)):
            menuItem.state = isSplit && splitView.isVertical ? .on : .off
            return primary != nil
        case #selector(splitEditorDown(_:)):
            menuItem.state = isSplit && !splitView.isVertical ? .on : .off
            return primary != nil
        case #selector(openFileInSplit(_:)):
            return primary != nil
        case #selector(closeSplit(_:)), #selector(focusOtherPane(_:)):
            return isSplit
        default:
            return true
        }
    }

    // MARK: NSSplitViewDelegate

    func splitView(_ splitView: NSSplitView, constrainMinCoordinate proposedMinimumPosition: CGFloat, ofSubviewAt dividerIndex: Int) -> CGFloat {
        proposedMinimumPosition + 120
    }

    func splitView(_ splitView: NSSplitView, constrainMaxCoordinate proposedMaximumPosition: CGFloat, ofSubviewAt dividerIndex: Int) -> CGFloat {
        proposedMaximumPosition - 120
    }
}

/// 副栏顶部：文件名（有改动时带圆点）和关闭按钮
final class SplitPaneHeaderView: ChromeView {
    static let height: CGFloat = 24

    let titleLabel = NSTextField(labelWithString: "")
    let closeButton = NSButton()
    private let editedDot = NSTextField(labelWithString: "●")

    var isEdited = false { didSet { editedDot.isHidden = !isEdited } }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        titleLabel.font = .systemFont(ofSize: 11)
        titleLabel.textColor = .secondaryLabelColor
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        editedDot.font = .systemFont(ofSize: 8)
        editedDot.textColor = .tertiaryLabelColor
        editedDot.isHidden = true
        closeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: String(localized: "Close Split"))
        closeButton.imageScaling = .scaleProportionallyDown
        closeButton.isBordered = false
        closeButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 9, weight: .semibold)
        closeButton.contentTintColor = .secondaryLabelColor
        closeButton.toolTip = String(localized: "Close Split")
        applyColors()

        let stack = NSStackView(views: [titleLabel, editedDot, NSView(), closeButton])
        stack.orientation = .horizontal
        stack.spacing = 4
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 10, bottom: 0, right: 8)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.height),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: 16),
            closeButton.heightAnchor.constraint(equalToConstant: 16),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func chromeDidChange() {
        super.chromeDidChange()
        applyColors()
    }

    private func applyColors() {
        let chrome = ChromeColors.current
        titleLabel.textColor = chrome.secondaryText
        editedDot.textColor = chrome.tertiaryText
        closeButton.contentTintColor = chrome.secondaryText
    }

    override func draw(_ dirtyRect: NSRect) {
        let chrome = ChromeColors.current
        chrome.background.setFill()
        bounds.fill()
        chrome.separator.setFill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }

    override var isFlipped: Bool { true }
}
