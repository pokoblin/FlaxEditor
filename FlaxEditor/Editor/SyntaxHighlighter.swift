import AppKit
import EditorCore

/// 语法高亮：编辑后防抖，在后台线程分词；结果用 layoutManager 的临时属性上色
/// （不改 textStorage，不进撤销栈），而且只给可见区附近上色，滚动时补上。
///
/// 超大文件（UTF-16 长度超过 fullParseLimit）只解析可见区前后一段，滚动出范围再补解析；
/// 跨越这段边界的块注释、多行字符串可能着色不准，换来打字和滚动不卡。
final class SyntaxHighlighter {
    static let fullParseLimit = 3_000_000
    private static let windowMargin = 60_000
    private static let applyMargin = 4_000
    private static let editDelay: TimeInterval = 0.15

    private weak var textView: NSTextView?
    private let storage: NSTextStorage
    private let queue = DispatchQueue(label: "FlaxEditor.SyntaxHighlighter", qos: .userInitiated)

    var definition: SyntaxDefinition? {
        didSet {
            guard definition !== oldValue else { return }
            tokens = []
            parsedRange = NSRange(location: 0, length: 0)
            clearAll()
            if definition == nil { onOutlineChange?([]) }
            protectedCache = nil
            invalidate(delay: 0)
        }
    }

    /// 大纲更新（主线程回调）
    var onOutlineChange: (([OutlineItem]) -> Void)?
    /// 可折叠块更新（主线程回调；纯文本也按缩进计算）
    var onFoldRegionsChange: (([FoldRegion]) -> Void)?

    /// 注释、字符串等区间（括号匹配时跳过）；分词结果与当前文本一致时才有
    var protectedRanges: [NSRange]? {
        guard tokensVersion == version.value else { return nil }
        if let protectedCache { return protectedCache }
        let ranges = SyntaxDefinition.protectedRanges(tokens)
        protectedCache = ranges
        return ranges
    }
    private var protectedCache: [NSRange]?

    var colors: [TokenKind: NSColor] = [:] {
        didSet { applyVisible() }
    }

    /// 文本版本：每次编辑加一，后台结果回来时版本变了就丢弃
    private let version = AtomicCounter()
    private var tokens: [SyntaxToken] = []
    private var tokensVersion = -1
    private var parsedRange = NSRange(location: 0, length: 0)
    private var pending: DispatchWorkItem?

    init(textView: NSTextView, storage: NSTextStorage) {
        self.textView = textView
        self.storage = storage
    }

    // MARK: 触发

    /// 文本被编辑
    func textDidChange() {
        invalidate(delay: Self.editDelay)
    }

    /// 文本被整体替换
    func textDidReload() {
        clearAll()
        invalidate(delay: 0)
    }

    /// 滚动或尺寸变化
    func visibleRangeDidChange() {
        if storage.length > Self.fullParseLimit, tokensVersion == version.value,
           let visible = textView?.visibleCharacterRange(margin: 0),
           NSIntersectionRange(visible, parsedRange).length < visible.length {
            schedule(delay: 0.05)
        }
        applyVisible()
    }

    private func invalidate(delay: TimeInterval) {
        version.increment()
        schedule(delay: delay)
    }

    private func schedule(delay: TimeInterval) {
        pending?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.parse() }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    // MARK: 解析

    private func parse() {
        guard let definition else { return parseFoldsOnly() }
        let length = storage.length
        let range: NSRange
        if length <= Self.fullParseLimit {
            range = NSRange(location: 0, length: length)
        } else {
            guard let window = textView?.visibleCharacterRange(margin: Self.windowMargin) else { return }
            range = window
        }
        // textStorage.string 是内部可变字符串，交给后台前先复制
        let text = (storage.string as NSString).copy() as! NSString as String
        let current = version.value
        let counter = version
        let tabWidth = EditorSettings.shared.tabWidth
        queue.async { [weak self] in
            let cancelled = { counter.value != current }
            let result = definition.tokenize(text, in: range, isCancelled: cancelled)
            // 大纲总是按全文提取；超大文件只有解析过的那段能排除注释和字符串里的匹配
            let outline = cancelled() ? [] : definition.outline(text, tokens: result, tabWidth: tabWidth, isCancelled: cancelled)
            let folds = cancelled() ? [] : Folding.regions(in: text as NSString, tabWidth: tabWidth,
                                                           skipping: SyntaxDefinition.protectedRanges(result), isCancelled: cancelled)
            DispatchQueue.main.async {
                guard let self, counter.value == current, self.definition === definition else { return }
                self.onOutlineChange?(outline)
                self.onFoldRegionsChange?(folds)
                self.protectedCache = nil
                self.tokens = result
                self.tokensVersion = current
                self.parsedRange = range
                self.applyVisible()
            }
        }
    }

    /// 纯文本：只按缩进算折叠块
    private func parseFoldsOnly() {
        guard onFoldRegionsChange != nil, storage.length <= Self.fullParseLimit else { return }
        let text = (storage.string as NSString).copy() as! NSString
        let current = version.value
        let counter = version
        let tabWidth = EditorSettings.shared.tabWidth
        queue.async { [weak self] in
            let folds = Folding.regions(in: text, tabWidth: tabWidth, isCancelled: { counter.value != current })
            DispatchQueue.main.async {
                guard let self, counter.value == current, self.definition == nil else { return }
                self.onFoldRegionsChange?(folds)
            }
        }
    }

    // MARK: 上色

    private func clearAll() {
        guard let layoutManager = textView?.layoutManager else { return }
        layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: NSRange(location: 0, length: storage.length))
    }

    /// 给可见区附近重新上色（只在分词结果与当前文本一致时）
    private func applyVisible() {
        guard definition != nil, tokensVersion == version.value,
              let layoutManager = textView?.layoutManager,
              let range = textView?.visibleCharacterRange(margin: Self.applyMargin) else { return }
        layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)

        // 二分找到第一个结束位置在 range 之后的记号
        var low = 0, high = tokens.count
        while low < high {
            let mid = (low + high) / 2
            if NSMaxRange(tokens[mid].range) <= range.location { low = mid + 1 } else { high = mid }
        }
        let end = NSMaxRange(range)
        var index = low
        while index < tokens.count, tokens[index].range.location < end {
            let token = tokens[index]
            if let color = colors[token.kind] {
                layoutManager.addTemporaryAttribute(.foregroundColor, value: color,
                                                    forCharacterRange: NSIntersectionRange(token.range, range))
            }
            index += 1
        }
    }
}

/// 跨线程读取的计数器
final class AtomicCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = 0

    var value: Int {
        lock.lock(); defer { lock.unlock() }
        return storage
    }

    func increment() {
        lock.lock(); storage += 1; lock.unlock()
    }
}

extension NSTextView {
    /// 可见区对应的字符范围，前后各扩 margin 并对齐到行首
    func visibleCharacterRange(margin: Int) -> NSRange? {
        guard let layoutManager, let container = textContainer, let storage = textStorage else { return nil }
        let length = storage.length
        guard length > 0 else { return NSRange(location: 0, length: 0) }
        var rect = visibleRect
        rect.origin.x -= textContainerOrigin.x
        rect.origin.y -= textContainerOrigin.y
        let glyphs = layoutManager.glyphRange(forBoundingRect: rect, in: container)
        let visible = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let text = storage.string as NSString
        let start = text.lineRange(for: NSRange(location: max(0, visible.location - margin), length: 0)).location
        let endLocation = min(length, NSMaxRange(visible) + margin)
        let end = endLocation >= length ? length : NSMaxRange(text.lineRange(for: NSRange(location: endLocation, length: 0)))
        return NSRange(location: start, length: end - start)
    }
}
