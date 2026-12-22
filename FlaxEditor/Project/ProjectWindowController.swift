import AppKit
import EditorCore

/// 项目窗口：左侧栏（文件树 / 搜索）+ 右侧编辑区（顶部是打开文件的标签栏）。
/// 窗口不属于某个文档；切换标签时把本窗口控制器挂到当前文档上，
/// 让标题、修改状态、保存、撤销都跟随当前文档。
final class ProjectWindowController: NSWindowController, NSWindowDelegate, NSWindowRestoration, NSMenuItemValidation, TabBarViewDelegate {
    private static var all: [ProjectWindowController] = []

    /// 「显示 › 使用预览标签」
    static let previewTabsKey = "previewTabs"
    static var previewTabsEnabled: Bool {
        get { UserDefaults.standard.object(forKey: previewTabsKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: previewTabsKey)
            NotificationCenter.default.post(name: .editorSettingsDidChange, object: nil)
        }
    }

    let rootURL: URL
    private let splitViewController = NSSplitViewController()
    private var sidebarItem: NSSplitViewItem!
    private let sidebar: SidebarViewController
    private let editorContainer = EditorContainerViewController()

    /// 打开的标签（id 为文件的规范化绝对路径）及对应的文档、编辑器
    private var tabs = TabList()
    private var tabDocuments: [String: Document] = [:]
    private var editors: [ObjectIdentifier: EditorViewController] = [:]
    private(set) var currentDocument: Document?
    /// 还没建编辑器的标签要恢复的光标位置（会话恢复、重新打开关闭的标签）
    private var pendingSelections: [String: Int] = [:]
    private var closedSelections: [String: Int] = [:]
    /// 没保存就关掉的未命名标签的文本，⇧⌘T 时放回新的未命名标签（只在内存里）
    private var discardedTexts: [String: String] = [:]
    private var isRestoring = false
    private var editedStates: [String: Bool] = [:]

    /// ⌃Tab 按最近使用顺序切换：按住 ⌃ 期间连续切换，松开 ⌃ 才记入最近使用
    private var cycle: (order: [String], index: Int)?
    private var keyMonitor: Any?
    private var flagsMonitor: Any?

    private var watcher: FileWatcher?
    private var fileListCache: [String]?
    /// 文件变化的代数：扫描期间有变化时扫描结果不缓存
    private var fileListGeneration = 0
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
        controller.restoreSession()
        NSDocumentController.shared.noteNewRecentDocumentURL(root)
    }

    /// 已接管该文档的项目窗口
    static func owner(of document: Document) -> ProjectWindowController? {
        all.first { $0.tabDocuments.values.contains { $0 === document } }
    }

    /// 根目录包含该文件的项目窗口（嵌套时取最深的根）
    static func project(containing url: URL) -> ProjectWindowController? {
        let path = ProjectFiles.canonicalURL(url).path
        return all.filter { ProjectFiles.path(path, isInside: $0.rootURL.path) }
            .max { $0.rootURL.path.count < $1.rootURL.path.count }
    }

    /// 退出前保存所有项目窗口的标签会话
    static func saveAllSessions() {
        all.forEach { $0.saveSession() }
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
        // 退出后下次打开时由 ProjectWindowController.restoreWindow 恢复
        window.identifier = Self.windowIdentifier
        window.restorationClass = ProjectWindowController.self
        window.tabbingMode = .disallowed
        super.init(window: window)
        window.delegate = self
        shouldCascadeWindows = true

        let splitView = ChromeSplitView()
        splitView.isVertical = true
        splitView.dividerStyle = .thin
        splitViewController.splitView = splitView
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
        editorContainer.tabBar.delegate = self

        sidebar.fileTree.onOpenFile = { [weak self] url in self?.openFile(url, preview: true) }
        sidebar.fileTree.onPinFile = { [weak self] url in self?.openFile(url) }
        sidebar.fileTree.onOpenInSplit = { [weak self] url in
            guard let self, self.currentDocument != nil else { return NSSound.beep() }
            self.editorContainer.split.openInSplit(url)
        }
        sidebar.fileTree.onCompareFile = { [weak self] url in
            guard let current = self?.currentDocument else { return NSSound.beep() }
            DiffWindowController.show(left: .file(url), right: .document(current))
        }
        sidebar.fileTree.onMoveFile = { try Self.moveFile(from: $0, to: $1) }
        sidebar.fileTree.onTrashFile = { [weak self] url in self?.trashFile(url) }
        sidebar.search.project = self

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(documentEditedDidChange(_:)), name: .documentEditedDidChange, object: nil)
        center.addObserver(self, selector: #selector(documentFileURLDidChange(_:)), name: .documentFileURLDidChange, object: nil)

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.window, event.keyCode == 48 else { return event }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.shift, .capsLock, .function])
            guard flags == .control else { return event }
            self.cycleRecentTabs(backward: event.modifierFlags.contains(.shift))
            return nil
        }

        watcher = FileWatcher(path: root.path) { [weak self] directories, needsRescan in
            self?.filesDidChange(directories: directories, needsRescan: needsRescan)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 打开文件

    /// 打开项目中的文件，可选地选中某个范围。preview：以预览标签打开（替换已有的预览标签）
    func openFile(_ url: URL, select range: NSRange? = nil, preview: Bool = false) {
        // 已在独立窗口中打开：直接前置那个窗口
        if let document = NSDocumentController.shared.document(for: url) as? Document,
           let other = document.windowControllers.first(where: { !($0 is ProjectWindowController) }) {
            other.showWindow(nil)
            if let range, let editor = (other as? DocumentWindowController)?.editor {
                editor.reveal(range: range)
            }
            return
        }
        NSDocumentController.shared.openDocument(withContentsOf: url, display: false) { [weak self] document, _, error in
            guard let self else { return }
            if let document = document as? Document {
                self.show(document, select: range, preview: preview)
            } else if let error, (error as? CocoaError)?.code != .userCancelled {
                self.presentError(error)
            }
        }
    }

    /// 在标签中显示文档（已有标签则切过去）
    func show(_ document: Document, select range: NSRange? = nil, preview: Bool = false) {
        if let other = Self.owner(of: document), other !== self {
            return other.show(document, select: range, preview: preview)
        }
        let id = tabID(of: document) ?? newTabID(for: document)
        tabDocuments[id] = document
        if let replaced = tabs.open(id, preview: preview && Self.previewTabsEnabled), replaced != id {
            discardDocument(replaced, saving: true)
        }
        displayCurrent()
        showWindow(nil)
        if let range, let editor = editors[ObjectIdentifier(document)] {
            DispatchQueue.main.async { editor.reveal(range: range) }
        }
    }

    func tabID(of document: Document) -> String? {
        tabDocuments.first { $0.value === document }?.key
    }

    private func newTabID(for document: Document) -> String {
        document.fileURL.map { ProjectFiles.canonicalURL($0).path } ?? "untitled:\(ObjectIdentifier(document).hashValue)"
    }

    /// 把编辑区切到 tabs.current
    private func displayCurrent() {
        guard let id = tabs.current, let document = tabDocuments[id] else {
            showEmpty()
            return
        }
        if document !== currentDocument {
            if let old = currentDocument { old.removeWindowController(self) }
            currentDocument = document
            document.addWindowController(self)
            window?.restorationClass = ProjectWindowController.self
            setDocumentEdited(document.isDocumentEdited)

            let editor = editor(for: document, id: id)
            editorContainer.show(editor)
            sidebar.outline.editor = editor
            window?.makeFirstResponder(editor.textView)
            updateTitle()
        }
        if let url = document.fileURL { sidebar.fileTree.reveal(url) }
        reloadTabBar()
        saveSession()
    }

    /// 已为文档建好的编辑器（显示过的标签才有）
    func existingEditor(for document: Document) -> EditorViewController? {
        editors[ObjectIdentifier(document)]
    }

    private func editor(for document: Document, id: String) -> EditorViewController {
        let key = ObjectIdentifier(document)
        if let editor = editors[key] { return editor }
        let editor = EditorViewController(document: document)
        editors[key] = editor
        if let location = pendingSelections.removeValue(forKey: id), location > 0 {
            DispatchQueue.main.async { editor.reveal(range: NSRange(location: location, length: 0)) }
        }
        return editor
    }

    private func showEmpty() {
        if let old = currentDocument { old.removeWindowController(self) }
        currentDocument = nil
        setDocumentEdited(false)
        editorContainer.showPlaceholder()
        sidebar.outline.editor = nil
        updateTitle()
        reloadTabBar()
        saveSession()
    }

    private func reloadTabBar() {
        let titles = TabTitles.titles(for: tabs.ids.filter { $0.hasPrefix("/") })
        let prefix = rootURL.path + "/"
        let items = tabs.tabs.map { tab -> TabBarItem in
            let document = tabDocuments[tab.id]
            let title = titles[tab.id] ?? document?.displayName ?? tab.id
            let toolTip = tab.id.hasPrefix(prefix) ? String(tab.id.dropFirst(prefix.count)) : (tab.id.hasPrefix("/") ? tab.id : title)
            return TabBarItem(id: tab.id, title: title, toolTip: toolTip, isPreview: tab.isPreview,
                              isEdited: document?.isDocumentEdited ?? false)
        }
        editorContainer.tabBar.update(items: items, current: tabs.current)
    }

    // MARK: 关闭标签

    /// 关闭若干标签：有改动的先原地自动保存，保存不了的询问
    func closeTabs(_ ids: [String]) {
        ids.forEach(requestClose)
    }

    private func requestClose(_ id: String) {
        guard tabs.contains(id) else { return }
        guard let document = tabDocuments[id], document.isDocumentEdited, !document.closesWithoutAsking else { return finishClose(id, discard: false) }
        guard document.fileURL != nil else {
            guard DraftStore.canSave(document) else { return askToSaveUntitled(id) }
            // 存成草稿后标签换成草稿文件的路径
            return DraftStore.save(document) { [weak self] saved in
                guard let self else { return }
                if saved, let newID = self.tabID(of: document) { self.finishClose(newID, discard: false) } else { self.askToSaveUntitled(id) }
            }
        }
        // 当前编码存不了的改动：自动保存写不进文件，改为询问（存为 UTF-8 / 不存储 / 取消）
        if document.unencodableText != nil { return askToSaveUntitled(id) }
        document.autosave(withImplicitCancellability: false) { [weak self] error in
            DispatchQueue.main.async {
                if let error { self?.confirmDiscard(id, error: error) } else { self?.finishClose(id, discard: false) }
            }
        }
    }

    /// 未命名标签（或当前编码存不了的改动）：选中后询问是否保存；未命名标签不保存的文本记下，⇧⌘T 可以找回
    private func askToSaveUntitled(_ id: String) {
        guard tabs.contains(id), let document = tabDocuments[id] else { return }
        if tabs.current != id {
            tabs.select(id)
            displayCurrent()
        }
        document.canClose { [weak self] shouldClose in
            guard shouldClose, let self, let id = self.tabID(of: document) else { return }
            let discarded = document.fileURL == nil
            if discarded { self.discardedTexts[id] = document.textStorage.string }
            self.finishClose(id, discard: discarded)
        }
    }

    private func confirmDiscard(_ id: String, error: Error?) {
        guard tabs.contains(id), let window else { return }
        if tabs.current != id {
            tabs.select(id)
            displayCurrent()
        }
        let alert = NSAlert()
        let name = tabDocuments[id]?.displayName ?? (id as NSString).lastPathComponent
        alert.messageText = String(localized: "“\(name)” couldn’t be saved")
        alert.informativeText = error?.localizedDescription ?? String(localized: "This file doesn’t have a location yet. If you close it without saving, your changes will be lost.")
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.addButton(withTitle: String(localized: "Close Without Saving"))
        alert.buttons[1].hasDestructiveAction = true
        alert.beginSheetModal(for: window) { [weak self] response in
            if response == .alertSecondButtonReturn { self?.finishClose(id, discard: true) }
        }
    }

    /// keepsWindow：即使设置了「关掉最后一个标签时关闭窗口」也留着窗口
    func finishClose(_ id: String, discard: Bool, keepsWindow: Bool = false) {
        guard tabs.contains(id) else { return }
        let wasCurrent = tabs.current == id
        if let location = selection(of: id) { closedSelections[id] = location }
        tabs.close(id)
        discardDocument(id, saving: !discard)
        if wasCurrent {
            displayCurrent()
        } else {
            reloadTabBar()
            saveSession()
        }
        if tabs.tabs.isEmpty, !keepsWindow, EditorSettings.shared.closesWindowWithLastTab {
            window?.performClose(nil)
        }
    }

    /// 移除标签对应的文档和编辑器（不改标签列表）；文档不再有窗口时关闭它
    private func discardDocument(_ id: String, saving: Bool) {
        pendingSelections[id] = nil
        guard let document = tabDocuments.removeValue(forKey: id) else { return }
        editors.removeValue(forKey: ObjectIdentifier(document))?.detachFromDocument()
        if document === currentDocument {
            document.removeWindowController(self)
            currentDocument = nil
        }
        guard document.windowControllers.isEmpty else { return }
        if saving, document.isDocumentEdited, document.fileURL != nil {
            document.autosave(withImplicitCancellability: false) { _ in document.close() }
        } else {
            document.close()
        }
    }

    private func selection(of id: String) -> Int? {
        if let document = tabDocuments[id], let editor = editors[ObjectIdentifier(document)] {
            return editor.textView.selectedRange().location
        }
        return pendingSelections[id]
    }

    // MARK: 文档状态

    @objc private func documentEditedDidChange(_ notification: Notification) {
        guard let document = notification.object as? Document, let id = tabID(of: document) else { return }
        // 未命名标签的文本在恢复数据里：每次改动都要重新记
        if document.fileURL == nil { window?.invalidateRestorableState() }
        // 编辑、保存都会把预览标签转为固定；每次按键都会来，状态没变就不重画
        let wasPreview = tabs.tab(id)?.isPreview ?? false
        let edited = document.isDocumentEdited
        guard wasPreview || editedStates[id] != edited else { return }
        tabs.pin(id)
        editedStates[id] = edited
        reloadTabBar()
        if wasPreview { saveSession() }
    }

    @objc private func documentFileURLDidChange(_ notification: Notification) {
        guard let document = notification.object as? Document, let old = tabID(of: document), let url = document.fileURL else { return }
        let new = ProjectFiles.canonicalURL(url).path
        guard new != old else { return }
        // 被另存为覆盖的旧文档不能再自动保存，否则会把旧内容写回刚保存的文件
        if let existing = tabDocuments[new], existing !== document { discardDocument(new, saving: false) }
        tabs.rename(old, to: new)
        tabDocuments[old] = nil
        tabDocuments[new] = document
        reloadTabBar()
        saveSession()
    }

    // MARK: TabBarViewDelegate

    func tabBar(_ bar: TabBarView, select id: String) {
        tabs.select(id)
        displayCurrent()
    }

    func tabBar(_ bar: TabBarView, openInSplit id: String) {
        guard let document = tabDocuments[id], currentDocument != nil else { return NSSound.beep() }
        editorContainer.split.split(vertical: editorContainer.split.isSplit ? editorContainer.split.isVertical : true, document: document)
    }

    func tabBar(_ bar: TabBarView, close ids: [String]) {
        closeTabs(ids)
    }

    func tabBar(_ bar: TabBarView, pin id: String) {
        tabs.pin(id)
        reloadTabBar()
        saveSession()
    }

    func tabBar(_ bar: TabBarView, moveFrom source: Int, to destination: Int) {
        tabs.move(from: source, to: destination)
        reloadTabBar()
        saveSession()
    }

    // MARK: 标签命令

    /// ⌘W：关闭当前标签；没有标签时关闭窗口
    @objc func closeTabOrWindow(_ sender: Any?) {
        if let current = tabs.current {
            requestClose(current)
        } else {
            window?.performClose(sender)
        }
    }

    /// ⌘T：新建未命名标签
    @objc func newTab(_ sender: Any?) {
        guard let document = Self.makeUntitledDocument() else { return NSSound.beep() }
        show(document)
    }

    private static func makeUntitledDocument() -> Document? {
        let controller = NSDocumentController.shared
        guard let type = controller.defaultType,
              let document = try? controller.makeUntitledDocument(ofType: type) as? Document else { return nil }
        controller.addDocument(document)
        return document
    }

    /// 窗口恢复时还原未命名标签（接在已恢复的标签后面）。autosavePaths 与 texts 一一对应（"" 为没有）：
    /// 崩溃后系统还会按自动保存副本另行重新打开这些文档，那份比恢复数据里的文本新，
    /// 用它代替，免得同一份文本既在标签里又单独开一个窗口
    private func addUntitledTabs(_ texts: [String], autosavePaths: [String] = []) {
        for (index, text) in texts.enumerated() {
            let path = index < autosavePaths.count ? autosavePaths[index] : ""
            let document: Document
            if !path.isEmpty, let reopened = Self.reopenedUntitled(autosavedAt: path) {
                // 系统已经先打开了它：收进标签，关掉它自己的窗口
                for controller in reopened.windowControllers {
                    reopened.removeWindowController(controller)
                    controller.close()
                }
                document = reopened
            } else {
                guard let made = Self.makeUntitledDocument() else { continue }
                made.restoreUnsavedText(text)
                document = made
                // 系统稍后才打开副本时，在它建窗口前换掉这份（见 adoptReopenedUntitled）
                if !path.isEmpty { Self.untitledPlaceholders[path] = (self, made) }
            }
            let id = newTabID(for: document)
            tabDocuments[id] = document
            tabs.open(id, preview: false)
        }
    }

    private static func reopenedUntitled(autosavedAt path: String) -> Document? {
        NSDocumentController.shared.documents.lazy.compactMap { $0 as? Document }.first {
            $0.fileURL == nil && $0.autosavedContentsFileURL?.standardizedFileURL.path == path && owner(of: $0) == nil
        }
    }

    /// 按恢复数据新建、等着被系统重新打开的自动保存副本替换的未命名标签：自动保存路径 → 项目窗口和占位文档
    private static var untitledPlaceholders: [String: (project: ProjectWindowController, document: Document)] = [:]

    /// 系统重新打开了某个未命名标签的自动保存副本、要给它建窗口时：换掉按恢复数据新建的那份，返回是否已收进标签
    static func adoptReopenedUntitled(_ document: Document) -> Bool {
        guard document.fileURL == nil, let path = document.autosavedContentsFileURL?.standardizedFileURL.path,
              let (project, placeholder) = untitledPlaceholders.removeValue(forKey: path),
              let id = project.tabID(of: placeholder) else { return false }
        project.tabDocuments[id] = document
        if project.currentDocument === placeholder {
            placeholder.removeWindowController(project)
            project.currentDocument = nil
        }
        project.editors.removeValue(forKey: ObjectIdentifier(placeholder))?.detachFromDocument()
        placeholder.close()
        project.displayCurrent()
        return true
    }

    /// ⇧⌘T：重新打开最近关闭的标签
    @objc func reopenClosedTab(_ sender: Any?) {
        guard let id = tabs.popClosed(where: { discardedTexts[$0] != nil || FileManager.default.fileExists(atPath: $0) }) else { return NSSound.beep() }
        let location = closedSelections.removeValue(forKey: id)
        if let text = discardedTexts.removeValue(forKey: id) {
            guard let document = Self.makeUntitledDocument() else { return NSSound.beep() }
            document.restoreUnsavedText(text)
            return show(document, select: location.map { NSRange(location: min($0, document.textStorage.length), length: 0) })
        }
        if let location { pendingSelections[id] = location }
        openFile(URL(fileURLWithPath: id))
    }

    @objc func selectNextTab(_ sender: Any?) {
        if let id = tabs.neighbor(offset: 1) { tabBar(editorContainer.tabBar, select: id) }
    }

    @objc func selectPreviousTab(_ sender: Any?) {
        if let id = tabs.neighbor(offset: -1) { tabBar(editorContainer.tabBar, select: id) }
    }

    /// ⌘1…⌘9（⌘9 为最后一个）
    @objc func selectTabByNumber(_ sender: NSMenuItem) {
        if let id = tabs.tab(number: sender.tag) { tabBar(editorContainer.tabBar, select: id) }
    }

    /// 菜单里的「最近使用的标签」（键盘上的 ⌃Tab / ⌃⇧Tab 由按键监听处理）
    @objc func selectRecentTab(_ sender: Any?) {
        cycleRecentTabs(backward: false)
    }

    private func cycleRecentTabs(backward: Bool) {
        guard tabs.tabs.count > 1 else { return }
        if cycle == nil {
            cycle = (tabs.recentOpen, 0)
            flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                if !event.modifierFlags.contains(.control) { self?.endCycle() }
                return event
            }
        }
        guard var state = cycle else { return }
        state.order.removeAll { !tabs.contains($0) }
        guard !state.order.isEmpty else { return endCycle() }
        let count = state.order.count
        state.index = ((state.index + (backward ? -1 : 1)) % count + count) % count
        cycle = state
        tabs.show(state.order[state.index])
        displayCurrent()
        // 不是按住 ⌃ 触发（菜单点击）时立即结束
        if !NSEvent.modifierFlags.contains(.control) { endCycle() }
    }

    private func endCycle() {
        if let flagsMonitor { NSEvent.removeMonitor(flagsMonitor) }
        flagsMonitor = nil
        cycle = nil
        if let current = tabs.current { tabs.touch(current) }
        saveSession()
    }

    // MARK: 会话

    private var sessionKey: String { "TabSession " + rootURL.path }

    func saveSession() {
        guard !isRestoring else { return }
        var selections = pendingSelections
        for id in tabDocuments.keys {
            if let location = selection(of: id) { selections[id] = location }
        }
        guard let data = TabSession(list: tabs, root: rootURL.path, selections: selections).encoded() else { return }
        UserDefaults.standard.set(data, forKey: sessionKey)
        window?.invalidateRestorableState()
    }

    /// 按上次的会话依次打开文件（已删除的跳过），最后切到上次的当前标签。
    /// session 为 nil 时用这个文件夹存在偏好设置里的会话；unsavedTexts：相对路径 → 上次没能写进文件的文本
    private func restoreSession(_ restored: TabSession? = nil, unsavedTexts: [String: String] = [:], editedPaths: Set<String> = [],
                                untitledTexts: [String] = [], untitledAutosavePaths: [String] = []) {
        guard tabs.tabs.isEmpty else { return }
        guard let session = restored ?? UserDefaults.standard.data(forKey: sessionKey).flatMap(TabSession.decode),
              !session.entries.isEmpty else {
            if !untitledTexts.isEmpty {
                addUntitledTabs(untitledTexts, autosavePaths: untitledAutosavePaths)
                displayCurrent()
            }
            return
        }
        isRestoring = true
        let entries = session.entries
        let root = rootURL

        func finish() {
            isRestoring = false
            addUntitledTabs(untitledTexts, autosavePaths: untitledAutosavePaths)
            if let current = session.current {
                let id = ProjectFiles.canonicalURL(root.appendingPathComponent(current)).path
                if tabs.contains(id) { tabs.select(id) }
            }
            displayCurrent()
        }

        func open(_ index: Int) {
            guard index < entries.count else { return finish() }
            let entry = entries[index]
            let url = root.appendingPathComponent(entry.path)
            guard FileManager.default.fileExists(atPath: url.path) else { return open(index + 1) }
            if let document = NSDocumentController.shared.document(for: url) as? Document,
               document.windowControllers.contains(where: { !($0 is ProjectWindowController) }) {
                return open(index + 1)
            }
            NSDocumentController.shared.openDocument(withContentsOf: url, display: false) { [weak self] document, _, _ in
                guard let self else { return }
                if let document = document as? Document, Self.owner(of: document) == nil {
                    if let text = unsavedTexts[entry.path] {
                        document.restoreUnsavedText(text)
                    } else if editedPaths.contains(entry.path), !document.isDocumentEdited {
                        document.updateChangeCount(.changeDone)
                    }
                    let id = self.newTabID(for: document)
                    self.tabDocuments[id] = document
                    self.tabs.open(id, preview: entry.isPreview)
                    if entry.selection > 0 { self.pendingSelections[id] = entry.selection }
                }
                open(index + 1)
            }
        }
        open(0)
    }

    // MARK: 窗口恢复（退出后下次打开时）

    static let windowIdentifier = NSUserInterfaceItemIdentifier("ProjectWindow")

    private enum RestorationKey {
        static let root = "flaxProjectRoot", session = "flaxProjectSession", unsavedTexts = "flaxProjectUnsavedTexts"
        static let editedPaths = "flaxProjectEditedPaths", untitledTexts = "flaxProjectUntitledTexts"
        static let untitledAutosaves = "flaxProjectUntitledAutosaves"
        static let sidebarCollapsed = "flaxSidebarCollapsed", sidebarWidth = "flaxSidebarWidth", sidebarMode = "flaxSidebarMode"
    }

    func window(_ window: NSWindow, willEncodeRestorableState state: NSCoder) {
        state.encode(rootURL.path as NSString, forKey: RestorationKey.root)
        var selections = pendingSelections
        for id in tabDocuments.keys {
            if let location = selection(of: id) { selections[id] = location }
        }
        if let data = TabSession(list: tabs, root: rootURL.path, selections: selections).encoded() {
            state.encode(data as NSData, forKey: RestorationKey.session)
        }
        // 自动保存写不进文件的文本（编码无法表示）放在这里，下次打开时还原
        let prefix = rootURL.path + "/"
        var texts: [String: String] = [:]
        for (id, document) in tabDocuments where id.hasPrefix(prefix) {
            if let text = document.unencodableText { texts[String(id.dropFirst(prefix.count))] = text }
        }
        if !texts.isEmpty { state.encode(texts as NSDictionary, forKey: RestorationKey.unsavedTexts) }
        // 有改动的标签（退出时已原地自动保存）：下次打开仍显示修改标记，和独立窗口一致
        let edited = tabDocuments.filter { $0.key.hasPrefix(prefix) && $0.value.isDocumentEdited }.map { String($0.key.dropFirst(prefix.count)) }
        if !edited.isEmpty { state.encode(edited as NSArray, forKey: RestorationKey.editedPaths) }
        // 未命名标签没有文件可存：文本放进恢复数据（⌘Q 不询问，下次打开还原）
        let untitled = tabs.tabs.compactMap { tabDocuments[$0.id] }.filter { $0.fileURL == nil && !$0.textStorage.string.isEmpty }
        if !untitled.isEmpty {
            state.encode(untitled.map(\.textStorage.string) as NSArray, forKey: RestorationKey.untitledTexts)
            // 崩溃时系统还会按自动保存副本重新打开它们：记下位置，恢复时认领，不再另开窗口
            let autosaves = untitled.map { $0.autosavedContentsFileURL?.standardizedFileURL.path ?? "" }
            state.encode(autosaves as NSArray, forKey: RestorationKey.untitledAutosaves)
        }
        state.encode(sidebarItem.isCollapsed, forKey: RestorationKey.sidebarCollapsed)
        state.encode(Double(sidebar.view.frame.width), forKey: RestorationKey.sidebarWidth)
        state.encode(sidebar.mode, forKey: RestorationKey.sidebarMode)
    }

    static func restoreWindow(withIdentifier identifier: NSUserInterfaceItemIdentifier, state: NSCoder,
                              completionHandler: @escaping (NSWindow?, Error?) -> Void) {
        guard let path = state.decodeObject(of: NSString.self, forKey: RestorationKey.root) as String?,
              FileManager.default.fileExists(atPath: path) else {
            return completionHandler(nil, CocoaError(.fileNoSuchFile))
        }
        let root = ProjectFiles.canonicalURL(URL(fileURLWithPath: path))
        if let existing = all.first(where: { $0.rootURL.path == root.path }) {
            return completionHandler(existing.window, nil)
        }
        let controller = ProjectWindowController(root: root)
        all.append(controller)
        let session = (state.decodeObject(of: NSData.self, forKey: RestorationKey.session) as Data?).flatMap(TabSession.decode)
        let texts = state.decodeObject(of: [NSDictionary.self, NSString.self], forKey: RestorationKey.unsavedTexts) as? [String: String] ?? [:]
        let edited = state.decodeObject(of: [NSArray.self, NSString.self], forKey: RestorationKey.editedPaths) as? [String] ?? []
        let untitled = state.decodeObject(of: [NSArray.self, NSString.self], forKey: RestorationKey.untitledTexts) as? [String] ?? []
        let autosaves = state.decodeObject(of: [NSArray.self, NSString.self], forKey: RestorationKey.untitledAutosaves) as? [String] ?? []
        if state.decodeBool(forKey: RestorationKey.sidebarCollapsed) {
            controller.sidebarItem.isCollapsed = true
        } else if state.containsValue(forKey: RestorationKey.sidebarWidth) {
            let width = state.decodeDouble(forKey: RestorationKey.sidebarWidth)
            if width >= 160 { controller.splitViewController.splitView.setPosition(width, ofDividerAt: 0) }
        }
        if state.containsValue(forKey: RestorationKey.sidebarMode) {
            controller.sidebar.mode = state.decodeInteger(forKey: RestorationKey.sidebarMode)
        }
        controller.restoreSession(session, unsavedTexts: texts, editedPaths: Set(edited), untitledTexts: untitled,
                                  untitledAutosavePaths: autosaves)
        NSDocumentController.shared.noteNewRecentDocumentURL(root)
        completionHandler(controller.window, nil)
    }

    // MARK: 文件夹搜索

    /// 有未保存改动的已打开文件：相对路径 → 编辑器中的文本（搜索时代替磁盘内容）
    func unsavedTexts() -> [String: String] {
        let prefix = rootURL.path + "/"
        var result: [String: String] = [:]
        // 已打开的都用编辑器里的文本：刚替换完时「已修改」标记要到这一轮事件结束才更新，不能靠它判断
        for (id, document) in tabDocuments where id.hasPrefix(prefix) {
            result[String(id.dropFirst(prefix.count))] = document.textStorage.mutableString.copy() as? String
        }
        return result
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

    func filesDidChange(directories: [String], needsRescan: Bool) {
        fileListCache = nil
        fileListGeneration += 1
        sidebar.fileTree.refresh(directories: directories, needsRescan: needsRescan)
    }

    /// 项目全部文件（相对路径），后台扫描并缓存
    func fileList(_ completion: @escaping ([String]) -> Void) {
        if let fileListCache { return completion(fileListCache) }
        fileListCallbacks.append(completion)
        guard !isScanningFiles else { return }
        isScanningFiles = true
        let root = rootURL
        let generation = fileListGeneration
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let files = ProjectFiles.allFiles(in: root)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isScanningFiles = false
                // 扫描期间文件又变了：这份结果可能已过时，只交给等着的调用方，不缓存
                if generation == self.fileListGeneration { self.fileListCache = files }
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
        switch menuItem.action {
        case #selector(toggleProjectSidebar(_:)):
            menuItem.title = sidebarItem.isCollapsed ? String(localized: "Show Sidebar") : String(localized: "Hide Sidebar")
        case #selector(closeTabOrWindow(_:)):
            menuItem.title = tabs.current == nil ? String(localized: "Close") : String(localized: "Close Tab")
        case #selector(reopenClosedTab(_:)):
            return !tabs.closed.isEmpty
        case #selector(selectNextTab(_:)), #selector(selectPreviousTab(_:)), #selector(selectRecentTab(_:)):
            return tabs.tabs.count > 1
        case #selector(selectTabByNumber(_:)):
            return tabs.tab(number: menuItem.tag) != nil
        default:
            break
        }
        return true
    }

    // MARK: 关闭窗口

    private var confirmedDiscardingUntitled = false
    private var savingDrafts = false
    /// 草稿已经存过一轮：再关窗口时剩下的（存不了的）照常询问
    private var triedDrafts = false

    /// 依次把文档存成草稿（每份存完再存下一份，文件名不会撞）
    private func saveDrafts(_ documents: [Document], completion: @escaping () -> Void) {
        guard let first = documents.first else { return completion() }
        DraftStore.save(first) { [weak self] _ in
            DispatchQueue.main.async { self?.saveDrafts(Array(documents.dropFirst()), completion: completion) }
        }
    }

    /// 关窗口时其他未命名标签的改动会丢：先确认（当前标签的文档由 AppKit 照常询问；⌘Q 退出不走这里）
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        // 其他标签里有当前编码存不了的改动：关窗时的自动保存写不进去，逐个切过去询问
        if let document = tabDocuments.values.first(where: { $0 !== currentDocument && $0.fileURL != nil && $0.unencodableText != nil }),
           let id = tabID(of: document) {
            tabs.select(id)
            displayCurrent()
            document.canClose { [weak sender] shouldClose in
                if shouldClose { sender?.performClose(nil) }
            }
            return false
        }
        let unsaved = tabDocuments.values.filter {
            $0 !== currentDocument && $0.fileURL == nil && $0.isDocumentEdited && !$0.textStorage.string.isEmpty
        }
        guard !unsaved.isEmpty, !confirmedDiscardingUntitled else { return true }
        // 先存进 iCloud Drive 草稿，存不了的再询问
        let drafts = unsaved.filter(DraftStore.canSave)
        if !savingDrafts, !triedDrafts, !drafts.isEmpty {
            savingDrafts = true
            saveDrafts(drafts) { [weak self] in
                self?.savingDrafts = false
                self?.triedDrafts = true
                sender.performClose(nil)
                self?.triedDrafts = false
            }
            return false
        }
        guard !savingDrafts else { return false }
        let alert = NSAlert()
        alert.messageText = String(localized: "This window has untitled tabs with unsaved changes")
        alert.informativeText = String(localized: "If you close the window, their changes will be lost.")
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.addButton(withTitle: String(localized: "Close Without Saving"))
        alert.buttons[1].hasDestructiveAction = true
        alert.beginSheetModal(for: sender) { [weak self] response in
            guard response == .alertSecondButtonReturn else { return }
            unsaved.forEach { ClosedDocumentStack.shared.recordDiscarded($0.textStorage.string) }
            self?.confirmedDiscardingUntitled = true
            sender.performClose(nil)
            self?.confirmedDiscardingUntitled = false
        }
        return false
    }

    func windowWillClose(_ notification: Notification) {
        saveSession()
        // 窗口没了，它关闭栈里的未命名文本和当前没保存的未命名文档交给全局的关闭栈，⇧⌘T 仍能找回
        for id in tabs.closed { discardedTexts[id].map { ClosedDocumentStack.shared.recordDiscarded($0) } }
        if let current = currentDocument, current.fileURL == nil {
            ClosedDocumentStack.shared.recordDiscarded(current.textStorage.string, location: existingEditor(for: current)?.textView.selectedRange().location ?? 0)
        }
        isRestoring = true  // 之后的变化不再写会话
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let flagsMonitor { NSEvent.removeMonitor(flagsMonitor) }
        keyMonitor = nil
        flagsMonitor = nil
        NotificationCenter.default.removeObserver(self)
        watcher?.stop()
        watcher = nil
        quickOpenPanel.close()
        sidebar.search.cancel()

        // 当前文档由 AppKit 随窗口关闭；其余标签的文档在这里保存并关闭
        for document in tabDocuments.values where document !== currentDocument {
            document.removeWindowController(self)
            guard document.windowControllers.isEmpty else { continue }
            if document.isDocumentEdited, document.fileURL != nil {
                document.autosave(withImplicitCancellability: false) { _ in document.close() }
            } else {
                document.close()
            }
        }
        tabDocuments = [:]
        editors = [:]
        sidebar.outline.editor = nil
        DispatchQueue.main.async { Self.all.removeAll { $0 === self } }
    }
}

/// 右侧编辑区：顶部标签栏 + 当前文档的编辑器（可分屏），没有文档时显示提示
final class EditorContainerViewController: NSViewController {
    let tabBar = TabBarView()
    let split = SplitEditorViewController()
    private let content = EditorBackgroundView()
    private let placeholder = NSTextField(labelWithString: "")

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        updatePlaceholder()
        NotificationCenter.default.addObserver(self, selector: #selector(updatePlaceholder), name: .shortcutsDidChange, object: nil)
        placeholder.font = .systemFont(ofSize: 13)
        placeholder.textColor = ChromeColors.current.tertiaryText
        content.onChange = { [weak self] in self?.placeholder.textColor = ChromeColors.current.tertiaryText }
        addChild(split)
        split.view.isHidden = true
        for subview in [tabBar, content, placeholder, split.view] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
        }
        root.addSubview(tabBar)
        root.addSubview(content)
        content.addSubview(placeholder)
        content.addSubview(split.view)
        NSLayoutConstraint.activate([
            tabBar.topAnchor.constraint(equalTo: root.topAnchor),
            tabBar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            tabBar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            tabBar.heightAnchor.constraint(equalToConstant: TabBarView.height),
            content.topAnchor.constraint(equalTo: tabBar.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            placeholder.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            placeholder.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            split.view.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            split.view.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            split.view.topAnchor.constraint(equalTo: content.topAnchor),
            split.view.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
        view = root
    }

    func show(_ editor: EditorViewController) {
        split.setPrimary(editor)
        split.view.isHidden = false
        placeholder.isHidden = true
    }

    /// 「⇧⌘O 快速打开」，跟随自定义快捷键
    @objc private func updatePlaceholder() {
        let id = NSStringFromSelector(#selector(ProjectWindowController.quickOpen(_:)))
        if let shortcut = ShortcutManager.shared.shortcut(for: id) {
            placeholder.stringValue = String(localized: "\(shortcut.display) Quick Open")
        } else {
            placeholder.stringValue = String(localized: "Quick Open…")
        }
    }

    func showPlaceholder() {
        split.unsplit()
        split.setPrimary(nil)
        split.view.isHidden = true
        placeholder.isHidden = false
    }
}

/// 没有打开文档时的编辑区底色：与编辑区一致
private final class EditorBackgroundView: ChromeView {
    var onChange: (() -> Void)?

    override func chromeDidChange() {
        super.chromeDidChange()
        onChange?()
    }

    override func draw(_ dirtyRect: NSRect) {
        let chrome = ChromeColors.current
        guard !chrome.isSystem else { return }
        chrome.activeTab.setFill()
        // macOS 14 起视图默认不裁剪，dirtyRect 可能越界盖住上面的标签栏
        dirtyRect.intersection(bounds).fill()
    }
}
