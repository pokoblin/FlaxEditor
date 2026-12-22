import AppKit
import EditorCore

/// 文件树节点；children 为 nil 表示尚未加载（懒加载）
final class FileNode {
    let url: URL
    let name: String
    let isDirectory: Bool
    /// 正在新建、还没有写到磁盘的行
    let isDraft: Bool
    weak var parent: FileNode?
    var children: [FileNode]?

    init(url: URL, name: String, isDirectory: Bool, isDraft: Bool = false, parent: FileNode?) {
        self.isDraft = isDraft
        self.url = url
        self.name = name
        self.isDirectory = isDirectory
        self.parent = parent
    }

    var path: String { url.path }
}

/// 侧栏文件树
final class FileTreeViewController: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate, NSMenuDelegate {
    /// 单击或键盘浏览选中文件（以预览标签打开）
    var onOpenFile: ((URL) -> Void)?
    /// 双击文件（固定标签）
    var onPinFile: ((URL) -> Void)?
    /// 右键「与当前文件对比」
    var onCompareFile: ((URL) -> Void)?
    var onOpenInSplit: ((URL) -> Void)?
    /// 改名（打开着的文档要跟到新位置）、移到废纸篓（要先关掉打开着的文档），由项目窗口处理
    var onMoveFile: ((_ old: URL, _ new: URL) throws -> Void)?
    var onTrashFile: ((URL) -> Void)?

    /// 正在行内输入名称（新建或改名），见 FileTreeViewController+Editing
    var nameEdit: NameEdit?
    /// 输入名称期间磁盘有变化：等输完再刷新，免得正在编辑的行被重建
    var deferredRefresh: (directories: Set<String>, needsRescan: Bool)?

    let root: FileNode
    /// 已加载子项的目录：路径 → 节点（文件变化时按路径定位）
    private var loadedDirectories: [String: FileNode] = [:]
    let outlineView = FileOutlineView()
    private var isRevealing = false
    /// Git 状态：绝对路径 → 状态（文件和汇总后的目录）；未跟踪的目录里的东西都算未跟踪
    private var gitStatus: [String: GitFileStatus] = [:]
    private var untrackedDirectories: [String] = []
    private var gitWork: DispatchWorkItem?
    private let gitGeneration = AtomicCounter()
    /// 上次按哪个开关状态处理的（设置变了才重取）
    private var gitStatusEnabled = false

    private static let folderImage = symbol("folder")
    private static let fileImage = symbol("doc")

    init(rootURL: URL) {
        root = FileNode(url: rootURL, name: rootURL.lastPathComponent, isDirectory: true, parent: nil)
        super.init(nibName: nil, bundle: nil)
        loadChildren(of: root)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        let column = NSTableColumn(identifier: .init("name"))
        column.resizingMask = .autoresizingMask
        outlineView.addTableColumn(column)
        outlineView.outlineTableColumn = column
        outlineView.headerView = nil
        outlineView.style = .sourceList
        outlineView.rowSizeStyle = .custom
        outlineView.rowHeight = 20
        outlineView.indentationPerLevel = 12
        outlineView.intercellSpacing = NSSize(width: 0, height: 0)
        outlineView.backgroundColor = .clear
        outlineView.dataSource = self
        outlineView.delegate = self
        outlineView.target = self
        outlineView.action = #selector(rowClicked(_:))
        outlineView.doubleAction = #selector(rowDoubleClicked(_:))
        outlineView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle

        outlineView.onRename = { [weak self] in self?.renameSelected() }
        outlineView.onTrash = { [weak self] in self?.trashSelected() }

        let menu = NSMenu()
        menu.delegate = self
        outlineView.menu = menu

        NotificationCenter.default.addObserver(self, selector: #selector(settingsDidChange(_:)), name: .editorSettingsDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(applicationDidBecomeActive(_:)),
                                               name: NSApplication.didBecomeActiveNotification, object: nil)
        scheduleGitStatus(delay: 0)

        let scrollView = NSScrollView()
        scrollView.documentView = outlineView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        view = scrollView
    }

    // MARK: 加载

    func loadChildren(of node: FileNode) {
        let entries = ProjectFiles.contents(of: node.url)
        let existing = Dictionary((node.children ?? []).map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        var children = entries.map { entry -> FileNode in
            if let old = existing[entry.name], old.isDirectory == entry.isDirectory { return old }
            return FileNode(url: entry.url, name: entry.name, isDirectory: entry.isDirectory, parent: node)
        }
        if let draft = nameEdit?.node, draft.isDraft, draft.parent === node { children.insert(draft, at: 0) }
        let kept = Set(children.map { ObjectIdentifier($0) })
        for old in node.children ?? [] where !kept.contains(ObjectIdentifier(old)) { forget(old) }
        node.children = children
        loadedDirectories[node.path] = node
    }

    private func forget(_ node: FileNode) {
        loadedDirectories[node.path] = nil
        node.children?.forEach(forget)
    }

    func item(for node: FileNode) -> Any? { node === root ? nil : node }

    // MARK: 文件变化

    func refresh(directories: [String], needsRescan: Bool) {
        scheduleGitStatus(delay: 0.5)
        if nameEdit != nil {
            let pending = deferredRefresh ?? ([], false)
            deferredRefresh = (pending.directories.union(directories), pending.needsRescan || needsRescan)
            return
        }
        let selected = selectedNode?.path
        let expanded = expandedPaths()

        let targets: [FileNode] = needsRescan
            ? Array(loadedDirectories.values)
            : Set(directories).compactMap { loadedDirectories[$0] }
        guard !targets.isEmpty else { return }
        // 先处理浅层目录，避免已被移除的深层节点被重复刷新
        for node in targets.sorted(by: { $0.path.count < $1.path.count }) where loadedDirectories[node.path] === node {
            loadChildren(of: node)
            outlineView.reloadItem(item(for: node), reloadChildren: true)
        }

        restoreExpanded(expanded)
        if let selected, let node = findLoadedNode(path: selected) {
            select(node)
        }
    }

    func expandedPaths() -> Set<String> {
        var result = Set<String>()
        for row in 0..<outlineView.numberOfRows {
            if let node = outlineView.item(atRow: row) as? FileNode, outlineView.isItemExpanded(node) {
                result.insert(node.path)
            }
        }
        return result
    }

    func restoreExpanded(_ paths: Set<String>) {
        for path in paths.sorted(by: { $0.count < $1.count }) {
            if let node = findLoadedNode(path: path), !outlineView.isItemExpanded(node) {
                outlineView.expandItem(node)
            }
        }
    }

    /// 在已加载的节点中按路径查找
    func findLoadedNode(path: String) -> FileNode? {
        let parentPath = (path as NSString).deletingLastPathComponent
        return loadedDirectories[parentPath]?.children?.first { $0.path == path }
    }

    // MARK: 定位当前文件

    func reveal(_ url: URL) {
        let path = ProjectFiles.canonicalURL(url).path
        guard ProjectFiles.path(path, isInside: root.path), path != root.path else { return }
        let components = String(path.dropFirst(root.path.count + 1)).split(separator: "/").map(String.init)

        var node = root
        for (index, name) in components.enumerated() {
            if node.children == nil { loadChildren(of: node) }
            guard let next = node.children?.first(where: { $0.name == name }) else { return }
            if index < components.count - 1 {
                if next.children == nil { loadChildren(of: next) }
                outlineView.expandItem(next)
            }
            node = next
        }
        select(node)
    }

    func select(_ node: FileNode) {
        let row = outlineView.row(forItem: node)
        guard row >= 0 else { return }
        isRevealing = true
        outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        outlineView.scrollRowToVisible(row)
        isRevealing = false
    }

    var selectedNode: FileNode? {
        outlineView.item(atRow: outlineView.selectedRow) as? FileNode
    }

    // MARK: 点击

    @objc private func rowClicked(_ sender: Any?) {
        guard let node = outlineView.item(atRow: outlineView.clickedRow) as? FileNode, node.isDirectory else { return }
        if outlineView.isItemExpanded(node) {
            outlineView.collapseItem(node)
        } else {
            outlineView.expandItem(node)
        }
    }

    @objc private func rowDoubleClicked(_ sender: Any?) {
        guard let node = outlineView.item(atRow: outlineView.clickedRow) as? FileNode, !node.isDirectory else { return }
        onPinFile?(node.url)
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !isRevealing, let node = selectedNode, !node.isDirectory else { return }
        onOpenFile?(node.url)
    }

    // MARK: 右键菜单

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(withTitle: String(localized: "New File"), action: #selector(newFile(_:)), keyEquivalent: "").target = self
        menu.addItem(withTitle: String(localized: "New Folder"), action: #selector(newFolder(_:)), keyEquivalent: "").target = self
        guard outlineView.clickedRow >= 0 else { return }
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Rename"), action: #selector(renameClicked(_:)), keyEquivalent: "").target = self
        menu.addItem(withTitle: String(localized: "Move to Trash"), action: #selector(trashClicked(_:)), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Show in Finder"), action: #selector(revealInFinder(_:)), keyEquivalent: "").target = self
        menu.addItem(withTitle: String(localized: "Copy Path"), action: #selector(copyPath(_:)), keyEquivalent: "").target = self
        if let node = clickedNode, !node.isDirectory, onOpenInSplit != nil {
            menu.addItem(.separator())
            menu.addItem(withTitle: String(localized: "Open in Split"), action: #selector(openInSplit(_:)), keyEquivalent: "").target = self
        }
        if let node = clickedNode, !node.isDirectory, onCompareFile != nil {
            menu.addItem(.separator())
            menu.addItem(withTitle: String(localized: "Compare with Current File"), action: #selector(compareWithCurrent(_:)), keyEquivalent: "").target = self
        }
    }

    @objc private func openInSplit(_ sender: Any?) {
        guard let node = clickedNode else { return }
        onOpenInSplit?(node.url)
    }

    @objc private func compareWithCurrent(_ sender: Any?) {
        guard let node = clickedNode else { return }
        onCompareFile?(node.url)
    }

    var clickedNode: FileNode? {
        outlineView.item(atRow: outlineView.clickedRow) as? FileNode
    }

    @objc private func revealInFinder(_ sender: Any?) {
        guard let node = clickedNode else { return }
        NSWorkspace.shared.activateFileViewerSelecting([node.url])
    }

    @objc private func copyPath(_ sender: Any?) {
        guard let node = clickedNode else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(node.path, forType: .string)
    }

    // MARK: 数据源

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        let node = (item as? FileNode) ?? root
        if node.children == nil { loadChildren(of: node) }
        return node.children?.count ?? 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        let node = (item as? FileNode) ?? root
        if node.children == nil { loadChildren(of: node) }
        return node.children![index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as? FileNode)?.isDirectory ?? false
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? FileNode else { return nil }
        let identifier = NSUserInterfaceItemIdentifier("FileCell")
        let cell = outlineView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView ?? makeCell(identifier)
        cell.textField?.stringValue = node.name
        cell.textField?.isEditable = false
        cell.textField?.drawsBackground = false
        cell.imageView?.image = node.isDirectory ? Self.folderImage : Self.fileImage
        let chrome = ChromeColors.current
        cell.imageView?.contentTintColor = node.isDirectory ? chrome.accent : chrome.secondaryText
        let status = gitStatus(of: node)
        cell.textField?.textColor = gitColor(status) ?? chrome.text
        cell.toolTip = status.map {
            switch $0 {
            case .modified: return String(localized: "Modified")
            case .added: return String(localized: "Added")
            case .untracked: return String(localized: "Untracked")
            case .conflicted: return String(localized: "Conflicted")
            }
        }
        return cell
    }

    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? {
        ChromeTableRowView()
    }

    // MARK: Git 状态

    @objc private func applicationDidBecomeActive(_ notification: Notification) {
        scheduleGitStatus(delay: 0)
    }

    /// 后台跑 git status，结果按路径存好再刷新可见行；设置关着时清空
    private func scheduleGitStatus(delay: TimeInterval) {
        gitWork?.cancel()
        gitStatusEnabled = EditorSettings.shared.showsGitStatus
        guard gitStatusEnabled, GitRepository.executable != nil else {
            gitGeneration.increment()
            if !gitStatus.isEmpty || !untrackedDirectories.isEmpty {
                gitStatus = [:]
                untrackedDirectories = []
                reloadVisibleRows()
            }
            return
        }
        let item = DispatchWorkItem { [weak self] in self?.loadGitStatus() }
        gitWork = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func loadGitStatus() {
        gitGeneration.increment()
        let current = gitGeneration.value
        let counter = gitGeneration
        let rootURL = root.url
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var statuses: [String: GitFileStatus] = [:]
            var untracked: [String] = []
            if let (repo, files) = GitRepository.status(of: rootURL) {
                let base = ProjectFiles.canonicalURL(repo).path
                func absolute(_ relative: String) -> String { base + "/" + relative }
                for (path, status) in files {
                    if path.hasSuffix("/") {
                        untracked.append(absolute(String(path.dropLast())))
                        statuses[absolute(String(path.dropLast()))] = status
                    } else {
                        statuses[absolute(path)] = status
                    }
                }
                for (path, status) in GitStatusParser.directories(of: files) {
                    statuses[absolute(path)] = statuses[absolute(path)] ?? status
                }
            }
            DispatchQueue.main.async {
                guard let self, counter.value == current else { return }
                guard statuses != self.gitStatus || untracked != self.untrackedDirectories else { return }
                self.gitStatus = statuses
                self.untrackedDirectories = untracked
                self.reloadVisibleRows()
            }
        }
    }

    private func gitStatus(of node: FileNode) -> GitFileStatus? {
        if let status = gitStatus[node.path] { return status }
        for directory in untrackedDirectories where node.path.hasPrefix(directory + "/") { return .untracked }
        return nil
    }

    private func gitColor(_ status: GitFileStatus?) -> NSColor? {
        let theme = EditorSettings.shared.theme
        switch status {
        case .modified: return theme.gitModified
        case .added, .untracked: return theme.gitAdded
        case .conflicted: return theme.gitDeleted
        case nil: return nil
        }
    }

    func reloadVisibleRows() {
        guard isViewLoaded, nameEdit == nil, outlineView.numberOfRows > 0 else { return }
        outlineView.reloadData(forRowIndexes: IndexSet(integersIn: 0..<outlineView.numberOfRows), columnIndexes: [0])
    }

    /// 换主题：重新配置可见行的颜色（不动展开状态）
    @objc private func settingsDidChange(_ notification: Notification) {
        if EditorSettings.shared.showsGitStatus != gitStatusEnabled { scheduleGitStatus(delay: 0) }
        guard outlineView.numberOfRows > 0, nameEdit == nil else { return }
        outlineView.reloadData(forRowIndexes: IndexSet(integersIn: 0..<outlineView.numberOfRows), columnIndexes: [0])
        outlineView.enumerateAvailableRowViews { rowView, _ in rowView.needsDisplay = true }
    }

    private func makeCell(_ identifier: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = identifier
        let image = NSImageView()
        let text = NSTextField(labelWithString: "")
        text.font = .systemFont(ofSize: 12)
        text.lineBreakMode = .byTruncatingMiddle
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for view in [image, text] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(view)
        }
        NSLayoutConstraint.activate([
            image.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
            image.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            image.widthAnchor.constraint(equalToConstant: 16),
            text.leadingAnchor.constraint(equalTo: image.trailingAnchor, constant: 4),
            text.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            text.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        cell.imageView = image
        cell.textField = text
        return cell
    }

    private static func symbol(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .regular))
    }
}
