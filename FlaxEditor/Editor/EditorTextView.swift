import AppKit
import EditorCore

/// 纯文本编辑视图（TextKit 1）：当前行高亮、自动缩进、粘贴时统一换行符、多光标、代码片段。
///
/// 多光标：NSTextView 原生的 selectedRanges 只能放多个非空选区，输入也只作用于一处，
/// 所以多光标时由 cursorSelections 记下全部选区（含空光标），原生选区只放其中的非空选区，
/// 光标自己画；输入、删除、移动都拦下来交给 EditorCore.MultiCursor 计算，一次编辑一步撤销。
final class EditorTextView: NSTextView {
    var currentLineColor: NSColor? {
        didSet { setNeedsDisplay(visibleRect) }
    }

    /// 多光标时的全部选区（至少两个，已排序合并）；单选区时为 nil
    private(set) var multiSelections: [TextSelection]?
    /// 正在由自己设置选区，不要把多光标清掉
    private var isApplyingSelection = false
    /// 输入法组字开始时那个光标在 multiSelections 里的位置
    private var markedSelectionIndex: Int?
    /// shouldChangeText 记下、didChangeText 用来调整多光标和片段占位符的编辑
    private var pendingChanges: [RangeTracking.Change]?
    /// 这个文本视图自己发起、还没处理完的编辑（同一文档的其他窗格据此判断要不要自己调整折叠）
    var hasPendingChanges: Bool { pendingChanges != nil }
    /// 正在更新输入法组字文本（其余光标由 setMarkedText 自己挪）
    private var isComposing = false
    private var isUnmarking = false

    private var caretTimer: Timer?
    private var caretsVisible = true

    /// ⌘D 从光标展开出的词：之后只匹配整词
    private var expandedWord: NSRange?

    /// 片段占位符跳转
    private(set) var snippetSession: SnippetSession?
    /// 片段查找与变量，由编辑器控制器提供
    weak var textSource: EditorTextSource?
    /// 单词补全
    weak var completion: CompletionController?

    var tabWidth: Int { textSource?.tabWidth ?? EditorSettings.shared.tabWidth }

    /// 代码折叠（由编辑器控制器创建，同时是 layoutManager 的代理）
    var folding: FoldingController?

    /// 括号配对高亮：光标旁的括号和它的配对；找不到配对时 unmatched 为 true
    /// 匹配括号的框色（未设置时用插入点颜色）
    var bracketHighlightColor: NSColor?

    var bracketHighlight: (ranges: [NSRange], unmatched: Bool)? {
        didSet {
            guard oldValue?.ranges != bracketHighlight?.ranges || oldValue?.unmatched != bracketHighlight?.unmatched else { return }
            for range in (oldValue?.ranges ?? []) + (bracketHighlight?.ranges ?? []) {
                if let rect = glyphRect(for: range) { setNeedsDisplay(rect.insetBy(dx: -3, dy: -3)) }
            }
        }
    }

    // MARK: - 选区

    /// Esc 没有别的用处时执行（专注写作里退出）
    var onCancel: (() -> Void)?

    /// 专注写作里光标所在的段落：以外的文字盖一层背景色淡化；nil 时不淡化
    var focusedRange: NSRange? {
        didSet { if focusedRange != oldValue { needsDisplay = true } }
    }

    private func drawFocusDimming(in rect: NSRect) {
        guard let focusedRange, let layoutManager, let textContainer else { return }
        let length = (string as NSString).length
        let range = NSIntersectionRange(focusedRange, NSRange(location: 0, length: length))
        var focused: NSRect
        if range.length > 0 {
            focused = layoutManager.boundingRect(forGlyphRange: layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil), in: textContainer)
            focused.origin.y += textContainerOrigin.y
        } else {
            guard let caret = lineFragmentRect(at: min(focusedRange.location, length)) else { return }
            focused = caret
        }
        backgroundColor.withAlphaComponent(0.68).setFill()
        let above = NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: max(0, min(rect.maxY, focused.minY) - rect.minY))
        let top = max(rect.minY, focused.maxY)
        let below = NSRect(x: rect.minX, y: top, width: rect.width, height: max(0, rect.maxY - top))
        for part in [above, below] where part.height > 0 { part.fill(using: .sourceOver) }
    }

    /// 当前全部选区：多光标时是各光标，否则是原生选区
    var cursorSelections: [TextSelection] {
        if let multiSelections { return multiSelections }
        return selectedRanges.map { TextSelection(range: $0.rangeValue) }
    }

    /// 设置选区；多于一个时进入多光标模式
    func setCursorSelections(_ selections: [TextSelection], scroll: Bool = true) {
        let normalized = MultiCursor.normalize(selections.map { clamp($0) })
        guard let first = normalized.first else { return }
        isApplyingSelection = true
        defer { isApplyingSelection = false }
        if normalized.count == 1 {
            multiSelections = nil
            setSelectedRange(first.range)
        } else {
            multiSelections = normalized
            let nonEmpty = normalized.filter { !$0.isEmpty }.map(\.range)
            selectedRanges = (nonEmpty.isEmpty ? [first.range] : nonEmpty).map { NSValue(range: $0) }
        }
        selectionDidChangeByCursors()
        if scroll, let head = normalized.last?.head {
            scrollRangeToVisible(NSRange(location: head, length: 0))
        }
    }

    private func clamp(_ selection: TextSelection) -> TextSelection {
        let length = (string as NSString).length
        return TextSelection(anchor: min(max(0, selection.anchor), length), head: min(max(0, selection.head), length),
                             goalColumn: selection.goalColumn)
    }

    /// 回到单个光标（保留第一个）
    func collapseToSingleCursor() {
        guard let first = multiSelections?.first else { return }
        setCursorSelections([first])
    }

    /// 文本被整体替换时清掉多光标和片段会话
    func resetEditingState() {
        snippetSession = nil
        if multiSelections != nil {
            multiSelections = nil
            selectionDidChangeByCursors()
        }
    }

    private func selectionDidChangeByCursors() {
        updateCaretMode()
        setNeedsDisplay(visibleRect)
        delegate?.textViewDidChangeSelection?(Notification(name: NSTextView.didChangeSelectionNotification, object: self))
    }

    /// 正在用鼠标拖选（松开前）
    private(set) var isStillSelecting = false

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        isStillSelecting = stillSelecting
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        if !isApplyingSelection, !hasMarkedText() {
            let native = selectedRanges.map(\.rangeValue)
            if native.count > 1 {
                // 原生的不连续选区（⌘ 拖动）也当作多光标
                multiSelections = MultiCursor.normalize(native.map { TextSelection(range: $0) })
                updateCaretMode()
            } else if multiSelections != nil {
                multiSelections = nil
                updateCaretMode()
            }
        }
        if currentLineColor != nil || indentGuideColors != nil || multiSelections != nil { setNeedsDisplay(visibleRect) }
        if snippetSession != nil {
            // 输入时选区先于 didChangeText 更新，等占位符位置调整完再判断
            DispatchQueue.main.async { [weak self] in self?.endSnippetSessionIfSelectionLeft() }
        }
    }

    /// 光标离开了片段的所有占位符（方向键移走、⌘D 等）时结束跳转
    private func endSnippetSessionIfSelectionLeft() {
        guard let session = snippetSession else { return }
        let ranges = session.tabStops.flatMap(\.ranges)
        let inside = cursorSelections.allSatisfy { selection in
            ranges.contains { selection.range.location >= $0.location && NSMaxRange(selection.range) <= NSMaxRange($0) }
        }
        if !inside {
            snippetSession = nil
            setNeedsDisplay(visibleRect)
        }
    }

    // MARK: - 绘制

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        if let color = currentLineColor {
            color.setFill()
            for lineRect in currentLineRects() where lineRect.intersects(rect) {
                NSBezierPath(rect: lineRect.intersection(rect)).fill()
            }
        }
        drawSelectionInstances(in: rect)
        drawIndentGuides(in: rect)
        drawSnippetPlaceholders(in: rect)
        drawBracketHighlight(in: rect)
        drawFoldPlaceholders(in: rect)
    }

    // MARK: 选中文本的其他实例

    /// 其他实例的底色；nil 时不画
    var selectionInstanceColor: NSColor? {
        didSet { if !selectionInstanceRanges.isEmpty { setNeedsDisplay(visibleRect) } }
    }

    /// 与选中文本相同的其他位置（按位置排序）
    var selectionInstanceRanges: [NSRange] = [] {
        didSet {
            guard oldValue != selectionInstanceRanges else { return }
            setNeedsDisplay(visibleRect)
        }
    }

    private func drawSelectionInstances(in rect: NSRect) {
        guard let color = selectionInstanceColor, !selectionInstanceRanges.isEmpty,
              let layoutManager, let textContainer else { return }
        var bounds = rect
        bounds.origin.x -= textContainerOrigin.x
        bounds.origin.y -= textContainerOrigin.y
        let glyphs = layoutManager.glyphRange(forBoundingRectWithoutAdditionalLayout: bounds, in: textContainer)
        let visible = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        // 二分找到第一个结束在可见区域之后的匹配
        var low = 0, high = selectionInstanceRanges.count
        while low < high {
            let mid = (low + high) / 2
            if NSMaxRange(selectionInstanceRanges[mid]) <= visible.location { low = mid + 1 } else { high = mid }
        }
        let fill = color.withAlphaComponent(color.alphaComponent * 0.6)
        let stroke = color
        for range in selectionInstanceRanges[low...] {
            guard range.location <= NSMaxRange(visible) else { break }
            if folding?.isHidden(range.location) == true { continue }
            let glyphRange = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            // 跨行片段（自动换行）时每段各画一个框
            layoutManager.enumerateEnclosingRects(forGlyphRange: glyphRange, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                                                  in: textContainer) { box, _ in
                let box = box.offsetBy(dx: self.textContainerOrigin.x, dy: self.textContainerOrigin.y).insetBy(dx: -0.5, dy: 0.5)
                guard box.intersects(rect) else { return }
                let path = NSBezierPath(roundedRect: box, xRadius: 3, yRadius: 3)
                fill.setFill()
                path.fill()
                stroke.setStroke()
                path.lineWidth = 1
                path.stroke()
            }
        }
    }

    // MARK: 缩进参考线

    /// 参考线颜色（普通 / 光标所在块）；nil 时不画
    var indentGuideColors: (normal: NSColor, active: NSColor)? {
        didSet { setNeedsDisplay(visibleRect) }
    }

    /// 最近一次画参考线的耗时（毫秒）和行数
    private(set) var lastIndentGuideDraw: (milliseconds: Double, lines: Int) = (0, 0)

    private func drawIndentGuides(in rect: NSRect) {
        guard let colors = indentGuideColors, let layoutManager, let textContainer, let storage = textStorage,
              storage.length > 0 else { return }
        let start = CFAbsoluteTimeGetCurrent()
        let text = storage.mutableString as NSString
        let origin = textContainerOrigin
        let area = rect.intersection(visibleRect).offsetBy(dx: -origin.x, dy: -origin.y)
        guard !area.isEmpty else { return }
        let glyphs = layoutManager.glyphRange(forBoundingRect: area, in: textContainer)
        guard glyphs.length > 0 else { return }
        let characters = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)

        // 涉及的各行（折叠藏起来的行跳过：它们的字形并在折叠头那一行里）
        var lines: [NSRange] = []
        var location = text.lineRange(for: NSRange(location: characters.location, length: 0)).location
        let end = min(NSMaxRange(characters) + 1, text.length)
        while location < end {
            let line = text.lineRange(for: NSRange(location: location, length: 0))
            lines.append(line)
            location = NSMaxRange(line)
        }
        guard !lines.isEmpty else { return }

        let unit = textSource?.indentUnit ?? "\t"
        let indentWidth = unit == "\t" ? tabWidth : max(1, unit.count)
        let levels = IndentGuides.levels(in: text, lines: lines, indentWidth: indentWidth, tabWidth: tabWidth)

        // 光标所在块的那条线（只有一个空光标时）
        var active: (guide: Int, lines: ClosedRange<Int>)?
        let selection = selectedRange()
        if multiSelections == nil, selection.length == 0,
           let caretLine = lines.firstIndex(where: { NSLocationInRange(selection.location, $0) || NSMaxRange($0) == selection.location && $0 == lines.last }) {
            active = IndentGuides.activeGuide(levels: levels, caretLine: caretLine)
        }

        let spaceWidth = (" " as NSString).size(withAttributes: [.font: font ?? NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)]).width
        let columnWidth = spaceWidth * CGFloat(indentWidth)
        let scale = window?.backingScaleFactor ?? 2
        let lineWidth = 1 / scale
        let padding = textContainer.lineFragmentPadding
        for (index, line) in lines.enumerated() where levels[index] > 0 {
            if folding?.isHidden(line.location) == true { continue }
            // 只画在这一行的第一个行片段：自动换行的续行从行首开始排，线会压在字上
            let glyph = layoutManager.glyphIndexForCharacter(at: line.location)
            guard glyph < layoutManager.numberOfGlyphs else { continue }
            let first = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            let top = first.minY + origin.y
            let bottom = first.maxY + origin.y
            guard bottom > rect.minY, top < rect.maxY else { continue }
            for guide in 0..<levels[index] {
                let x = (first.minX + origin.x + padding + CGFloat(guide) * columnWidth) * scale
                let isActive = active.map { $0.guide == guide && $0.lines.contains(index) } ?? false
                (isActive ? colors.active : colors.normal).setFill()
                NSRect(x: floor(x) / scale, y: top, width: lineWidth, height: bottom - top).fill()
            }
        }
        lastIndentGuideDraw = ((CFAbsoluteTimeGetCurrent() - start) * 1000, lines.count)
    }

    /// 字符区间的矩形（视图坐标）
    private func glyphRect(for range: NSRange) -> NSRect? {
        guard let layoutManager, let textContainer, NSMaxRange(range) <= (textStorage?.length ?? 0) else { return nil }
        let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        guard glyphs.length > 0 else { return nil }
        return layoutManager.boundingRect(forGlyphRange: glyphs, in: textContainer)
            .offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
    }

    private func drawBracketHighlight(in rect: NSRect) {
        guard let bracketHighlight else { return }
        let base = bracketHighlight.unmatched ? NSColor.systemRed : (bracketHighlightColor ?? insertionPointColor ?? .textColor)
        for range in bracketHighlight.ranges {
            guard let box = glyphRect(for: range)?.insetBy(dx: -0.5, dy: 1), box.intersects(rect) else { continue }
            let path = NSBezierPath(roundedRect: box, xRadius: 2, yRadius: 2)
            base.withAlphaComponent(bracketHighlight.unmatched ? 0.25 : 0.14).setFill()
            path.fill()
            base.withAlphaComponent(bracketHighlight.unmatched ? 0.6 : 0.4).setStroke()
            path.lineWidth = 1
            path.stroke()
        }
    }

    /// 折叠处的「⋯」占位矩形
    func foldPlaceholderRects() -> [(rect: NSRect, fold: FoldRegion)] {
        guard let folding else { return [] }
        return folding.outermost.compactMap { fold in
            guard var rect = glyphRect(for: NSRange(location: fold.range.location, length: 1)) else { return nil }
            rect.size.width = FoldingController.placeholderWidth
            return (rect.insetBy(dx: 3, dy: 2), fold)
        }
    }

    private func drawFoldPlaceholders(in rect: NSRect) {
        guard folding?.hasFolds == true else { return }
        let color = insertionPointColor ?? .textColor
        let font = NSFont.systemFont(ofSize: max(9, (self.font?.pointSize ?? 13) - 2), weight: .bold)
        for (box, _) in foldPlaceholderRects() where box.intersects(rect) {
            let path = NSBezierPath(roundedRect: box, xRadius: 3, yRadius: 3)
            color.withAlphaComponent(0.12).setFill()
            path.fill()
            color.withAlphaComponent(0.35).setStroke()
            path.lineWidth = 1
            path.stroke()
            let label = "⋯" as NSString
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color.withAlphaComponent(0.7)]
            let size = label.size(withAttributes: attributes)
            label.draw(at: NSPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2), withAttributes: attributes)
        }
    }

    /// 各空光标所在行的矩形（有非空选区时不高亮）
    private func currentLineRects() -> [NSRect] {
        let selections = cursorSelections
        guard !selections.isEmpty, selections.allSatisfy(\.isEmpty) else { return [] }
        var seen = Set<CGFloat>()
        return selections.compactMap { selection in
            guard var rect = lineFragmentRect(at: selection.head), !seen.contains(rect.minY) else { return nil }
            seen.insert(rect.minY)
            rect.origin.x = 0
            rect.size.width = bounds.width
            return rect
        }
    }

    /// 位置所在的行片段矩形（视图坐标）
    private func lineFragmentRect(at location: Int) -> NSRect? {
        guard let layoutManager, let storage = textStorage else { return nil }
        let text = storage.string as NSString
        let location = min(location, text.length)
        var rect: NSRect
        if location == text.length, text.length == 0 || text.character(at: text.length - 1) == 0x0A {
            // 末尾空行
            layoutManager.ensureLayout(forCharacterRange: NSRange(location: max(0, text.length - 1), length: min(1, text.length)))
            rect = layoutManager.extraLineFragmentRect
        } else {
            let glyph = layoutManager.glyphIndexForCharacter(at: location == text.length ? location - 1 : location)
            rect = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        }
        guard rect.height > 0 else { return nil }
        rect.origin.x += textContainerOrigin.x
        rect.origin.y += textContainerOrigin.y
        return rect
    }

    /// 光标竖线的矩形（视图坐标）
    private func caretRect(at location: Int) -> NSRect? {
        guard let layoutManager, let textContainer, let storage = textStorage,
              let lineRect = lineFragmentRect(at: location) else { return nil }
        let text = storage.string as NSString
        let location = min(location, text.length)
        var x: CGFloat
        if location == text.length, text.length == 0 || text.character(at: text.length - 1) == 0x0A {
            x = lineRect.minX + textContainer.lineFragmentPadding
        } else if location == text.length {
            let glyph = layoutManager.glyphIndexForCharacter(at: location - 1)
            x = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer).maxX + textContainerOrigin.x
        } else {
            let glyph = layoutManager.glyphIndexForCharacter(at: location)
            let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            x = fragment.minX + layoutManager.location(forGlyphAt: glyph).x + textContainerOrigin.x
        }
        return NSRect(x: floor(x), y: lineRect.minY, width: 2, height: lineRect.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        drawFocusDimming(in: dirtyRect)
        guard let multiSelections, caretsVisible, window?.isKeyWindow == true, window?.firstResponder === self else { return }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: bounds).addClip()
        (insertionPointColor ?? .textColor).setFill()
        for selection in multiSelections where selection.isEmpty {
            guard let rect = caretRect(at: selection.head), rect.intersects(dirtyRect) else { continue }
            rect.fill()
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    /// 多光标时隐藏原生光标，自己画全部光标并闪烁
    private func updateCaretMode() {
        let isMulti = multiSelections != nil
        if #available(macOS 14.0, *) {
            for case let indicator as NSTextInsertionIndicator in subviews {
                indicator.displayMode = isMulti ? .hidden : .automatic
            }
        }
        if isMulti {
            caretsVisible = true
            if caretTimer == nil {
                let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.caretsVisible.toggle()
                        self.setNeedsDisplay(self.visibleRect)
                    }
                }
                RunLoop.main.add(timer, forMode: .common)
                caretTimer = timer
            }
        } else {
            caretTimer?.invalidate()
            caretTimer = nil
        }
        updateInsertionPointStateAndRestartTimer(true)
    }

    // 不要重写 drawInsertionPoint(in:color:turnedOn:)：重写后系统不再用 NSTextInsertionIndicator，
    // 改为整块重绘文本视图来闪烁光标，GPU 绘制缓存一直占着不释放（打开文件后多占约 100 MB）
    override var shouldDrawInsertionPoint: Bool {
        multiSelections == nil && super.shouldDrawInsertionPoint
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { caretTimer?.invalidate(); caretTimer = nil }
    }

    /// 片段里还没到的占位符画一个淡框，提示 Tab 会跳到哪里
    private func drawSnippetPlaceholders(in rect: NSRect) {
        guard let snippetSession, let layoutManager, let textContainer else { return }
        let color = (insertionPointColor ?? .textColor).withAlphaComponent(0.35)
        color.setStroke()
        for (index, stop) in snippetSession.tabStops.enumerated() where index != snippetSession.current && stop.index != 0 {
            for range in stop.ranges where NSMaxRange(range) <= (string as NSString).length {
                let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
                var box = range.length == 0
                    ? (caretRect(at: range.location) ?? .zero)
                    : layoutManager.boundingRect(forGlyphRange: glyphs, in: textContainer).offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
                guard box.intersects(rect) else { continue }
                box = box.insetBy(dx: -1, dy: 0.5)
                if box.width < 3 { box.size.width = 3 }
                let path = NSBezierPath(roundedRect: box, xRadius: 2, yRadius: 2)
                path.lineWidth = 1
                path.stroke()
            }
        }
    }

    // MARK: - 编辑跟踪

    override func shouldChangeText(inRanges affectedRanges: [NSValue], replacementStrings: [String]?) -> Bool {
        let allowed = super.shouldChangeText(inRanges: affectedRanges, replacementStrings: replacementStrings)
        if allowed, let replacementStrings, replacementStrings.count == affectedRanges.count {
            pendingChanges = zip(affectedRanges, replacementStrings).map {
                RangeTracking.Change(range: $0.rangeValue, newLength: ($1 as NSString).length)
            }
        }
        return allowed
    }

    override func shouldChangeText(in affectedCharRange: NSRange, replacementString: String?) -> Bool {
        let allowed = super.shouldChangeText(in: affectedCharRange, replacementString: replacementString)
        if allowed, let replacementString {
            pendingChanges = [RangeTracking.Change(range: affectedCharRange, newLength: (replacementString as NSString).length)]
        }
        return allowed
    }

    override func didChangeText() {
        if let changes = pendingChanges {
            pendingChanges = nil
            folding?.adjust(for: changes)
            if undoManager?.isUndoing == true || undoManager?.isRedoing == true {
                snippetSession = nil
            } else {
                snippetSession?.adjust(for: changes)
            }
            // 不是自己的多光标编辑（如输入法组字）时，把其他光标跟着挪
            if !isApplyingSelection, !isComposing, let selections = multiSelections {
                multiSelections = selections.map { selection in
                    let range = RangeTracking.adjust(selection.range, for: changes, growsAtEdges: false)
                    return TextSelection(range: range)
                }
            }
        }
        super.didChangeText()
    }

    /// 补全等外部发起的多处编辑
    func applyEdit(_ edit: MultiCursor.Edit, actionName: String) {
        perform(edit, actionName: actionName)
    }

    // MARK: 单词补全

    /// 补全弹出时由它处理 ↑↓、Tab、回车、Esc
    override func doCommand(by selector: Selector) {
        if completion?.handle(selector) == true { return }
        super.doCommand(by: selector)
    }

    /// ⌥Esc / F5：手动弹出补全
    override func complete(_ sender: Any?) {
        guard let completion else { return super.complete(sender) }
        completion.trigger()
    }

    /// 应用一次多处编辑（一步撤销），然后设置新的光标
    private func perform(_ edit: MultiCursor.Edit, actionName: String) {
        guard isEditable else { NSSound.beep(); return }
        guard !edit.replacements.isEmpty else { setCursorSelections(edit.selections); return }
        isApplyingSelection = true
        let applied = replace(ranges: edit.replacements.map(\.range), with: edit.replacements.map(\.string), actionName: actionName)
        isApplyingSelection = false
        if applied { setCursorSelections(edit.selections) }
    }

    // MARK: - 输入

    /// 回车：沿用当前行缩进，按语言规则多缩进一级，在空括号中间展开成三行
    override func insertNewline(_ sender: Any?) {
        guard let storage = textStorage, !hasMarkedText() else { return super.insertNewline(sender) }
        let rules = EditorSettings.shared.smartIndent ? textSource?.editingRules : nil
        let edit = SmartIndent.newline(in: storage.string as NSString, at: cursorSelections, rules: rules,
                                       indentUnit: textSource?.indentUnit ?? "\t",
                                       continuesLists: textSource?.isMarkdown == true && EditorSettings.shared.continuesMarkdownLists,
                                       breaksTableCells: textSource?.isMarkdown == true)
        perform(edit, actionName: String(localized: "Typing"))
    }

    /// 输入 / 粘贴 / 拖放进来的文本统一为 LF；多光标时在每个光标处输入
    override func insertText(_ string: Any, replacementRange: NSRange) {
        var text: String
        if let plain = string as? String {
            text = plain
        } else if let attributed = string as? NSAttributedString {
            text = attributed.string
        } else {
            return super.insertText(string, replacementRange: replacementRange)
        }
        if text.contains("\r") { text = text.normalizingLineEndings() }
        defer { if !isUnmarking { completion?.didInsert(text) } }

        if !isUnmarking, var selections = multiSelections {
            if hasMarkedText() {
                // 输入法组字结束：组字的那个光标用组字区间，其余光标照常
                let marked = markedRange()
                let index = markedSelectionIndex ?? 0
                // unmarkText 会以组字文本回调 insertText，那一次交给原生处理（文本不变，只结束组字）
                isUnmarking = true
                isApplyingSelection = true
                unmarkText()
                isApplyingSelection = false
                isUnmarking = false
                markedSelectionIndex = nil
                if selections.indices.contains(index) { selections[index] = TextSelection(range: marked) }
            }
            if !isUnmarking, let edit = typingEdit(text, selections: selections) {
                perform(edit, actionName: String(localized: "Typing"))
            } else {
                perform(MultiCursor.insert(text, at: selections), actionName: String(localized: "Typing"))
            }
            return
        }
        // 键盘输入的单个字符：自动补全括号、跳过右括号、减少缩进
        if !isUnmarking, !hasMarkedText(), replacementRange.location == NSNotFound,
           let edit = typingEdit(text, selections: cursorSelections) {
            perform(edit, actionName: String(localized: "Typing"))
            return
        }
        super.insertText(text, replacementRange: replacementRange)
    }

    private func typingEdit(_ text: String, selections: [TextSelection]) -> MultiCursor.Edit? {
        guard text.count == 1, let textSource else { return nil }
        var rules = textSource.editingRules
        if !EditorSettings.shared.smartIndent { rules.decreaseIndent = nil }
        return TypingAssist.insert(text, in: string as NSString, at: selections, rules: rules,
                                   autoPair: Self.autoPairsBrackets, surround: EditorSettings.shared.surroundsSelection,
                                   indentUnit: textSource.indentUnit, tabWidth: tabWidth)
    }

    // MARK: 自动补全括号开关

    static var autoPairsBrackets: Bool { EditorSettings.shared.autoPairsBrackets }

    @objc func toggleAutoPairing(_ sender: Any?) {
        EditorSettings.shared.autoPairsBrackets.toggle()
    }

    @objc func toggleAutoCompletion(_ sender: Any?) {
        EditorSettings.shared.completionEnabled.toggle()
    }

    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        completion?.close()
        guard let selections = multiSelections else {
            return super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
        }
        if !hasMarkedText() {
            // 多光标下开始组字：先只在第一个光标处组字，确认后再写进所有光标
            markedSelectionIndex = 0
            isApplyingSelection = true
            setSelectedRange(selections[0].range)
            isApplyingSelection = false
        }
        let replaced = hasMarkedText() ? markedRange() : selections[markedSelectionIndex ?? 0].range
        let newLength = ((string as? NSAttributedString)?.string ?? string as? String ?? "").utf16.count
        isComposing = true
        super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
        isComposing = false
        // 组字文本改变了长度，其余光标跟着挪
        let change = RangeTracking.Change(range: replaced, newLength: newLength)
        let index = markedSelectionIndex ?? 0
        multiSelections = selections.enumerated().map { offset, selection in
            offset == index ? selection : TextSelection(range: RangeTracking.adjust(selection.range, for: [change], growsAtEdges: false))
        }
    }

    // MARK: 拖入文件夹、图片

    private func acceptsImages(_ pasteboard: NSPasteboard) -> Bool {
        isEditable && textSource?.canInsertImages(from: pasteboard) == true
    }

    /// 从浏览器等处拖来的可能只有图片数据，没有文件
    override var acceptableDragTypes: [NSPasteboard.PasteboardType] { super.acceptableDragTypes + [.png, .tiff] }

    /// 单文件窗口里拖进来的文件夹；项目窗口里不接管，照常处理
    private func droppedFolders(_ info: NSDraggingInfo) -> [URL] {
        guard window?.windowController is DocumentWindowController else { return [] }
        let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                                      options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        // 先让原生处理，拖动时才显示插入位置
        let operation = super.draggingEntered(sender)
        return droppedFolders(sender).isEmpty && !acceptsImages(sender.draggingPasteboard) ? operation : .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let operation = super.draggingUpdated(sender)
        return droppedFolders(sender).isEmpty && !acceptsImages(sender.draggingPasteboard) ? operation : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        if acceptsImages(sender.draggingPasteboard) {
            let location = characterIndexForInsertion(at: convert(sender.draggingLocation, from: nil))
            window?.makeFirstResponder(self)
            setCursorSelections([TextSelection(caret: location)], scroll: false)
            textSource?.insertImages(from: sender.draggingPasteboard)
            return true
        }
        let folders = droppedFolders(sender)
        guard !folders.isEmpty, let controller = window?.windowController as? DocumentWindowController else {
            return super.performDragOperation(sender)
        }
        // 等拖放结束再换窗口
        DispatchQueue.main.async { controller.openDroppedFolders(folders) }
        return true
    }

    override func readSelection(from pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        if type == .string, let string = pboard.string(forType: .string), string.contains("\r") {
            insertText(string, replacementRange: rangeForUserTextChange)
            return true
        }
        return super.readSelection(from: pboard, type: type)
    }

    override func insertTab(_ sender: Any?) {
        if snippetSession != nil {
            if selectionIsInCurrentPlaceholder {
                advanceSnippet(backward: false)
                return
            }
            snippetSession = nil
            setNeedsDisplay(visibleRect)
        }
        if multiSelections == nil, expandSnippetBeforeCaret() { return }
        let unit = textSource?.indentUnit ?? "\t"
        if let multiSelections {
            perform(MultiCursor.insert(unit, at: multiSelections), actionName: String(localized: "Typing"))
            return
        }
        // 用空格缩进时插到下一个制表位
        if unit != "\t", let storage = textStorage {
            let text = storage.string as NSString
            let caret = selectedRange().location
            let lineStart = text.lineRange(for: NSRange(location: caret, length: 0)).location
            var column = 0
            for index in lineStart..<caret {
                column = text.character(at: index) == 0x09 ? (column / tabWidth + 1) * tabWidth : column + 1
            }
            insertText(String(repeating: " ", count: unit.count - column % unit.count), replacementRange: selectedRange())
            return
        }
        super.insertTab(sender)
    }

    override func insertBacktab(_ sender: Any?) {
        if snippetSession != nil, selectionIsInCurrentPlaceholder {
            advanceSnippet(backward: true)
            return
        }
        super.insertBacktab(sender)
    }

    override func cancelOperation(_ sender: Any?) {
        if snippetSession != nil {
            snippetSession = nil
            setNeedsDisplay(visibleRect)
            if multiSelections == nil { return }
        }
        if multiSelections != nil {
            collapseToSingleCursor()
            return
        }
        if let onCancel { return onCancel() }
        super.cancelOperation(sender)
    }

    // MARK: 删除

    override func deleteBackward(_ sender: Any?) {
        defer { completion?.didDelete() }
        // 空的一对括号 / 引号中间退格时两边一起删
        if Self.autoPairsBrackets, !hasMarkedText(), let rules = textSource?.editingRules,
           let edit = TypingAssist.deleteBackward(in: string as NSString, at: cursorSelections, rules: rules) {
            perform(edit, actionName: String(localized: "Delete"))
            return
        }
        multiDelete(MultiCursor.deleteBackward) ?? super.deleteBackward(sender)
    }

    override func deleteForward(_ sender: Any?) {
        multiDelete(MultiCursor.deleteForward) ?? super.deleteForward(sender)
    }

    override func deleteWordBackward(_ sender: Any?) {
        multiDelete(MultiCursor.deleteWordBackward) ?? super.deleteWordBackward(sender)
    }

    override func deleteToBeginningOfLine(_ sender: Any?) {
        multiDelete(MultiCursor.deleteToLineStart) ?? super.deleteToBeginningOfLine(sender)
    }

    /// 多光标时执行删除并返回 ()；单光标时返回 nil 交给原生处理
    private func multiDelete(_ compute: (NSString, [TextSelection]) -> MultiCursor.Edit?) -> Void? {
        guard let multiSelections else { return nil }
        if let edit = compute(string as NSString, multiSelections) { perform(edit, actionName: String(localized: "Delete")) }
        return ()
    }

    // MARK: 拷贝粘贴

    override func copy(_ sender: Any?) {
        guard let multiSelections else { return super.copy(sender) }
        let text = string as NSString
        let pieces = multiSelections.filter { !$0.isEmpty }.map { text.substring(with: $0.range) }
        guard !pieces.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(pieces.joined(separator: "\n"), forType: .string)
    }

    override func cut(_ sender: Any?) {
        guard let multiSelections else { return super.cut(sender) }
        guard multiSelections.contains(where: { !$0.isEmpty }) else { return }
        copy(sender)
        perform(MultiCursor.insert("", at: multiSelections), actionName: String(localized: "Cut"))
    }

    /// 多光标粘贴：剪贴板行数与光标数相同时一行对一个光标，否则每处粘贴全部
    override func paste(_ sender: Any?) {
        if acceptsImages(.general) {
            textSource?.insertImages(from: .general)
            return
        }
        guard let pasted = NSPasteboard.general.string(forType: .string) else { return super.paste(sender) }
        let text = pasted.normalizingLineEndings()
        guard let multiSelections else {
            // 行里已经写好列表、标题、引用符号时，不重复粘贴内容开头的那个
            if isEditable, !hasMarkedText(), textSource?.isMarkdown == true,
               let piece = MarkdownPaste.piece(for: text, in: string as NSString, at: selectedRange()),
               let edit = MultiCursor.makeEdit(pieces: [piece]) {
                return perform(edit, actionName: String(localized: "Paste"))
            }
            return super.paste(sender)
        }
        var lines = text.components(separatedBy: "\n")
        if lines.count > 1, lines.last == "" { lines.removeLast() }
        let pieces = lines.count == multiSelections.count ? lines : Array(repeating: text, count: multiSelections.count)
        perform(MultiCursor.insert(pieces, at: multiSelections), actionName: String(localized: "Paste"))
    }

    // MARK: - 移动

    /// 多光标时移动所有光标；单光标时返回 false 交给原生处理（原生支持折行、双向文本等）
    private func multiMove(_ movement: MultiCursor.Movement, extending: Bool) -> Bool {
        guard let multiSelections else { return false }
        setCursorSelections(MultiCursor.move(multiSelections, movement, in: string as NSString, extending: extending, tabWidth: tabWidth))
        return true
    }

    // MARK: 子词移动（⌃⌥← / ⌃⌥→，加 ⇧ 扩展选区）

    /// 单光标扩展时记下的 anchor / head（NSTextView 只给出范围，不给方向）
    private var subwordSelection: TextSelection?

    @objc func moveSubwordLeft(_ sender: Any?) { moveBySubword(forward: false, extending: false) }
    @objc func moveSubwordRight(_ sender: Any?) { moveBySubword(forward: true, extending: false) }
    @objc func moveSubwordLeftAndModifySelection(_ sender: Any?) { moveBySubword(forward: false, extending: true) }
    @objc func moveSubwordRightAndModifySelection(_ sender: Any?) { moveBySubword(forward: true, extending: true) }

    private func moveBySubword(forward: Bool, extending: Bool) {
        let movement: MultiCursor.Movement = forward ? .subwordRight : .subwordLeft
        if multiMove(movement, extending: extending) { return }
        let range = selectedRange()
        let current: TextSelection
        if let saved = subwordSelection, saved.range == range {
            current = saved
        } else if range.length == 0 {
            current = TextSelection(caret: range.location)
        } else {
            current = forward ? TextSelection(anchor: range.location, head: NSMaxRange(range))
                              : TextSelection(anchor: NSMaxRange(range), head: range.location)
        }
        guard let moved = MultiCursor.move([current], movement, in: string as NSString, extending: extending).first else { return }
        setSelectedRange(moved.range)
        subwordSelection = extending ? moved : nil
        scrollRangeToVisible(NSRange(location: moved.head, length: 0))
    }

    override func moveLeft(_ sender: Any?) { if !multiMove(.left, extending: false) { super.moveLeft(sender) } }
    override func moveRight(_ sender: Any?) { if !multiMove(.right, extending: false) { super.moveRight(sender) } }
    override func moveBackward(_ sender: Any?) { if !multiMove(.left, extending: false) { super.moveBackward(sender) } }
    override func moveForward(_ sender: Any?) { if !multiMove(.right, extending: false) { super.moveForward(sender) } }
    override func moveUp(_ sender: Any?) { if !multiMove(.up, extending: false) { super.moveUp(sender) } }
    override func moveDown(_ sender: Any?) { if !multiMove(.down, extending: false) { super.moveDown(sender) } }
    override func moveWordLeft(_ sender: Any?) { if !multiMove(.wordLeft, extending: false) { super.moveWordLeft(sender) } }
    override func moveWordRight(_ sender: Any?) { if !multiMove(.wordRight, extending: false) { super.moveWordRight(sender) } }
    override func moveWordBackward(_ sender: Any?) { if !multiMove(.wordLeft, extending: false) { super.moveWordBackward(sender) } }
    override func moveWordForward(_ sender: Any?) { if !multiMove(.wordRight, extending: false) { super.moveWordForward(sender) } }
    override func moveToLeftEndOfLine(_ sender: Any?) { if !multiMove(.lineStart, extending: false) { super.moveToLeftEndOfLine(sender) } }
    override func moveToRightEndOfLine(_ sender: Any?) { if !multiMove(.lineEnd, extending: false) { super.moveToRightEndOfLine(sender) } }
    override func moveToBeginningOfLine(_ sender: Any?) { if !multiMove(.lineStart, extending: false) { super.moveToBeginningOfLine(sender) } }
    override func moveToEndOfLine(_ sender: Any?) { if !multiMove(.lineEnd, extending: false) { super.moveToEndOfLine(sender) } }
    override func moveToBeginningOfParagraph(_ sender: Any?) { if !multiMove(.lineStart, extending: false) { super.moveToBeginningOfParagraph(sender) } }
    override func moveToEndOfParagraph(_ sender: Any?) { if !multiMove(.lineEnd, extending: false) { super.moveToEndOfParagraph(sender) } }

    override func moveLeftAndModifySelection(_ sender: Any?) { if !multiMove(.left, extending: true) { super.moveLeftAndModifySelection(sender) } }
    override func moveRightAndModifySelection(_ sender: Any?) { if !multiMove(.right, extending: true) { super.moveRightAndModifySelection(sender) } }
    override func moveBackwardAndModifySelection(_ sender: Any?) { if !multiMove(.left, extending: true) { super.moveBackwardAndModifySelection(sender) } }
    override func moveForwardAndModifySelection(_ sender: Any?) { if !multiMove(.right, extending: true) { super.moveForwardAndModifySelection(sender) } }
    override func moveUpAndModifySelection(_ sender: Any?) { if !multiMove(.up, extending: true) { super.moveUpAndModifySelection(sender) } }
    override func moveDownAndModifySelection(_ sender: Any?) { if !multiMove(.down, extending: true) { super.moveDownAndModifySelection(sender) } }
    override func moveWordLeftAndModifySelection(_ sender: Any?) { if !multiMove(.wordLeft, extending: true) { super.moveWordLeftAndModifySelection(sender) } }
    override func moveWordRightAndModifySelection(_ sender: Any?) { if !multiMove(.wordRight, extending: true) { super.moveWordRightAndModifySelection(sender) } }
    override func moveWordBackwardAndModifySelection(_ sender: Any?) { if !multiMove(.wordLeft, extending: true) { super.moveWordBackwardAndModifySelection(sender) } }
    override func moveWordForwardAndModifySelection(_ sender: Any?) { if !multiMove(.wordRight, extending: true) { super.moveWordForwardAndModifySelection(sender) } }
    override func moveToLeftEndOfLineAndModifySelection(_ sender: Any?) { if !multiMove(.lineStart, extending: true) { super.moveToLeftEndOfLineAndModifySelection(sender) } }
    override func moveToRightEndOfLineAndModifySelection(_ sender: Any?) { if !multiMove(.lineEnd, extending: true) { super.moveToRightEndOfLineAndModifySelection(sender) } }
    override func moveToBeginningOfLineAndModifySelection(_ sender: Any?) { if !multiMove(.lineStart, extending: true) { super.moveToBeginningOfLineAndModifySelection(sender) } }
    override func moveToEndOfLineAndModifySelection(_ sender: Any?) { if !multiMove(.lineEnd, extending: true) { super.moveToEndOfLineAndModifySelection(sender) } }
    override func moveParagraphBackwardAndModifySelection(_ sender: Any?) { if !multiMove(.lineStart, extending: true) { super.moveParagraphBackwardAndModifySelection(sender) } }
    override func moveParagraphForwardAndModifySelection(_ sender: Any?) { if !multiMove(.lineEnd, extending: true) { super.moveParagraphForwardAndModifySelection(sender) } }

    // MARK: - 添加光标的命令

    /// ⌘D：没有选中文本时选中光标所在的词；已选中时再选中下一处相同文本
    @objc func selectNextOccurrence(_ sender: Any?) {
        let text = string as NSString
        let selections = cursorSelections
        if selections.allSatisfy(\.isEmpty) {
            let words = selections.compactMap { MultiCursor.wordRange(at: $0.head, in: text) }
            guard !words.isEmpty else { NSSound.beep(); return }
            expandedWord = words.first
            setCursorSelections(words.map { TextSelection(range: $0) })
            return
        }
        if selections.count == 1, selections[0].range != expandedWord { expandedWord = nil }
        guard let last = selections.last(where: { !$0.isEmpty }) else { return }
        let needle = text.substring(with: last.range)
        // 从最后加入的那个（最靠后的）之后找
        let after = selections.map { NSMaxRange($0.range) }.max() ?? NSMaxRange(last.range)
        guard let next = MultiCursor.nextOccurrence(of: needle, in: text, after: after,
                                                    excluding: selections.map(\.range), wholeWord: expandedWord != nil) else {
            NSSound.beep()
            return
        }
        setCursorSelections(selections + [TextSelection(range: next)], scroll: false)
        scrollRangeToVisible(next)
    }

    /// 选中全部相同文本
    @objc func selectAllOccurrences(_ sender: Any?) {
        let text = string as NSString
        var selections = cursorSelections
        if selections.allSatisfy(\.isEmpty) {
            guard let word = selections.first.flatMap({ MultiCursor.wordRange(at: $0.head, in: text) }) else { NSSound.beep(); return }
            selections = [TextSelection(range: word)]
            expandedWord = word
        } else if selections.count == 1, selections[0].range != expandedWord {
            expandedWord = nil
        }
        guard let first = selections.first(where: { !$0.isEmpty }) else { return }
        let needle = text.substring(with: first.range)
        var found = selections.map(\.range)
        var location = 0
        while let next = MultiCursor.nextOccurrence(of: needle, in: text, after: location, excluding: found, wholeWord: expandedWord != nil),
              next.location >= location {
            found.append(next)
            location = NSMaxRange(next)
        }
        setCursorSelections(found.map { TextSelection(range: $0) }, scroll: false)
    }

    @objc func addCursorAbove(_ sender: Any?) {
        setCursorSelections(MultiCursor.addCursor(cursorSelections, below: false, in: string as NSString, tabWidth: tabWidth))
    }

    @objc func addCursorBelow(_ sender: Any?) {
        setCursorSelections(MultiCursor.addCursor(cursorSelections, below: true, in: string as NSString, tabWidth: tabWidth))
    }

    /// ⇧⌘L：把选区拆成每行一个
    @objc func splitSelectionIntoLines(_ sender: Any?) {
        let selections = cursorSelections
        guard selections.contains(where: { !$0.isEmpty }) else { NSSound.beep(); return }
        setCursorSelections(MultiCursor.splitIntoLines(selections, in: string as NSString), scroll: false)
    }

    @objc func singleCursor(_ sender: Any?) {
        collapseToSingleCursor()
    }

    // MARK: - 鼠标：⌥ 拖动列选择、⌥⌘ 点击加减光标

    override func mouseDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.option), flags.contains(.command), !flags.contains(.shift) {
            toggleCursor(at: convert(event.locationInWindow, from: nil))
            return
        }
        if flags.contains(.option), !flags.contains(.command), !flags.contains(.shift), !flags.contains(.control) {
            trackColumnSelection(from: event)
            return
        }
        let point = convert(event.locationInWindow, from: nil)
        if let hit = foldPlaceholderRects().first(where: { $0.rect.contains(point) }) {
            folding?.unfold(hit.fold)
            return
        }
        snippetSession = nil
        // ⌘ 点击 [[文件名]] 打开它
        if flags.intersection([.command, .shift, .option, .control]) == .command, event.clickCount == 1,
           textSource?.openWikiLink(at: characterIndexForInsertion(at: point)) == true { return }
        super.mouseDown(with: event)
    }

    // MARK: 右键菜单

    private static let formatItemIdentifier = NSUserInterfaceItemIdentifier("FlaxMarkdownFormat")

    /// Markdown 文档的右键菜单里加上「格式」
    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event)
        // 系统可能每次返回同一个菜单
        if let menu, let old = menu.items.first(where: { $0.identifier == Self.formatItemIdentifier }) { menu.removeItem(old) }
        guard let menu, isEditable, textSource?.isMarkdown == true else { return menu }
        let item = NSMenuItem(title: String(localized: "Format"), action: nil, keyEquivalent: "")
        item.identifier = Self.formatItemIdentifier
        item.submenu = MainMenu.markdownFormatMenu(title: item.title, showsShortcuts: false)
        let paste = menu.items.firstIndex { $0.action == #selector(paste(_:)) }
        menu.insertItem(item, at: paste.map { $0 + 1 } ?? 0)
        return menu
    }

    private func toggleCursor(at point: NSPoint) {
        window?.makeFirstResponder(self)
        let location = characterIndexForInsertion(at: point)
        var selections = cursorSelections
        if selections.count > 1, let index = selections.firstIndex(where: { $0.isEmpty && $0.head == location }) {
            selections.remove(at: index)
        } else {
            selections.append(TextSelection(caret: location))
        }
        setCursorSelections(selections, scroll: false)
    }

    private func trackColumnSelection(from event: NSEvent) {
        window?.makeFirstResponder(self)
        snippetSession = nil
        let start = columnPosition(for: event)
        let text = string as NSString
        func select(to end: (location: Int, column: Int)) {
            let selections = MultiCursor.columnSelection(in: text, anchorLine: start.location, anchorColumn: start.column,
                                                         headLine: end.location, headColumn: end.column, tabWidth: tabWidth)
            setCursorSelections(selections, scroll: false)
        }
        select(to: start)
        while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            if next.type == .leftMouseUp { break }
            autoscroll(with: next)
            select(to: columnPosition(for: next))
        }
    }

    /// 鼠标位置对应的（行内任一位置, 显示列）；超出行尾的部分按空格宽度折算成虚拟列
    private func columnPosition(for event: NSEvent) -> (location: Int, column: Int) {
        let point = convert(event.locationInWindow, from: nil)
        let location = characterIndexForInsertion(at: point)
        let text = string as NSString
        var column = MultiCursor.displayColumn(of: location, in: text, tabWidth: tabWidth)
        if location == MultiCursor.lineContentEnd(text, containing: location), let rect = caretRect(at: location) {
            let spaceWidth = max(1, (" " as NSString).size(withAttributes: [.font: font ?? NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)]).width)
            column += max(0, Int(((point.x - rect.minX) / spaceWidth).rounded()))
        }
        return (location, column)
    }

    // MARK: - 代码片段

    /// 插入片段：替换 range（默认为当前选区，选中的文本作为 ${SELECTION}），然后进入占位符跳转
    func insertSnippet(_ snippet: Snippet, replacing range: NSRange? = nil) {
        guard isEditable, let storage = textStorage else { NSSound.beep(); return }
        if multiSelections != nil { collapseToSingleCursor() }
        snippetSession = nil
        let text = storage.string as NSString
        let target = range ?? selectedRange()
        let selected = range == nil ? text.substring(with: target) : ""

        // 续行补上插入处所在行的缩进
        let lineStart = text.lineRange(for: NSRange(location: target.location, length: 0)).location
        var indentEnd = lineStart
        while indentEnd < target.location, [0x20, 0x09].contains(text.character(at: indentEnd)) { indentEnd += 1 }
        let indent = text.substring(with: NSRange(location: lineStart, length: indentEnd - lineStart))

        var variables = textSource?.snippetVariables() ?? [:]
        variables["SELECTION"] = selected
        let expanded = SnippetParser.expand(snippet.body, indent: indent,
                                            indentUnit: textSource?.indentUnit ?? "\t",
                                            variables: variables)
        guard replace(ranges: [target], with: [expanded.text], actionName: String(localized: "Insert Snippet")) else { return }
        let session = SnippetSession(expanded: expanded, offset: target.location)
        if session.hasPlaceholders {
            snippetSession = session
            selectCurrentPlaceholder()
        } else {
            setCursorSelections(session.currentRanges.map { TextSelection(range: $0) })
        }
    }

    /// 光标前是某个片段的前缀时展开它
    private func expandSnippetBeforeCaret() -> Bool {
        let selection = selectedRange()
        guard selection.length == 0, let textSource else { return false }
        let text = string as NSString
        let lineStart = text.lineRange(for: NSRange(location: selection.location, length: 0)).location
        let before = text.substring(with: NSRange(location: lineStart, length: selection.location - lineStart))
        guard let snippet = textSource.snippet(matchingTextBefore: before) else { return false }
        let prefixLength = (snippet.prefix as NSString).length
        insertSnippet(snippet, replacing: NSRange(location: selection.location - prefixLength, length: prefixLength))
        return true
    }

    private var selectionIsInCurrentPlaceholder: Bool {
        guard let snippetSession else { return false }
        return cursorSelections.allSatisfy { snippetSession.contains($0.range) }
    }

    private func advanceSnippet(backward: Bool) {
        guard var session = snippetSession else { return }
        if session.advance(backward: backward) {
            snippetSession = session
            selectCurrentPlaceholder()
        } else if !backward {
            snippetSession = nil
            setNeedsDisplay(visibleRect)
        }
    }

    /// 选中当前占位符（编号相同的几处一起选中，成为多光标）；到 $0 时结束跳转
    private func selectCurrentPlaceholder() {
        guard let session = snippetSession else { return }
        let ranges = session.currentRanges
        if session.isAtEnd { snippetSession = nil }
        setCursorSelections(ranges.map { TextSelection(range: $0) })
        setNeedsDisplay(visibleRect)
    }

    // MARK: - 菜单校验

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(selectNextOccurrence(_:)), #selector(selectAllOccurrences(_:)),
             #selector(addCursorAbove(_:)), #selector(addCursorBelow(_:)):
            return (textStorage?.length ?? 0) > 0
        case #selector(splitSelectionIntoLines(_:)):
            return cursorSelections.contains { !$0.isEmpty }
        case #selector(singleCursor(_:)):
            return multiSelections != nil
        case #selector(toggleAutoPairing(_:)):
            (item as? NSMenuItem)?.state = Self.autoPairsBrackets ? .on : .off
            return true
        case #selector(toggleAutoCompletion(_:)):
            (item as? NSMenuItem)?.state = EditorSettings.shared.completionEnabled ? .on : .off
            return true
        case #selector(paste(_:)):
            // 剪贴板里只有图片时原生会禁用「粘贴」
            return acceptsImages(.general) || super.validateUserInterfaceItem(item)
        default:
            return super.validateUserInterfaceItem(item)
        }
    }
}

/// 编辑器给文本视图提供的语言相关信息
protocol EditorTextSource: AnyObject {
    /// 当前语言的配对与缩进规则（纯文本为 EditingRules.plainText）
    var editingRules: EditingRules { get }
    var isMarkdown: Bool { get }
    /// 打开 location 处的 [[文件名]] 链接；那里不是链接时返回 false
    func openWikiLink(at location: Int) -> Bool
    /// 剪贴板 / 拖放内容能否作为图片插入（只有 Markdown 文档能）
    func canInsertImages(from pasteboard: NSPasteboard) -> Bool
    /// 把图片存到文档旁边，并在当前光标处插入链接
    func insertImages(from pasteboard: NSPasteboard)
    /// 文档的缩进单位（制表符或若干空格）
    var indentUnit: String { get }
    /// 制表符显示的列数
    var tabWidth: Int { get }
    /// 光标前同一行的文本以某个片段前缀结尾时返回该片段
    func snippet(matchingTextBefore text: String) -> Snippet?
    /// 片段变量（不含 SELECTION）
    func snippetVariables() -> [String: String]
}
