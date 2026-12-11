import AppKit
import EditorCore

/// 选中一段文本后，高亮文档里其他相同的文本
///
/// 选区停下一会儿（拖选松开、双击后）才在后台查找；选区或文本再变化就作废。
/// 匹配超过上限时只高亮可见区域附近，滚动时就地重找。
final class SelectionInstanceHighlighter {
    /// 整篇最多高亮多少处，超过后改为只找可见区域附近
    nonisolated static let limit = 5000
    /// 超过上限时，可见区域前后各多找多少字符
    private static let visibleMargin = 20_000

    private weak var textView: EditorTextView?
    private weak var completion: CompletionController?
    private let settings = EditorSettings.shared
    private let queue = DispatchQueue(label: "FlaxEditor.selectionInstances", qos: .userInitiated)

    private var timer: Timer?
    private var token: CancelToken?
    /// 每次文本编辑加一，用来丢弃过期结果
    private var textGeneration = 0
    /// 当前高亮对应的选区和查找规则（超过上限、滚动时重找用）
    private var current: (selection: NSRange, options: SelectionInstances.Options)?
    private(set) var isTruncated = false
    private var hasReported = false

    /// 匹配数变化时调用（nil 表示没有高亮）
    var onChange: ((_ count: Int?, _ truncated: Bool) -> Void)?
    /// 最近一次整篇查找的耗时（毫秒）与匹配数，调试用
    private(set) var lastTiming: (ms: Double, count: Int)?

    init(textView: EditorTextView, completion: CompletionController) {
        self.textView = textView
        self.completion = completion
    }

    // MARK: 触发

    func selectionDidChange() {
        clear()
        guard settings.highlightsSelectionInstances else { return }
        timer = Timer.scheduledTimer(withTimeInterval: settings.selectionInstanceDelay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.start() }
        }
    }

    func textDidChange() {
        textGeneration += 1
        clear()
    }

    func settingsDidChange() {
        if settings.highlightsSelectionInstances { selectionDidChange() } else { clear() }
    }

    func visibleRangeDidChange() {
        guard isTruncated, let current, let textView, textView.selectedRange() == current.selection else { return }
        let text = textView.textStorage?.string ?? ""
        let found = SelectionInstances.find(current.selection, in: text as NSString, options: current.options,
                                            searchRange: searchWindow(in: textView), limit: Self.limit)
        textView.selectionInstanceRanges = found?.ranges ?? []
    }

    func clear() {
        timer?.invalidate()
        timer = nil
        token?.cancel()
        token = nil
        current = nil
        isTruncated = false
        textView?.selectionInstanceRanges = []
        if hasReported {
            hasReported = false
            onChange?(nil, false)
        }
    }

    // MARK: 查找

    private var options: SelectionInstances.Options {
        var options = SelectionInstances.Options()
        options.wholeWord = !settings.selectionInstancePartial
        options.minLength = settings.selectionInstanceMinLength
        options.caseSensitive = settings.selectionInstanceCaseSensitive
        return options
    }

    private func start() {
        timer = nil
        guard settings.highlightsSelectionInstances, let textView, let storage = textView.textStorage else { return }
        // 还在拖选（鼠标没松开）时等拖完：松开时选区会再变一次
        guard !textView.isStillSelecting else { return }
        guard textView.multiSelections == nil, textView.selectedRanges.count == 1, !textView.hasMarkedText(),
              completion?.isVisible != true else { return }
        let selection = textView.selectedRange()
        let options = self.options
        guard selection.length > 0,
              SelectionInstances.pattern(for: selection, in: storage.string as NSString, options: options) != nil else { return }

        let text = storage.mutableString.copy() as! NSString as String
        let generation = textGeneration
        let token = CancelToken()
        self.token = token
        queue.async { [weak self] in
            let start = CFAbsoluteTimeGetCurrent()
            let result = SelectionInstances.find(selection, in: text as NSString, options: options, limit: Self.limit,
                                                 isCancelled: { token.isCancelled })
            let ms = (CFAbsoluteTimeGetCurrent() - start) * 1000
            DispatchQueue.main.async {
                guard let self, let result, !token.isCancelled, self.token === token,
                      generation == self.textGeneration, let textView = self.textView,
                      textView.selectedRange() == selection, textView.multiSelections == nil else { return }
                self.token = nil
                self.lastTiming = (ms, result.ranges.count)
                self.current = (selection, options)
                self.isTruncated = result.isTruncated
                if result.isTruncated {
                    self.visibleRangeDidChange()
                } else {
                    textView.selectionInstanceRanges = result.ranges
                }
                if !result.ranges.isEmpty {
                    self.hasReported = true
                    self.onChange?(result.ranges.count, result.isTruncated)
                }
            }
        }
    }

    /// 可见区域前后各放宽一些的字符范围
    private func searchWindow(in textView: NSTextView) -> NSRange {
        let length = textView.textStorage?.length ?? 0
        guard let layoutManager = textView.layoutManager, let container = textView.textContainer else {
            return NSRange(location: 0, length: length)
        }
        var rect = textView.visibleRect
        rect.origin.x -= textView.textContainerOrigin.x
        rect.origin.y -= textView.textContainerOrigin.y
        let glyphs = layoutManager.glyphRange(forBoundingRectWithoutAdditionalLayout: rect, in: container)
        let chars = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let lower = max(0, chars.location - Self.visibleMargin)
        let upper = min(length, NSMaxRange(chars) + Self.visibleMargin)
        return NSRange(location: lower, length: upper - lower)
    }
}

/// 后台查找的取消标记
nonisolated private final class CancelToken: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool { lock.withLock { cancelled } }
    func cancel() { lock.withLock { cancelled = true } }
}
