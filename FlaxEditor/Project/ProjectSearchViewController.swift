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

    private let searchField = NSSearchField()
    private let regexButton = ProjectSearchViewController.toggleButton(".*", tip: String(localized: "Regular Expression"))
    private let caseButton = ProjectSearchViewController.toggleButton("Aa", tip: String(localized: "Case Sensitive"))
    private let wordButton = ProjectSearchViewController.toggleButton("\\b", tip: String(localized: "Whole Words"))
    private let replaceField = NSTextField()
    private let replaceAllButton = NSButton()
    private let statusLabel = NSTextField(labelWithString: "")
    private let outlineView = NSOutlineView()

    private var results: [FileResult] = []
    private var job: Job?
    private var totalMatches = 0
    /// 当前结果对应的搜索条件（替换时用同一个正则）
    private var currentRegex: NSRegularExpression?
    private var currentOptions = FindOptions()
    private var reachedLimit = false
    /// 替换完成后的提示，显示到下一次手动搜索
    private var notice: String?
    /// 用户从结果中移除的文件（相对路径）和命中，替换时跳过
    private var dismissedFiles: Set<String> = []
    private var dismissedMatches: [String: Set<NSRange>] = [:]

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 220, height: 500))

        searchField.placeholderString = String(localized: "Find in Folder")
        searchField.controlSize = .small
        searchField.font = .systemFont(ofSize: 12)
        searchField.sendsWholeSearchString = true
        searchField.target = self
        searchField.action = #selector(runSearch)
        searchField.delegate = self
        replaceField.placeholderString = String(localized: "Replace")
        replaceField.controlSize = .small
        replaceField.font = .systemFont(ofSize: 12)
        replaceField.bezelStyle = .roundedBezel
        replaceField.lineBreakMode = .byTruncatingTail
        replaceField.cell?.isScrollable = true
        replaceField.target = self
        replaceField.action = #selector(replaceAll(_:))

        replaceAllButton.image = NSImage(systemSymbolName: "arrow.2.squarepath", accessibilityDescription: String(localized: "Replace All"))
        replaceAllButton.bezelStyle = .recessed
        replaceAllButton.isBordered = false
        replaceAllButton.toolTip = String(localized: "Replace All")
        replaceAllButton.target = self
        replaceAllButton.action = #selector(replaceAll(_:))
        replaceAllButton.isEnabled = false
        replaceAllButton.setContentHuggingPriority(.required, for: .horizontal)

        let replaceRow = NSStackView(views: [replaceField, replaceAllButton])
        replaceRow.orientation = .horizontal
        replaceRow.spacing = 4

        for button in [regexButton, caseButton, wordButton] {
            button.target = self
            button.action = #selector(runSearch)
        }

        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let options = NSStackView(views: [regexButton, caseButton, wordButton, statusLabel])
        options.orientation = .horizontal
        options.spacing = 4

        let column = NSTableColumn(identifier: .init("result"))
        column.resizingMask = .autoresizingMask
        outlineView.addTableColumn(column)
        outlineView.outlineTableColumn = column
        outlineView.headerView = nil
        outlineView.style = .sourceList
        outlineView.rowSizeStyle = .custom
        outlineView.rowHeight = 20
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

        for view in [searchField, replaceRow, options, scrollView] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
        }
        NSLayoutConstraint.activate([
            searchField.topAnchor.constraint(equalTo: root.topAnchor),
            searchField.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 8),
            searchField.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -8),
            replaceRow.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 4),
            replaceRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 8),
            replaceRow.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -8),
            options.topAnchor.constraint(equalTo: replaceRow.bottomAnchor, constant: 4),
            options.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 8),
            options.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -8),
            scrollView.topAnchor.constraint(equalTo: options.bottomAnchor, constant: 4),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        view = root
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
    }

    // MARK: 搜索

    @objc private func runSearch() {
        notice = nil
        search()
    }

    private func search() {
        cancel()
        results = []
        totalMatches = 0
        currentRegex = nil
        reachedLimit = false
        dismissedFiles = []
        dismissedMatches = [:]
        replaceAllButton.isEnabled = false
        outlineView.reloadData()

        let query = searchField.stringValue
        guard !query.isEmpty, let project else {
            statusLabel.stringValue = ""
            return
        }
        let options = FindOptions(usesRegex: regexButton.state == .on, ignoresCase: caseButton.state == .off,
                                  wholeWord: wordButton.state == .on)
        let regex: NSRegularExpression
        do {
            regex = try TextSearch.regex(pattern: query, options: options)
        } catch {
            statusLabel.stringValue = String(localized: "Invalid regular expression")
            return
        }

        currentRegex = regex
        currentOptions = options
        let job = Job()
        self.job = job
        statusLabel.stringValue = String(localized: "Searching…")
        let root = project.rootURL
        let unsaved = project.unsavedTexts()
        let prefersGB18030 = EditorSettings.shared.prefersGB18030
        project.fileList { [weak self] files in
            guard self?.job === job else { return }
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
        let file = FileResult(url: batch.0, relativePath: batch.1)
        file.matches = batch.2.map { MatchItem(file: file, match: $0) }
        results.append(file)
        totalMatches += file.matches.count
        outlineView.insertItems(at: IndexSet(integer: results.count - 1), inParent: nil, withAnimation: [])
        outlineView.expandItem(file)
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
        project.fileList { [weak self] files in
            let paths = (limitReached ? files : listed).filter { !dismissedFiles.contains($0) }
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

    /// 逐个文件替换：已打开的文件改编辑器里的文本（可撤销，不自动保存），其余直接写回磁盘。完成后重新搜索。
    private func replace(paths: [String], regex: NSRegularExpression, template: ReplacementTemplate,
                         filter: (String) -> (only: Set<NSRange>?, excluding: Set<NSRange>)) {
        guard let project else { return }
        let root = project.rootURL
        var replaced = 0, changedFiles = 0
        var failures: [String] = []
        for path in paths {
            let url = root.appendingPathComponent(path)
            let (only, excluding) = filter(path)
            let compute = { (text: String) in
                TextSearch.replacements(in: text, regex: regex, template: template, only: only, excluding: excluding)
            }
            if let document = NSDocumentController.shared.document(for: url) as? Document {
                let items = compute(document.textStorage.string)
                document.applyReplacements(items, actionName: String(localized: "Replace All"))
                replaced += items.count
                if !items.isEmpty { changedFiles += 1 }
            } else {
                do {
                    let count = try ProjectSearch.replaceInFile(at: url, prefersGB18030: EditorSettings.shared.prefersGB18030, compute: compute)
                    replaced += count
                    if count > 0 { changedFiles += 1 }
                } catch {
                    failures.append(path)
                }
            }
        }
        notice = String(localized: "Replaced \(replaced) matches in \(changedFiles) files")
        search()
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
        let item = outlineView.item(atRow: outlineView.clickedRow)
        if let match = item as? MatchItem {
            replace(file: match.file, only: [match.match.range])
        } else if let file = item as? FileResult {
            replace(file: file, only: nil)
        }
    }

    @objc private func dismissClicked(_ sender: Any?) {
        let item = outlineView.item(atRow: outlineView.clickedRow)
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

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("SearchCell")
        let label: NSTextField
        if let reused = outlineView.makeView(withIdentifier: identifier, owner: self) as? NSTextField {
            label = reused
        } else {
            label = NSTextField(labelWithString: "")
            label.identifier = identifier
            label.lineBreakMode = .byTruncatingTail
        }
        if let file = item as? FileResult {
            label.attributedStringValue = Self.fileTitle(file).truncating(.byTruncatingTail)
        } else if let match = item as? MatchItem {
            label.attributedStringValue = Self.matchTitle(match.match).truncating(.byTruncatingTail)
        }
        return label
    }

    private static func fileTitle(_ file: FileResult) -> NSAttributedString {
        let name = (file.relativePath as NSString).lastPathComponent
        let directory = (file.relativePath as NSString).deletingLastPathComponent
        let result = NSMutableAttributedString(string: name, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.labelColor,
        ])
        let detail = (directory.isEmpty ? "" : "  " + directory) + "  \(file.matches.count)"
        result.append(NSAttributedString(string: detail, attributes: [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor,
        ]))
        return result
    }

    private static func matchTitle(_ match: LineMatch) -> NSAttributedString {
        let result = NSMutableAttributedString(string: "\(match.line + 1)  ", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
            .foregroundColor: NSColor.tertiaryLabelColor,
        ])
        let snippet = NSMutableAttributedString(string: match.snippet, attributes: [
            .font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor,
        ])
        if NSMaxRange(match.snippetRange) <= snippet.length {
            snippet.addAttributes([
                .font: NSFont.boldSystemFont(ofSize: 12), .foregroundColor: NSColor.labelColor,
            ], range: match.snippetRange)
        }
        result.append(snippet)
        return result
    }

    private static func toggleButton(_ title: String, tip: String) -> NSButton {
        let button = NSButton(title: title, target: nil, action: nil)
        button.setButtonType(.pushOnPushOff)
        button.bezelStyle = .recessed
        button.showsBorderOnlyWhileMouseInside = false
        button.controlSize = .small
        button.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
        button.toolTip = tip
        return button
    }
}
