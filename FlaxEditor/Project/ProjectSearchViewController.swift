import AppKit
import EditorCore

/// 文件夹内搜索：输入框 + 正则/大小写开关 + 按文件分组的结果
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
    private final class Job {
        private let lock = NSLock()
        private var cancelled = false
        var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
        func cancel() { lock.lock(); cancelled = true; lock.unlock() }
    }

    static let maxResults = 2000

    weak var project: ProjectWindowController?

    private let searchField = NSSearchField()
    private let regexButton = ProjectSearchViewController.toggleButton(".*", tip: String(localized: "Regular Expression"))
    private let caseButton = ProjectSearchViewController.toggleButton("Aa", tip: String(localized: "Case Sensitive"))
    private let statusLabel = NSTextField(labelWithString: "")
    private let outlineView = NSOutlineView()

    private var results: [FileResult] = []
    private var job: Job?
    private var totalMatches = 0

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 220, height: 500))

        searchField.placeholderString = String(localized: "Find in Folder")
        searchField.controlSize = .small
        searchField.font = .systemFont(ofSize: 12)
        searchField.sendsWholeSearchString = true
        searchField.target = self
        searchField.action = #selector(runSearch)
        searchField.delegate = self
        for button in [regexButton, caseButton] {
            button.target = self
            button.action = #selector(runSearch)
        }

        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let options = NSStackView(views: [regexButton, caseButton, statusLabel])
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

        let scrollView = NSScrollView()
        scrollView.documentView = outlineView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false

        for view in [searchField, options, scrollView] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
        }
        NSLayoutConstraint.activate([
            searchField.topAnchor.constraint(equalTo: root.topAnchor),
            searchField.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 8),
            searchField.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -8),
            options.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 4),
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
        cancel()
        results = []
        totalMatches = 0
        outlineView.reloadData()

        let query = searchField.stringValue
        guard !query.isEmpty, let project else {
            statusLabel.stringValue = ""
            return
        }
        let options = FindOptions(usesRegex: regexButton.state == .on, ignoresCase: caseButton.state == .off)
        let regex: NSRegularExpression
        do {
            regex = try TextSearch.regex(pattern: query, options: options)
        } catch {
            statusLabel.stringValue = String(localized: "Invalid regular expression")
            return
        }

        let job = Job()
        self.job = job
        statusLabel.stringValue = String(localized: "Searching…")
        let root = project.rootURL
        let unsaved = project.unsavedTexts()
        project.fileList { [weak self] files in
            guard self?.job === job else { return }
            DispatchQueue.global(qos: .userInitiated).async {
                Self.search(files: files, root: root, unsaved: unsaved, regex: regex, job: job) { batch in
                    guard let self, self.job === job else { return }
                    self.append(batch)
                } completion: { reachedLimit in
                    guard let self, self.job === job else { return }
                    self.job = nil
                    self.updateStatus(finished: true, reachedLimit: reachedLimit)
                }
            }
        }
    }

    /// 后台逐文件搜索，每个有命中的文件回调一次（主线程）。
    /// unsaved：已打开且有未保存改动的文件，用编辑器里的文本代替磁盘内容
    private static func search(files: [String], root: URL, unsaved: [String: String], regex: NSRegularExpression, job: Job,
                               found: @escaping ((URL, String, [LineMatch])) -> Void,
                               completion: @escaping (Bool) -> Void) {
        var total = 0
        for path in files {
            if job.isCancelled { return }
            if total >= maxResults { break }
            let url = root.appendingPathComponent(path)
            guard let text = unsaved[path] ?? ProjectSearch.readText(at: url) else { continue }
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
        if finished, results.isEmpty {
            statusLabel.stringValue = String(localized: "No results")
            return
        }
        var text = String(localized: "\(totalMatches) matches · \(results.count) files")
        if reachedLimit { text += String(localized: " (limit reached)") }
        if !finished { text += "…" }
        statusLabel.stringValue = text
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
