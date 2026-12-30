import AppKit
import EditorCore

/// 文件夹内搜索替换：查找 / 替换输入框 + 正则、大小写、全词开关 + 按文件分组的结果
final class ProjectSearchViewController: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate, NSSearchFieldDelegate {
    final class FileResult {
        let url: URL
        let relativePath: String
        var matches: [MatchItem] = []
        init(url: URL, relativePath: String) {
            self.url = url
            self.relativePath = relativePath
        }
    }

    final class MatchItem {
        unowned let file: FileResult
        let match: LineMatch
        init(file: FileResult, match: LineMatch) {
            self.file = file
            self.match = match
        }
    }

    /// 可跨线程读取的取消标记
    nonisolated private final class Job: @unchecked Sendable {
        private let lock = NSLock()
        private var cancelled = false
        var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
        func cancel() { lock.lock(); cancelled = true; lock.unlock() }
    }

    nonisolated static let maxResults = 2000

    weak var project: ProjectWindowController?

    private static let showsReplaceKey = "projectSearchShowsReplace"

    private let disclosureButton = NSButton()
    private let searchField = InlineSearchField()
    private let regexButton = InlineToggle(".*", tip: String(localized: "Regular Expression"))
    private let caseButton = InlineToggle("Aa", tip: String(localized: "Case Sensitive"))
    private let wordButton = InlineToggle("\\b", tip: String(localized: "Whole Words"))
    private let replaceField = InsetTextField()
    private let replaceAllButton = NSButton()
    private let filterField = InsetTextField()
    private let statusLabel = NSTextField(labelWithString: "")
    private let expandButton = NSButton()
    private let clearButton = NSButton()
    private let outlineView = NSOutlineView()

    private var results: [FileResult] = []
    private var job: Job?
    private var totalMatches = 0
    /// 当前结果对应的搜索条件（替换时用同一个正则和文件过滤）
    private var currentRegex: NSRegularExpression?
    private var currentOptions = FindOptions()
    private var currentFilter = PathFilter("")
    private var reachedLimit = false
    /// 替换完成后的提示，显示到下一次手动搜索
    private var notice: String?
    /// 用户从结果中移除的文件（相对路径）和命中，替换时跳过
    private var dismissedFiles: Set<String> = []
    /// 正在后台替换磁盘上的文件（job 此时是替换任务）
    private var isReplacing = false
    private var dismissedMatches: [String: Set<NSRange>] = [:]

    private var showsReplace: Bool {
        get { UserDefaults.standard.object(forKey: Self.showsReplaceKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.showsReplaceKey) }
    }

    /// 替换框有内容且可见时，结果里预览替换后的文字
    private var previewTemplate: ReplacementTemplate? {
        guard showsReplace, !replaceField.stringValue.isEmpty, currentRegex != nil else { return nil }
        return TextSearch.template(for: replaceField.stringValue, options: currentOptions)
    }

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 220, height: 500))

        disclosureButton.bezelStyle = .disclosure
        disclosureButton.setButtonType(.pushOnPushOff)
        disclosureButton.title = ""
        disclosureButton.toolTip = String(localized: "Toggle Replace")
        disclosureButton.target = self
        disclosureButton.action = #selector(toggleReplace(_:))
        disclosureButton.state = showsReplace ? .on : .off

        searchField.placeholderString = String(localized: "Find in Folder")
        searchField.font = .systemFont(ofSize: 12)
        searchField.sendsWholeSearchString = true
        searchField.target = self
        searchField.action = #selector(runSearch)
        searchField.delegate = self
        searchField.setAccessories([caseButton, wordButton, regexButton])
        for button in [regexButton, caseButton, wordButton] {
            button.target = self
            button.action = #selector(optionToggled(_:))
        }

        replaceField.placeholderString = String(localized: "Replace")
        replaceField.font = .systemFont(ofSize: 12)
        replaceField.delegate = self
        replaceField.target = self
        replaceField.action = #selector(replaceAll(_:))
        replaceAllButton.image = NSImage(systemSymbolName: "arrow.2.squarepath", accessibilityDescription: String(localized: "Replace All"))
        replaceAllButton.isBordered = false
        replaceAllButton.toolTip = String(localized: "Replace All")
        replaceAllButton.target = self
        replaceAllButton.action = #selector(replaceAll(_:))
        replaceAllButton.isEnabled = false
        replaceField.setAccessories([replaceAllButton])

        filterField.placeholderString = String(localized: "Files to Include")
        filterField.toolTip = String(localized: "Comma-separated patterns such as *.swift or Sources/**. Start a pattern with ! to exclude, as in !Tests.")
        filterField.font = .systemFont(ofSize: 11)
        filterField.controlSize = .small
        filterField.leadingImage = NSImage(systemSymbolName: "line.3.horizontal.decrease", accessibilityDescription: nil)
        filterField.target = self
        filterField.action = #selector(runSearch)

        let fields = NSStackView(views: [searchField, replaceField, filterField])
        fields.orientation = .vertical
        fields.alignment = .width
        fields.spacing = 5
        replaceField.isHidden = !showsReplace

        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for (button, symbol, tip, action) in [
            (expandButton, "rectangle.compress.vertical", String(localized: "Expand / Collapse All"), #selector(toggleExpandAll(_:))),
            (clearButton, "xmark", String(localized: "Clear"), #selector(clearResults(_:))),
        ] {
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
            button.isBordered = false
            button.toolTip = tip
            button.target = self
            button.action = action
            button.isHidden = true
            button.setContentHuggingPriority(.required, for: .horizontal)
        }
        applyColors()
        NotificationCenter.default.addObserver(self, selector: #selector(settingsDidChange(_:)), name: .editorSettingsDidChange, object: nil)
        let status = NSStackView(views: [statusLabel, NSView(), expandButton, clearButton])
        status.orientation = .horizontal
        status.spacing = 6

        let column = NSTableColumn(identifier: .init("result"))
        column.resizingMask = .autoresizingMask
        outlineView.addTableColumn(column)
        outlineView.outlineTableColumn = column
        outlineView.headerView = nil
        outlineView.style = .sourceList
        outlineView.rowSizeStyle = .custom
        outlineView.rowHeight = 22
        outlineView.indentationPerLevel = 8
        outlineView.intercellSpacing = NSSize(width: 0, height: 0)
        outlineView.backgroundColor = .clear
        outlineView.dataSource = self
        outlineView.delegate = self
        outlineView.target = self
        outlineView.action = #selector(rowClicked(_:))
        outlineView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        outlineView.menu = makeContextMenu()

        let scrollView = NSScrollView()
        scrollView.documentView = outlineView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false

        for view in [disclosureButton, fields, status, scrollView] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
        }
        NSLayoutConstraint.activate([
            fields.topAnchor.constraint(equalTo: root.topAnchor),
            fields.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            fields.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -8),
            searchField.heightAnchor.constraint(equalToConstant: 24),
            replaceField.heightAnchor.constraint(equalToConstant: 24),
            disclosureButton.centerYAnchor.constraint(equalTo: searchField.centerYAnchor),
            disclosureButton.trailingAnchor.constraint(equalTo: fields.leadingAnchor, constant: -3),
            status.topAnchor.constraint(equalTo: fields.bottomAnchor, constant: 6),
            status.leadingAnchor.constraint(equalTo: fields.leadingAnchor, constant: 2),
            status.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -10),
            status.heightAnchor.constraint(equalToConstant: 18),
            scrollView.topAnchor.constraint(equalTo: status.bottomAnchor, constant: 4),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        view = root
    }

    private func applyColors() {
        let chrome = ChromeColors.current
        statusLabel.textColor = chrome.secondaryText
        for button in [expandButton, clearButton] { button.contentTintColor = chrome.secondaryText }
    }

    /// 换主题：重新配置可见行的颜色（不动展开状态）
    @objc private func settingsDidChange(_ notification: Notification) {
        applyColors()
        guard outlineView.numberOfRows > 0 else { return }
        outlineView.reloadData(forRowIndexes: IndexSet(integersIn: 0..<outlineView.numberOfRows), columnIndexes: [0])
        outlineView.enumerateAvailableRowViews { rowView, _ in rowView.needsDisplay = true }
    }

    @objc private func toggleReplace(_ sender: NSButton) {
        showsReplace = sender.state == .on
        replaceField.isHidden = !showsReplace
        if showsReplace { view.window?.makeFirstResponder(replaceField) }
        refreshPreview()
    }

    @objc private func optionToggled(_ sender: InlineToggle) {
        sender.refresh()
        runSearch()
    }

    func controlTextDidChange(_ notification: Notification) {
        if (notification.object as? NSTextField) === replaceField { refreshPreview() }
    }

    /// 替换文字变化后只重画结果行，展开状态和滚动位置不变
    private func refreshPreview() {
        guard outlineView.numberOfRows > 0 else { return }
        outlineView.reloadData(forRowIndexes: IndexSet(integersIn: 0..<outlineView.numberOfRows), columnIndexes: [0])
    }

    @objc private func toggleExpandAll(_ sender: Any?) {
        let anyExpanded = results.contains { outlineView.isItemExpanded($0) }
        for file in results {
            if anyExpanded { outlineView.collapseItem(file) } else { outlineView.expandItem(file) }
        }
    }

    @objc private func clearResults(_ sender: Any?) {
        // 替换进行中：✕ 只是停下替换（已改的文件保留），结果和查询不清
        if isReplacing { job?.cancel(); return }
        searchField.stringValue = ""
        runSearch()
        focusField()
    }

    func focusField() {
        view.window?.makeFirstResponder(searchField)
    }

    func setQuery(_ query: String) {
        searchField.stringValue = query
        runSearch()
    }

    func cancel() {
        job?.cancel()
        job = nil
        isReplacing = false
    }

    // MARK: 搜索

    @objc private func runSearch() {
        notice = nil
        search()
    }

    /// keepsDismissed：替换后重搜时保留用户移除的结果（查询或选项变了才清空）
    private func search(keepsDismissed: Bool = false) {
        cancel()
        results = []
        totalMatches = 0
        currentRegex = nil
        reachedLimit = false
        if !keepsDismissed {
            dismissedFiles = []
            dismissedMatches = [:]
        }
        replaceAllButton.isEnabled = false
        outlineView.reloadData()

        let query = searchField.stringValue
        expandButton.isHidden = true
        clearButton.isHidden = query.isEmpty
        guard !query.isEmpty, let project else {
            statusLabel.stringValue = ""
            return
        }
        let options = FindOptions(usesRegex: regexButton.state == .on, ignoresCase: caseButton.state == .off,
                                  wholeWord: wordButton.state == .on)
        let filter = PathFilter(filterField.stringValue)
        let regex: NSRegularExpression
        do {
            regex = try TextSearch.regex(pattern: query, options: options)
        } catch {
            statusLabel.stringValue = String(localized: "Invalid regular expression")
            return
        }

        currentRegex = regex
        currentOptions = options
        currentFilter = filter
        let job = Job()
        self.job = job
        statusLabel.stringValue = String(localized: "Searching…")
        let root = project.rootURL
        let unsaved = project.unsavedTexts()
        let prefersGB18030 = EditorSettings.shared.prefersGB18030
        project.fileList { [weak self] files in
            guard self?.job === job else { return }
            let files = filter.isEmpty ? files : files.filter(filter.accepts)
            DispatchQueue.global(qos: .userInitiated).async {
                Self.search(files: files, root: root, unsaved: unsaved, regex: regex, prefersGB18030: prefersGB18030, job: job) { batch in
                    guard let self, self.job === job else { return }
                    self.append(batch)
                } completion: { reachedLimit in
                    guard let self, self.job === job else { return }
                    self.job = nil
                    self.reachedLimit = reachedLimit
                    self.replaceAllButton.isEnabled = !self.results.isEmpty
                    self.updateStatus(finished: true, reachedLimit: reachedLimit)
                }
            }
        }
    }

    /// 后台逐文件搜索，每个有命中的文件回调一次（主线程）。
    /// unsaved：已打开且有未保存改动的文件，用编辑器里的文本代替磁盘内容
    nonisolated private static func search(files: [String], root: URL, unsaved: [String: String], regex: NSRegularExpression, prefersGB18030: Bool, job: Job,
                                           found: @escaping @MainActor ((URL, String, [LineMatch])) -> Void,
                                           completion: @escaping @MainActor (Bool) -> Void) {
        var total = 0
        for path in files {
            if job.isCancelled { return }
            if total >= maxResults { break }
            let url = root.appendingPathComponent(path)
            guard let text = unsaved[path] ?? ProjectSearch.readText(at: url, prefersGB18030: prefersGB18030) else { continue }
            let matches = ProjectSearch.matches(in: text, regex: regex, limit: maxResults - total)
            guard !matches.isEmpty else { continue }
            total += matches.count
            DispatchQueue.main.async { found((url, path, matches)) }
        }
        let reachedLimit = total >= maxResults
        DispatchQueue.main.async { completion(reachedLimit) }
    }

    private func append(_ batch: (URL, String, [LineMatch])) {
        guard !dismissedFiles.contains(batch.1) else { return }
        let dismissed = dismissedMatches[batch.1] ?? []
        let matches = batch.2.filter { !dismissed.contains($0.range) }
        guard !matches.isEmpty else { return }
        let file = FileResult(url: batch.0, relativePath: batch.1)
        file.matches = matches.map { MatchItem(file: file, match: $0) }
        results.append(file)
        totalMatches += file.matches.count
        outlineView.insertItems(at: IndexSet(integer: results.count - 1), inParent: nil, withAnimation: [])
        outlineView.expandItem(file)
        expandButton.isHidden = false
        updateStatus(finished: false, reachedLimit: false)
    }

    private func updateStatus(finished: Bool, reachedLimit: Bool) {
        if let notice {
            statusLabel.stringValue = notice
            return
        }
        if finished, results.isEmpty {
            statusLabel.stringValue = String(localized: "No results")
            return
        }
        var text = String(localized: "\(totalMatches) matches · \(results.count) files")
        if reachedLimit { text += String(localized: " (limit reached)") }
        if !finished { text += "…" }
        statusLabel.stringValue = text
    }

    // MARK: 替换

    /// 替换全部：搜索结果未截断时只处理列出的文件，否则重新扫描整个文件夹。跳过从结果中移除的项。
    @objc private func replaceAll(_ sender: Any?) {
        guard job == nil, let regex = currentRegex, project != nil, !results.isEmpty else { return }
        let template = TextSearch.template(for: replaceField.stringValue, options: currentOptions)
        let fileCount = reachedLimit ? nil : results.count
        confirmReplace(matches: reachedLimit ? nil : totalMatches, files: fileCount) { [weak self] in
            self?.performReplaceAll(regex: regex, template: template)
        }
    }

    private func performReplaceAll(regex: NSRegularExpression, template: ReplacementTemplate) {
        guard let project else { return }
        let listed = results.map(\.relativePath)
        let dismissedFiles = self.dismissedFiles
        let dismissedMatches = self.dismissedMatches
        let limitReached = reachedLimit
        let filter = currentFilter
        project.fileList { [weak self] files in
            let all = filter.isEmpty ? files : files.filter(filter.accepts)
            let paths = (limitReached ? all : listed).filter { !dismissedFiles.contains($0) }
            self?.replace(paths: paths, regex: regex, template: template) { path in
                (nil, dismissedMatches[path] ?? [])
            }
        }
    }

    /// 替换单个文件或单处命中
    private func replace(file: FileResult, only: Set<NSRange>?) {
        guard job == nil, let regex = currentRegex else { return }
        let template = TextSearch.template(for: replaceField.stringValue, options: currentOptions)
        let excluding = dismissedMatches[file.relativePath] ?? []
        replace(paths: [file.relativePath], regex: regex, template: template) { _ in (only, excluding) }
    }

    /// 逐个文件替换：已打开的文件在主线程改编辑器里的文本（每个文档一步撤销，不自动保存）；
    /// 其余文件在后台读写磁盘，状态栏显示进度，点 ✕ 可中途停止。完成后重新搜索。
    private func replace(paths: [String], regex: NSRegularExpression, template: ReplacementTemplate,
                         filter: (String) -> (only: Set<NSRange>?, excluding: Set<NSRange>)) {
        guard let project else { return }
        guard !EditorSettings.shared.isReadOnly else { return NSSound.beep() }
        let root = project.rootURL
        var replaced = 0, changedFiles = 0
        var applied: [String: [(range: NSRange, string: String)]] = [:]
        var diskItems: [(path: String, only: Set<NSRange>?, excluding: Set<NSRange>)] = []
        for path in paths {
            let url = root.appendingPathComponent(path)
            let (only, excluding) = filter(path)
            if let document = NSDocumentController.shared.document(for: url) as? Document {
                let items = Self.replacements(in: document.textStorage.string, regex: regex, template: template, only: only, excluding: excluding)
                applied[path] = items
                document.applyReplacements(items, actionName: String(localized: "Replace All"))
                replaced += items.count
                if !items.isEmpty { changedFiles += 1 }
            } else {
                diskItems.append((path, only, excluding))
            }
        }
        guard !diskItems.isEmpty else {
            return finishReplace(replaced: replaced, changedFiles: changedFiles, applied: applied, failures: [])
        }

        cancel()
        let job = Job()
        self.job = job
        isReplacing = true
        replaceAllButton.isEnabled = false
        let total = diskItems.count
        statusLabel.stringValue = String(localized: "Replacing… \(0) / \(total) files")
        let prefersGB18030 = EditorSettings.shared.prefersGB18030
        let work = diskItems
        let openResult = UncheckedSendable((replaced, changedFiles, applied))
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var diskReplaced = 0, diskChanged = 0
            var diskApplied: [String: [(range: NSRange, string: String)]] = [:]
            var failures: [String] = []
            var lastReport = Date.distantPast
            for (index, item) in work.enumerated() {
                if job.isCancelled { break }
                do {
                    let count = try ProjectSearch.replaceInFile(at: root.appendingPathComponent(item.path), prefersGB18030: prefersGB18030) { text in
                        let items = Self.replacements(in: text, regex: regex, template: template, only: item.only, excluding: item.excluding)
                        diskApplied[item.path] = items
                        return items
                    }
                    diskReplaced += count
                    if count > 0 { diskChanged += 1 }
                } catch {
                    failures.append(item.path)
                }
                // 进度最多每 0.1 秒报一次
                if Date().timeIntervalSince(lastReport) > 0.1 {
                    lastReport = Date()
                    let done = index + 1
                    DispatchQueue.main.async {
                        guard let self, self.job === job else { return }
                        self.statusLabel.stringValue = String(localized: "Replacing… \(done) / \(total) files")
                    }
                }
            }
            let result = UncheckedSendable((diskReplaced, diskChanged, diskApplied, failures))
            DispatchQueue.main.async {
                guard let self, self.job === job else { return }
                self.job = nil
                self.isReplacing = false
                let (diskReplaced, diskChanged, diskApplied, failures) = result.value
                let (replaced, changedFiles, applied) = openResult.value
                self.finishReplace(replaced: replaced + diskReplaced, changedFiles: changedFiles + diskChanged,
                                   applied: applied.merging(diskApplied) { $1 }, failures: failures)
            }
        }
    }

    /// 结果列表不列零宽匹配，替换也不碰它们，两边一致
    nonisolated private static func replacements(in text: String, regex: NSRegularExpression, template: ReplacementTemplate,
                                                 only: Set<NSRange>?, excluding: Set<NSRange>) -> [(range: NSRange, string: String)] {
        TextSearch.replacements(in: text, regex: regex, template: template, only: only, excluding: excluding)
            .filter { $0.range.length > 0 }
    }

    private func finishReplace(replaced: Int, changedFiles: Int, applied: [String: [(range: NSRange, string: String)]], failures: [String]) {
        notice = String(localized: "Replaced \(replaced) matches in \(changedFiles) files")
        // 被移除的命中在替换后位置会移动：按前面替换的长度差平移
        for (path, items) in applied where !items.isEmpty {
            guard let ranges = dismissedMatches[path] else { continue }
            dismissedMatches[path] = Set(ranges.map { range in
                let delta = items.filter { $0.range.location < range.location }
                    .reduce(0) { $0 + ($1.string as NSString).length - $1.range.length }
                return NSRange(location: range.location + delta, length: range.length)
            })
        }
        search(keepsDismissed: true)
        if !failures.isEmpty {
            let alert = NSAlert()
            alert.messageText = String(localized: "Some files couldn’t be changed")
            alert.informativeText = failures.prefix(20).joined(separator: "\n")
            if let window = view.window { alert.beginSheetModal(for: window) } else { alert.runModal() }
        }
    }

    private func confirmReplace(matches: Int?, files: Int?, then perform: @escaping () -> Void) {
        let alert = NSAlert()
        if let matches, let files {
            alert.messageText = String(localized: "Replace \(matches) matches in \(files) files?")
        } else {
            alert.messageText = String(localized: "Replace all matches in the folder?")
        }
        alert.informativeText = String(localized: "Files that aren’t open are saved directly and can’t be undone.")
        alert.addButton(withTitle: String(localized: "Replace All"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        guard let window = view.window else {
            if alert.runModal() == .alertFirstButtonReturn { perform() }
            return
        }
        alert.beginSheetModal(for: window) { response in
            if response == .alertFirstButtonReturn { perform() }
        }
    }

    // MARK: 右键菜单

    private func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: String(localized: "Replace"), action: #selector(replaceClicked(_:)), keyEquivalent: "").target = self
        menu.addItem(withTitle: String(localized: "Remove from Results"), action: #selector(dismissClicked(_:)), keyEquivalent: "").target = self
        return menu
    }

    @objc private func replaceClicked(_ sender: Any?) {
        replace(item: outlineView.item(atRow: outlineView.clickedRow))
    }

    @objc private func dismissClicked(_ sender: Any?) {
        dismiss(item: outlineView.item(atRow: outlineView.clickedRow))
    }

    private func replace(item: Any?) {
        if let match = item as? MatchItem {
            replace(file: match.file, only: [match.match.range])
        } else if let file = item as? FileResult {
            replace(file: file, only: nil)
        }
    }

    private func dismiss(item: Any?) {
        if let match = item as? MatchItem {
            let file = match.file
            guard let index = file.matches.firstIndex(where: { $0 === match }) else { return }
            if file.matches.count == 1 {
                removeFile(file)
            } else {
                dismissedMatches[file.relativePath, default: []].insert(match.match.range)
                file.matches.remove(at: index)
                totalMatches -= 1
                outlineView.removeItems(at: IndexSet(integer: index), inParent: file, withAnimation: [])
                outlineView.reloadItem(file)
            }
        } else if let file = item as? FileResult {
            removeFile(file)
        }
        updateStatus(finished: job == nil, reachedLimit: reachedLimit)
    }

    private func removeFile(_ file: FileResult) {
        guard let index = results.firstIndex(where: { $0 === file }) else { return }
        dismissedFiles.insert(file.relativePath)
        results.remove(at: index)
        totalMatches -= file.matches.count
        outlineView.removeItems(at: IndexSet(integer: index), inParent: nil, withAnimation: [])
        replaceAllButton.isEnabled = job == nil && !results.isEmpty
    }

    // MARK: 点击结果

    @objc private func rowClicked(_ sender: Any?) {
        let item = outlineView.item(atRow: outlineView.clickedRow)
        if let match = item as? MatchItem {
            project?.openFile(match.file.url, select: match.match.range, preview: true)
        } else if let file = item as? FileResult {
            project?.openFile(file.url, preview: true)
        }
    }

    // MARK: 数据源

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        if let file = item as? FileResult { return file.matches.count }
        return item == nil ? results.count : 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        if let file = item as? FileResult { return file.matches[index] }
        return results[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        item is FileResult
    }

    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? {
        ChromeTableRowView()
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("SearchResultCell")
        let cell = outlineView.makeView(withIdentifier: identifier, owner: self) as? ResultCellView ?? {
            let cell = ResultCellView()
            cell.identifier = identifier
            return cell
        }()
        cell.setHovered(false)
        for button in [cell.replaceButton, cell.removeButton] { button.contentTintColor = ChromeColors.current.secondaryText }
        if let file = item as? FileResult {
            cell.label.attributedStringValue = Self.fileTitle(file).truncating(.byTruncatingTail)
            cell.replaceButton.toolTip = String(localized: "Replace")
        } else if let match = item as? MatchItem {
            let preview = previewTemplate.flatMap { template in
                currentRegex.map { match.match.replacement(with: template, regex: $0) }
            }
            cell.label.attributedStringValue = Self.matchTitle(match.match, replacement: preview).truncating(.byTruncatingTail)
            cell.replaceButton.toolTip = String(localized: "Replace")
        }
        cell.showsReplace = showsReplace
        cell.onReplace = { [weak self] in self?.replace(item: item) }
        cell.onRemove = { [weak self] in self?.dismiss(item: item) }
        return cell
    }

    private static func fileTitle(_ file: FileResult) -> NSAttributedString {
        let chrome = ChromeColors.current
        let name = (file.relativePath as NSString).lastPathComponent
        let directory = (file.relativePath as NSString).deletingLastPathComponent
        let result = NSMutableAttributedString(string: name, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: chrome.text,
        ])
        let detail = (directory.isEmpty ? "" : "  " + directory) + "  \(file.matches.count)"
        result.append(NSAttributedString(string: detail, attributes: [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: chrome.secondaryText,
        ]))
        return result
    }

    /// replacement 不为 nil 时把命中显示为删除线，后面接上替换后的文字
    private static func matchTitle(_ match: LineMatch, replacement: String?) -> NSAttributedString {
        let chrome = ChromeColors.current
        let result = NSMutableAttributedString(string: "\(match.line + 1)  ", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
            .foregroundColor: chrome.tertiaryText,
        ])
        let snippet = NSMutableAttributedString(string: match.snippet, attributes: [
            .font: NSFont.systemFont(ofSize: 12), .foregroundColor: chrome.secondaryText,
        ])
        if NSMaxRange(match.snippetRange) <= snippet.length {
            if let replacement {
                snippet.addAttributes([
                    .foregroundColor: NSColor.systemRed,
                    .backgroundColor: NSColor.systemRed.withAlphaComponent(0.15),
                    .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                ], range: match.snippetRange)
                let inserted = replacement.replacingOccurrences(of: "\n", with: "↩")
                snippet.insert(NSAttributedString(string: inserted, attributes: [
                    .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                    .foregroundColor: NSColor.systemGreen,
                    .backgroundColor: NSColor.systemGreen.withAlphaComponent(0.15),
                ]), at: NSMaxRange(match.snippetRange))
            } else {
                snippet.addAttributes([
                    .font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: chrome.text,
                    .backgroundColor: NSColor.findHighlightColor.withAlphaComponent(0.35),
                ], range: match.snippetRange)
            }
        }
        result.append(snippet)
        return result
    }
}

/// 结果行：鼠标移入时在右侧显示“替换”和“移除”按钮
private final class ResultCellView: NSTableCellView {
    let label = NSTextField(labelWithString: "")
    let replaceButton = ResultCellView.iconButton("arrow.2.squarepath", tip: String(localized: "Replace"))
    let removeButton = ResultCellView.iconButton("xmark", tip: String(localized: "Remove from Results"))
    var onReplace: (() -> Void)?
    var onRemove: (() -> Void)?
    var showsReplace = true

    init() {
        super.init(frame: .zero)
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        replaceButton.target = self
        replaceButton.action = #selector(replaceClicked)
        removeButton.target = self
        removeButton.action = #selector(removeClicked)
        let stack = NSStackView(views: [label, replaceButton, removeButton])
        stack.orientation = .horizontal
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { setHovered(true) }
    override func mouseExited(with event: NSEvent) { setHovered(false) }

    func setHovered(_ hovered: Bool) {
        replaceButton.isHidden = !hovered || !showsReplace
        removeButton.isHidden = !hovered
    }

    @objc private func replaceClicked() { onReplace?() }
    @objc private func removeClicked() { onRemove?() }

    private static func iconButton(_ symbol: String, tip: String) -> NSButton {
        let button = NSButton()
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .medium))
        button.isBordered = false
        button.toolTip = tip
        button.contentTintColor = ChromeColors.current.secondaryText
        button.isHidden = true
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.widthAnchor.constraint(equalToConstant: 18).isActive = true
        return button
    }
}

/// 输入框右侧（及可选的左侧图标）留出空间，内嵌按钮放在留出的位置
private final class InsetTextFieldCell: NSTextFieldCell {
    var leadingInset: CGFloat = 0
    var trailingInset: CGFloat = 0

    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        var result = super.drawingRect(forBounds: rect)
        result.origin.x += leadingInset
        result.size.width = max(0, result.size.width - leadingInset - trailingInset)
        return result
    }
}

final class InsetTextField: NSTextField {
    override class var cellClass: AnyClass? {
        get { InsetTextFieldCell.self }
        set {}
    }

    private let accessories = NSStackView()
    private let imageView = NSImageView()

    override init(frame: NSRect) {
        super.init(frame: frame)
        bezelStyle = .roundedBezel
        isBezeled = true
        isEditable = true
        lineBreakMode = .byTruncatingTail
        cell?.isScrollable = true
        cell?.wraps = false
    }

    required init?(coder: NSCoder) { fatalError() }

    var leadingImage: NSImage? {
        didSet {
            imageView.image = leadingImage
            imageView.contentTintColor = .tertiaryLabelColor
            imageView.symbolConfiguration = .init(pointSize: 10, weight: .regular)
            imageView.translatesAutoresizingMaskIntoConstraints = false
            if imageView.superview == nil {
                addSubview(imageView)
                NSLayoutConstraint.activate([
                    imageView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
                    imageView.centerYAnchor.constraint(equalTo: centerYAnchor),
                ])
            }
            (cell as? InsetTextFieldCell)?.leadingInset = leadingImage == nil ? 0 : 16
        }
    }

    func setAccessories(_ views: [NSView]) {
        accessories.setViews(views, in: .leading)
        accessories.spacing = 1
        accessories.translatesAutoresizingMaskIntoConstraints = false
        addSubview(accessories)
        NSLayoutConstraint.activate([
            accessories.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            accessories.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        (cell as? InsetTextFieldCell)?.trailingInset = accessories.fittingSize.width + 4
    }
}

/// 搜索框：清除按钮左移，右侧放大小写、全词、正则开关
private final class InlineSearchFieldCell: NSSearchFieldCell {
    var trailingInset: CGFloat = 0

    override func searchTextRect(forBounds rect: NSRect) -> NSRect {
        var result = super.searchTextRect(forBounds: rect)
        result.size.width = max(0, result.size.width - trailingInset)
        return result
    }

    override func cancelButtonRect(forBounds rect: NSRect) -> NSRect {
        var result = super.cancelButtonRect(forBounds: rect)
        result.origin.x -= trailingInset
        return result
    }
}

final class InlineSearchField: NSSearchField {
    override class var cellClass: AnyClass? {
        get { InlineSearchFieldCell.self }
        set {}
    }

    func setAccessories(_ views: [NSView]) {
        let stack = NSStackView(views: views)
        stack.spacing = 1
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        (cell as? InlineSearchFieldCell)?.trailingInset = stack.fittingSize.width + 2
    }
}

/// 输入框里的开关按钮：打开时用强调色底
final class InlineToggle: NSButton {
    private let label: String

    init(_ title: String, tip: String) {
        label = title
        super.init(frame: .zero)
        setButtonType(.pushOnPushOff)
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 4
        toolTip = tip
        setAccessibilityLabel(tip)
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 20),
            heightAnchor.constraint(equalToConstant: 17),
        ])
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var state: NSControl.StateValue {
        didSet { refresh() }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    func refresh() {
        let isOn = state == .on
        attributedTitle = NSAttributedString(string: label, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: isOn ? NSColor.white : NSColor.secondaryLabelColor,
        ])
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = isOn ? NSColor.controlAccentColor.cgColor : NSColor.clear.cgColor
        }
    }
}
