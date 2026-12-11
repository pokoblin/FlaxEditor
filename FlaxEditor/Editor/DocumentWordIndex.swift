import AppKit
import EditorCore

/// 文档的单词索引：文本改动后停顿片刻在后台整篇重建，补全时直接取上一次的结果
final class DocumentWordIndex {
    private weak var document: Document?
    private let queue = DispatchQueue(label: "FlaxEditor.WordIndex", qos: .utility)
    private var pending: DispatchWorkItem?
    private var generation = 0
    private var isDirty = true
    private(set) var current = WordIndex()
    /// 最近一次重建的耗时和长度
    private(set) var lastBuild: (duration: TimeInterval, length: Int) = (0, 0)

    init(document: Document) {
        self.document = document
        NotificationCenter.default.addObserver(self, selector: #selector(storageDidProcessEditing(_:)),
                                               name: NSTextStorage.didProcessEditingNotification, object: document.textStorage)
    }

    @objc private func storageDidProcessEditing(_ notification: Notification) {
        guard document?.textStorage.editedMask.contains(.editedCharacters) == true else { return }
        invalidate()
    }

    func invalidate() {
        isDirty = true
        generation += 1
        schedule(delay: 0.6)
    }

    /// 需要时（第一次用到、文本已变）安排重建
    func prepare() {
        if isDirty, pending == nil { schedule(delay: 0) }
    }

    private func schedule(delay: TimeInterval) {
        pending?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.rebuild() }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func rebuild() {
        pending = nil
        guard let document else { return }
        let text = document.textStorage.string as NSString
        let copy = text.copy() as! NSString as String
        let rule = CompletionWordRule.rule(for: document.syntax?.name)
        let target = generation
        queue.async { [weak self] in
            let start = Date()
            let index = WordIndex(text: copy as NSString, rule: rule)
            let duration = Date().timeIntervalSince(start)
            DispatchQueue.main.async {
                guard let self else { return }
                // 期间又有改动也先用上这份（只差最近几个字），已安排的重建会再刷新
                self.current = index
                self.isDirty = self.generation != target
                self.lastBuild = (duration, (copy as NSString).length)
            }
        }
    }
}
