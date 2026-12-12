import AppKit
import EditorCore

/// 文件的 Git 信息：行号栏的改动标记、改动块（查看差异、跳转、还原）和所在分支。
///
/// 基准是文件在 HEAD 里的内容。行号栏标记开着时，打开文件、App 重新激活、从磁盘重新读入时在后台取，
/// 编辑后防抖在后台逐行比较；标记关着时，菜单命令用到时再当场取。
/// 设置关着、未命名文档、文件不在仓库里或未跟踪、文件太大时都没有标记。
final class GitGutterController: NSObject {
    /// 超过这么长（UTF-16）或这么多行就不画标记
    private static let maxLength = 3_000_000
    private static let maxLines = 50_000
    private static let diffDelay: TimeInterval = 0.3
    private static let queue = DispatchQueue(label: "FlaxEditor.GitGutter", qos: .utility)

    private let document: Document
    private let settings = EditorSettings.shared
    /// 标记变了（主线程）
    var onChange: ((GitGutterMarks?) -> Void)?
    /// 分支变了（主线程；nil 表示不显示）
    var onBranchChange: ((String?) -> Void)?

    private(set) var marks: GitGutterMarks? {
        didSet { if marks != oldValue { onChange?(marks) } }
    }
    private(set) var branch: String? {
        didSet { if branch != oldValue { onBranchChange?(branch) } }
    }
    /// HEAD 里的内容；nil 表示还没取或没有可比较的基准
    private var baseline: String?
    /// 上次按哪些设置、哪个文件取的
    private var loadedState: (marks: Bool, branch: Bool, url: URL?)?
    /// 重取基准、文本改动各自计数，过期的结果丢掉
    private let baselineGeneration = AtomicCounter()
    private let textGeneration = AtomicCounter()
    private var diffWork: DispatchWorkItem?

    init(document: Document) {
        self.document = document
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(applicationDidBecomeActive(_:)),
                                               name: NSApplication.didBecomeActiveNotification, object: nil)
    }

    private var hasGit: Bool { GitRepository.executable != nil }
    private var showsMarks: Bool { settings.showsGitChanges && hasGit }
    private var showsBranch: Bool { settings.showsGitStatus && hasGit }

    @objc private func applicationDidBecomeActive(_ notification: Notification) {
        if showsMarks || showsBranch { reload() } else { baseline = nil }
    }

    /// 打开、从磁盘重新读入后：重取基准和分支
    func reload() {
        baselineGeneration.increment()
        diffWork?.cancel()
        let url = document.fileURL
        let wantsMarks = showsMarks, wantsBranch = showsBranch
        loadedState = (wantsMarks, wantsBranch, url)
        baseline = nil
        if !wantsMarks { marks = nil }
        if !wantsBranch { branch = nil }
        guard let url, wantsMarks || wantsBranch else {
            marks = nil
            branch = nil
            return
        }
        let current = baselineGeneration.value
        let counter = baselineGeneration
        let encoding = document.fileEncoding.encoding
        Self.queue.async { [weak self] in
            let text = wantsMarks ? Self.headText(of: url, encoding: encoding) : nil
            let branch = wantsBranch ? GitRepository.branch(containing: url) : nil
            DispatchQueue.main.async {
                guard let self, counter.value == current else { return }
                self.baseline = text
                self.branch = branch
                if text == nil { self.marks = nil } else { self.scheduleDiff(delay: 0) }
            }
        }
    }

    /// 设置开关或文件位置（另存为、改名）变了时重取
    func settingsOrFileDidChange() {
        guard let loadedState, loadedState.marks == showsMarks, loadedState.branch == showsBranch,
              loadedState.url == document.fileURL else { return reload() }
    }

    func textDidChange() {
        textGeneration.increment()
        guard showsMarks, baseline != nil else { return }
        scheduleDiff(delay: Self.diffDelay)
    }

    private func scheduleDiff(delay: TimeInterval) {
        diffWork?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.diff() }
        diffWork = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func diff() {
        guard let baseline, showsMarks else { return }
        let storage = document.textStorage
        guard storage.length <= Self.maxLength else { marks = nil; return }
        let text = (storage.string as NSString).copy() as! NSString as String
        let current = textGeneration.value
        let counter = textGeneration
        let maxLines = Self.maxLines
        Self.queue.async { [weak self] in
            // 换行太多就不比较
            let tooLong = text.utf8.lazy.filter { $0 == 0x0A }.count > maxLines
            let marks = tooLong ? nil : GitGutter.marks(base: baseline, current: text, isCancelled: { counter.value != current })
            DispatchQueue.main.async {
                guard let self, counter.value == current else { return }
                self.marks = marks
            }
        }
    }

    // MARK: 改动块

    /// 当前文本和 HEAD 的各处改动（当场算；标记关着时当场取基准）。文件不在仓库里或未跟踪时为 nil。
    func currentHunks() -> (base: String, current: String, hunks: [GitHunk])? {
        guard hasGit, let url = document.fileURL else { return nil }
        if baseline == nil {
            baseline = Self.headText(of: url, encoding: document.fileEncoding.encoding)
        }
        guard let baseline else { return nil }
        let current = document.textStorage.string
        return (baseline, current, GitGutter.hunks(base: baseline, current: current))
    }

    /// HEAD 里的内容（「与上次提交比较」用）
    func headText() -> String? {
        guard hasGit, let url = document.fileURL else { return nil }
        if baseline == nil { baseline = Self.headText(of: url, encoding: document.fileEncoding.encoding) }
        return baseline
    }

    nonisolated private static func headText(of url: URL, encoding: String.Encoding) -> String? {
        GitRepository.headContent(of: url).flatMap { decode($0, encoding: encoding) }
    }

    nonisolated private static func decode(_ data: Data, encoding: String.Encoding) -> String? {
        let text: String
        if let decoded = String(data: data, encoding: encoding) {
            // 带 BOM 的文件解出来开头是 U+FEFF，编辑器里的文本没有
            text = decoded.hasPrefix("\u{FEFF}") ? String(decoded.dropFirst()) : decoded
        } else {
            text = FileEncoding.detectWithConfidence(data).string
        }
        // 编辑器内部换行统一为 LF
        return text.normalizingLineEndings()
    }
}
