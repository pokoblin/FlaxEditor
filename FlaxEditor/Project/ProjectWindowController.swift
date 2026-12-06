import AppKit

/// 项目窗口：左侧栏（文件树 / 搜索）+ 右侧编辑区。
/// 窗口不属于某个文档；切换文件时把本窗口控制器挂到当前文档上，
/// 让标题、修改状态、保存、撤销都跟随当前文档。
final class ProjectWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    private static var all: [ProjectWindowController] = []

    let rootURL: URL
    private let splitViewController = NSSplitViewController()
    private var sidebarItem: NSSplitViewItem!
    private let sidebar: SidebarViewController
    private let editorContainer = EditorContainerViewController()

    /// 在本窗口打开过的文档及其编辑器（关闭窗口时一并关闭）
    private var documents: [Document] = []
    private var editors: [ObjectIdentifier: EditorViewController] = [:]
    private(set) var currentDocument: Document?

    private var watcher: FileWatcher?
    private var fileListCache: [String]?
    private var fileListCallbacks: [([String]) -> Void] = []
    private var isScanningFiles = false
    private lazy var quickOpenPanel = QuickOpenPanelController { [weak self] path in
        guard let self else { return }
        self.openFile(self.rootURL.appendingPathComponent(path))
    }

    // MARK: 打开 / 查找项目

    static func open(folder url: URL) {
        let root = ProjectFiles.canonicalURL(url)
        if let existing = all.first(where: { $0.rootURL.path == root.path }) {
            existing.showWindow(nil)
            return
        }
        let controller = ProjectWindowController(root: root)
        all.append(controller)
        controller.showWindow(nil)
        NSDocumentController.shared.noteNewRecentDocumentURL(root)
    }

    /// 已接管该文档的项目窗口
    static func owner(of document: Document) -> ProjectWindowController? {
        all.first { $0.documents.contains { $0 === document } }
    }

    /// 根目录包含该文件的项目窗口（嵌套时取最深的根）
    static func project(containing url: URL) -> ProjectWindowController? {
        let path = ProjectFiles.canonicalURL(url).path
        return all.filter { ProjectFiles.path(path, isInside: $0.rootURL.path) }
            .max { $0.rootURL.path.count < $1.rootURL.path.count }
    }

    // MARK: 初始化

    private init(root: URL) {
        rootURL = root
        sidebar = SidebarViewController(rootURL: root)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1080, height: 700),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 520, height: 300)
        window.isRestorable = false
        window.tabbingMode = .disallowed
        super.init(window: window)
        window.delegate = self
        shouldCascadeWindows = true

        sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
        sidebarItem.minimumThickness = 160
        sidebarItem.maximumThickness = 480
        sidebarItem.canCollapse = true
        splitViewController.addSplitViewItem(sidebarItem)
        let editorItem = NSSplitViewItem(viewController: editorContainer)
        editorItem.minimumThickness = 300
        splitViewController.addSplitViewItem(editorItem)

        contentViewController = splitViewController
        window.setContentSize(NSSize(width: 1080, height: 700))
        splitViewController.splitView.layoutSubtreeIfNeeded()
        splitViewController.splitView.setPosition(220, ofDividerAt: 0)
        window.center()
        updateTitle()

        sidebar.fileTree.onOpenFile = { [weak self] url in self?.openFile(url) }
        sidebar.search.project = self

        watcher = FileWatcher(path: root.path) { [weak self] directories, needsRescan in
            self?.filesDidChange(directories: directories, needsRescan: needsRescan)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 文档切换

    /// 打开项目中的文件，可选地选中某个范围
    func openFile(_ url: URL, select range: NSRange? = nil) {
        // 已在独立窗口中打开：直接前置那个窗口
        if let document = NSDocumentController.shared.document(for: url) as? Document,
           let other = document.windowControllers.first(where: { !($0 is ProjectWindowController) }) {
            other.showWindow(nil)
            if let range, let editor = other.contentViewController as? EditorViewController {
                editor.reveal(range: range)
            }
            return
        }
        NSDocumentController.shared.openDocument(withContentsOf: url, display: false) { [weak self] document, _, error in
            guard let self else { return }
            if let document = document as? Document {
                self.show(document, select: range)
            } else if let error, (error as? CocoaError)?.code != .userCancelled {
                self.presentError(error)
            }
        }
    }

    /// 在编辑区显示文档
    func show(_ document: Document, select range: NSRange? = nil) {
        if let other = Self.owner(of: document), other !== self {
            return other.show(document, select: range)
        }
        if document !== currentDocument {
            if !documents.contains(where: { $0 === document }) { documents.append(document) }
            if let old = currentDocument { old.removeWindowController(self) }
            currentDocument = document
            document.addWindowController(self)
            setDocumentEdited(document.isDocumentEdited)

            let key = ObjectIdentifier(document)
            let editor = editors[key] ?? EditorViewController(document: document)
            editors[key] = editor
            editorContainer.show(editor)
            sidebar.outline.editor = editor
            window?.makeFirstResponder(editor.textView)
            updateTitle()
        }
        showWindow(nil)
        if let url = document.fileURL { sidebar.fileTree.reveal(url) }
        if let range, let editor = editors[ObjectIdentifier(document)] {
            DispatchQueue.main.async { editor.reveal(range: range) }
        }
    }

    // MARK: 标题

    override func windowTitle(forDocumentDisplayName displayName: String) -> String {
        "\(displayName) — \(rootURL.lastPathComponent)"
    }

    private func updateTitle() {
        if currentDocument == nil {
            window?.title = rootURL.lastPathComponent
            window?.representedURL = rootURL
        } else {
            synchronizeWindowTitleWithDocumentName()
        }
    }

    // MARK: 文件变化

    private func filesDidChange(directories: [String], needsRescan: Bool) {
        fileListCache = nil
        sidebar.fileTree.refresh(directories: directories, needsRescan: needsRescan)
    }

    /// 项目全部文件（相对路径），后台扫描并缓存
    func fileList(_ completion: @escaping ([String]) -> Void) {
        if let fileListCache { return completion(fileListCache) }
        fileListCallbacks.append(completion)
        guard !isScanningFiles else { return }
        isScanningFiles = true
        let root = rootURL
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let files = ProjectFiles.allFiles(in: root)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isScanningFiles = false
                self.fileListCache = files
                let callbacks = self.fileListCallbacks
                self.fileListCallbacks = []
                callbacks.forEach { $0(files) }
            }
        }
    }

    // MARK: 菜单动作

    @objc func quickOpen(_ sender: Any?) {
        guard let window else { return }
        quickOpenPanel.show(attachedTo: window)
        fileList { [weak self] files in self?.quickOpenPanel.files = files }
    }

    @objc func showProjectSearch(_ sender: Any?) {
        if sidebarItem.isCollapsed { sidebarItem.animator().isCollapsed = false }
        let selected = (window?.firstResponder as? NSTextView).flatMap { textView -> String? in
            let range = textView.selectedRange()
            guard range.length > 0, range.length < 200 else { return nil }
            let text = (textView.string as NSString).substring(with: range)
            return text.contains("\n") ? nil : text
        }
        sidebar.showSearch(query: selected)
    }

    @objc func toggleProjectSidebar(_ sender: Any?) {
        sidebarItem.animator().isCollapsed.toggle()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(toggleProjectSidebar(_:)) {
            menuItem.title = sidebarItem.isCollapsed ? "显示侧栏" : "隐藏侧栏"
        }
        return true
    }

    // MARK: 关闭

    func windowWillClose(_ notification: Notification) {
        watcher?.stop()
        watcher = nil
        quickOpenPanel.close()
        sidebar.search.cancel()

        // 当前文档由 AppKit 随窗口关闭；其余在本窗口打开过的文档在这里保存并关闭
        for document in documents where document !== currentDocument {
            document.removeWindowController(self)
            guard document.windowControllers.isEmpty else { continue }
            if document.isDocumentEdited, document.fileURL != nil {
                document.autosave(withImplicitCancellability: false) { _ in document.close() }
            } else {
                document.close()
            }
        }
        documents = []
        editors = [:]
        sidebar.outline.editor = nil
        DispatchQueue.main.async { Self.all.removeAll { $0 === self } }
    }
}

/// 右侧编辑区容器：显示当前文档的编辑器，没有文档时显示提示
final class EditorContainerViewController: NSViewController {
    private let placeholder = NSTextField(labelWithString: "⌘P 快速打开")
    private var current: NSViewController?

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        placeholder.font = .systemFont(ofSize: 13)
        placeholder.textColor = .tertiaryLabelColor
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(placeholder)
        NSLayoutConstraint.activate([
            placeholder.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            placeholder.centerYAnchor.constraint(equalTo: root.centerYAnchor),
        ])
        view = root
    }

    func show(_ controller: NSViewController) {
        guard controller !== current else { return }
        if let current {
            current.view.removeFromSuperview()
            current.removeFromParent()
        }
        addChild(controller)
        let content = controller.view
        content.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            content.topAnchor.constraint(equalTo: view.topAnchor),
            content.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        placeholder.isHidden = true
        current = controller
    }
}
