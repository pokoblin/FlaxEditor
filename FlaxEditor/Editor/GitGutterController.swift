import AppKit
import EditorCore

/// 行号栏的 Git 改动标记：取文件在 HEAD 里的内容作基准，编辑后防抖在后台逐行比较。
///
/// 设置关着、未命名文档、文件不在仓库里或未跟踪、文件太大时都没有标记。
/// HEAD 可能在别处变（终端里提交、切分支），所以打开文件、App 重新激活、从磁盘重新读入时都重取基准。
final class GitGutterController: NSObject {
    /// 超过这么长（UTF-16）或这么多行就不比较
    private static let maxLength = 3_000_000
    private static let maxLines = 50_000
    private static let diffDelay: TimeInterval = 0.3
    private static let queue = DispatchQueue(label: "FlaxEditor.GitGutter", qos: .utility)

    private let document: Document
    private let settings = EditorSettings.shared
    /// 标记变了（主线程）
    var onChange: ((GitGutterMarks?) -> Void)?

    private(set) var marks: GitGutterMarks? {
        didSet { if marks != oldValue { onChange?(marks) } }
    }
    /// HEAD 里的内容；nil 表示没有可比较的基准
    private var baseline: String?
    /// 上次按哪个设置、哪个文件取的基准
    private var loadedState: (enabled: Bool, url: URL?)?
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

    private var isEnabled: Bool { settings.showsGitChanges && GitRepository.executable != nil }

    @objc private func applicationDidBecomeActive(_ notification: Notification) {
        if isEnabled { reloadBaseline() }
    }

    /// 打开、从磁盘重新读入后：重取基准
    func reloadBaseline() {
        baselineGeneration.increment()
        diffWork?.cancel()
        let url = document.fileURL
        loadedState = (isEnabled, url)
        guard isEnabled, let url else {
            baseline = nil
            marks = nil
            return
        }
        let current = baselineGeneration.value
        let counter = baselineGeneration
        let encoding = document.fileEncoding.encoding
        Self.queue.async { [weak self] in
            let text = GitRepository.headContent(of: url).flatMap { Self.decode($0, encoding: encoding) }
            DispatchQueue.main.async {
                guard let self, counter.value == current else { return }
                self.baseline = text
                if text == nil { self.marks = nil } else { self.scheduleDiff(delay: 0) }
            }
        }
    }

    /// 设置开关或文件位置（另存为、改名）变了时重取
    func settingsOrFileDidChange() {
        guard let loadedState, loadedState.enabled == isEnabled, loadedState.url == document.fileURL else {
            return reloadBaseline()
        }
    }

    func textDidChange() {
        textGeneration.increment()
        guard baseline != nil else { return }
        scheduleDiff(delay: Self.diffDelay)
    }

    private func scheduleDiff(delay: TimeInterval) {
        diffWork?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.diff() }
        diffWork = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func diff() {
        guard let baseline else { return }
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

    nonisolated private static func decode(_ data: Data, encoding: String.Encoding) -> String? {
        if let text = String(data: data, encoding: encoding) {
            // 带 BOM 的文件解出来开头是 U+FEFF，编辑器里的文本没有
            return text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        }
        return FileEncoding.detectWithConfidence(data).string
    }
}
