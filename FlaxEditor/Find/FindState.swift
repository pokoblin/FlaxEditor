import AppKit
import EditorCore

extension Notification.Name {
    /// 查找词、选项、范围或查找窗口的开关变了（userInfo["reason"] 为 FindState.Change）
    static let findStateDidChange = Notification.Name("FlaxEditorFindStateDidChange")
}

/// 查找范围
enum FindScope: Int {
    case document, selection, allDocuments
}

/// 查找与替换窗口和各编辑器共用的查找状态：查找词、替换文本、选项、历史记录
final class FindState {
    static let shared = FindState()

    enum Change {
        /// 查找词变了：目标编辑器从光标处增量查找
        case query
        /// 选项或范围变了：重新查找
        case options
        /// 查找窗口打开或关闭
        case activity
    }

    private let defaults = UserDefaults.standard
    private static let optionsKey = "findOptions"
    private static let findHistoryKey = "findHistory"
    private static let replaceHistoryKey = "replaceHistory"

    var query = "" {
        didSet {
            guard query != oldValue else { return }
            writeFindPasteboard()
            post(.query)
        }
    }

    var replacement = ""

    var options: FindOptions {
        didSet {
            guard options != oldValue else { return }
            saveOptions()
            post(.options)
        }
    }

    /// 找到末尾后回到开头继续
    var wrapsAround: Bool {
        didSet { if wrapsAround != oldValue { saveOptions() } }
    }

    /// 输入查找词时就跳到第一处匹配
    var searchesIncrementally: Bool {
        didSet { if searchesIncrementally != oldValue { saveOptions() } }
    }

    var scope: FindScope = .document {
        didSet { if scope != oldValue { post(.options) } }
    }

    /// 查找窗口打开时为 true：可见的编辑器高亮匹配
    var isActive = false {
        didSet { if isActive != oldValue { post(.activity) } }
    }

    private(set) var findHistory: [String]
    private(set) var replaceHistory: [String]

    private init() {
        let saved = defaults.dictionary(forKey: Self.optionsKey) as? [String: Bool] ?? [:]
        options = FindOptions(usesRegex: saved["regex"] == true,
                              ignoresCase: saved["case"] != true,
                              wholeWord: saved["word"] == true,
                              dotMatchesLineSeparators: saved["dotAll"] == true,
                              anchorsMatchLines: saved["anchorsLines"] ?? true,
                              usesUnicodeWordBoundaries: saved["unicodeBoundaries"] == true,
                              unescapesReplacement: saved["unescape"] ?? true,
                              isLiteral: saved["literal"] == true,
                              ignoresDiacritics: saved["diacritics"] == true,
                              ignoresWidth: saved["width"] == true)
        wrapsAround = saved["wrap"] ?? true
        searchesIncrementally = saved["incremental"] ?? true
        findHistory = defaults.stringArray(forKey: Self.findHistoryKey) ?? []
        replaceHistory = defaults.stringArray(forKey: Self.replaceHistoryKey) ?? []
        // 初始化时不发通知（观察者会回头读 shared），直接取查找剪贴板里的词
        let pasteboard = NSPasteboard(name: .find)
        lastPasteboardChange = pasteboard.changeCount
        query = pasteboard.string(forType: .string) ?? ""
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { FindState.shared.readFindPasteboard() }
        }
    }

    private func post(_ change: Change) {
        NotificationCenter.default.post(name: .findStateDidChange, object: self, userInfo: ["reason": change])
    }

    private func saveOptions() {
        defaults.set([
            "regex": options.usesRegex,
            "case": !options.ignoresCase,
            "word": options.wholeWord,
            "dotAll": options.dotMatchesLineSeparators,
            "anchorsLines": options.anchorsMatchLines,
            "unicodeBoundaries": options.usesUnicodeWordBoundaries,
            "unescape": options.unescapesReplacement,
            "literal": options.isLiteral,
            "diacritics": options.ignoresDiacritics,
            "width": options.ignoresWidth,
            "wrap": wrapsAround,
            "incremental": searchesIncrementally,
        ], forKey: Self.optionsKey)
    }

    // MARK: 历史记录

    /// 执行查找类命令时记下查找词
    func recordQuery() {
        findHistory = FindHistory.adding(query, to: findHistory)
        defaults.set(findHistory, forKey: Self.findHistoryKey)
    }

    /// 执行替换类命令时记下查找词和替换文本
    func recordReplacement() {
        recordQuery()
        replaceHistory = FindHistory.adding(replacement, to: replaceHistory)
        defaults.set(replaceHistory, forKey: Self.replaceHistoryKey)
    }

    func clearFindHistory() {
        findHistory = []
        defaults.removeObject(forKey: Self.findHistoryKey)
    }

    func clearReplaceHistory() {
        replaceHistory = []
        defaults.removeObject(forKey: Self.replaceHistoryKey)
    }

    // MARK: 系统查找剪贴板（与其他 App 共用查找词）

    private var lastPasteboardChange = -1

    private func writeFindPasteboard() {
        guard !query.isEmpty else { return }
        let pasteboard = NSPasteboard(name: .find)
        pasteboard.clearContents()
        pasteboard.setString(query, forType: .string)
        lastPasteboardChange = pasteboard.changeCount
    }

    /// App 回到前台时读取别的 App 写进查找剪贴板的词
    func readFindPasteboard() {
        let pasteboard = NSPasteboard(name: .find)
        guard pasteboard.changeCount != lastPasteboardChange else { return }
        lastPasteboardChange = pasteboard.changeCount
        if let string = pasteboard.string(forType: .string), !string.isEmpty, string != query {
            query = string
        }
    }
}
