import AppKit
import EditorCore

/// 左侧行号栏（TextKit 1）
final class LineNumberRulerView: NSRulerView {
    var lineIndex: LineIndex {
        get { storedLineIndex }
        set {
            let oldCount = storedLineIndex.count
            storedLineIndex = newValue
            if oldCount != newValue.count { updateThickness() }
            needsDisplay = true
        }
    }
    private var storedLineIndex = LineIndex()

    /// 放掉手上的行索引副本：编辑器原地增量更新它的那份时不必整组复制（写时复制）
    func releaseLineIndex() { storedLineIndex = LineIndex() }

    var font: NSFont = .monospacedDigitSystemFont(ofSize: 10.5, weight: .regular) {
        didSet { updateThickness(); needsDisplay = true }
    }
    var textColor: NSColor = .tertiaryLabelColor { didSet { needsDisplay = true } }
    var currentTextColor: NSColor = .secondaryLabelColor { didSet { needsDisplay = true } }
    var backgroundColor: NSColor = .textBackgroundColor { didSet { needsDisplay = true } }

    private var textView: NSTextView? { clientView as? NSTextView }

    /// 代码折叠：行号右侧画折叠三角，点击折叠 / 展开；被折叠的行不画行号
    weak var folding: FoldingController? {
        didSet { updateThickness() }
    }
    static let foldColumnWidth: CGFloat = 12

    /// Git 改动标记：开启时行号栏最左侧多出一窄条
    var showsGitColumn = false {
        didSet { if showsGitColumn != oldValue { updateThickness(); needsDisplay = true } }
    }
    var gitMarks: GitGutterMarks? { didSet { if gitMarks != oldValue { needsDisplay = true } } }
    var gitColors = (added: NSColor.systemGreen, modified: NSColor.systemBlue, deleted: NSColor.systemRed) {
        didSet { needsDisplay = true }
    }
    static let gitColumnWidth: CGFloat = 4
    /// 点了某一行的 Git 标记（参数为行号，0 起）
    var onGitMarkClick: ((Int) -> Void)?

    /// 某一行在行号栏里的矩形（弹出差异浮层时定位）
    func rect(forLine line: Int) -> NSRect? {
        guard let textView, let layoutManager = textView.layoutManager, line < lineIndex.count else { return nil }
        let start = lineIndex.start(ofLine: line)
        let length = textView.textStorage?.length ?? 0
        let fragment: NSRect
        if start < length {
            fragment = layoutManager.lineFragmentRect(forGlyphAt: layoutManager.glyphIndexForCharacter(at: start), effectiveRange: nil)
        } else {
            fragment = layoutManager.extraLineFragmentRect
        }
        let y = convert(NSPoint(x: 0, y: fragment.minY + textView.textContainerOrigin.y), from: textView).y
        return NSRect(x: 0, y: y, width: ruleThickness, height: max(fragment.height, 1))
    }

    init(textView: NSTextView, scrollView: NSScrollView) {
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        clientView = textView
        // macOS 14 起 NSView 默认不裁剪到 bounds，背景填充会盖住右侧的文本区
        clipsToBounds = true
        updateThickness()
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    private func updateThickness() {
        let digits = max(3, String(lineIndex.count).count)
        let digitWidth = ("8" as NSString).size(withAttributes: [.font: font]).width
        let thickness = ceil(digitWidth * CGFloat(digits) + 14 + (folding == nil ? 0 : Self.foldColumnWidth)
                             + (showsGitColumn ? Self.gitColumnWidth : 0))
        if abs(ruleThickness - thickness) > 0.5 { ruleThickness = thickness }
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        backgroundColor.setFill()
        rect.intersection(bounds).fill()

        guard let textView, let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer, let storage = textView.textStorage else { return }

        let length = storage.length
        let visibleRect = textView.visibleRect
        let glyphRange = layoutManager.glyphRange(forBoundingRect: visibleRect, in: textContainer)
        let charRange = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)

        let currentLine = textView.selectedRanges.count == 1 && textView.selectedRange().length == 0
            ? lineIndex.line(at: textView.selectedRange().location) : -1
        let fontHeight = font.ascender - font.descender
        let foldWidth = folding == nil ? 0 : Self.foldColumnWidth
        let rightPadding: CGFloat = 6 + foldWidth

        var line = lineIndex.line(at: charRange.location)
        while line < lineIndex.count {
            let start = lineIndex.start(ofLine: line)
            if start > NSMaxRange(charRange) { break }
            // 前一个换行被折叠隐藏的行不显示，直接跳到折叠之后
            if start > 0, let hidden = folding?.hiddenRange(containing: start - 1) {
                let next = lineIndex.line(at: NSMaxRange(hidden))
                line = max(line + 1, next + (lineIndex.start(ofLine: next) <= NSMaxRange(hidden) ? 1 : 0))
                continue
            }

            let fragment: NSRect
            if start < length {
                let glyph = layoutManager.glyphIndexForCharacter(at: start)
                fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            } else {
                fragment = layoutManager.extraLineFragmentRect
                if fragment.height == 0 { break }
            }

            let y = convert(NSPoint(x: 0, y: fragment.minY + textView.textContainerOrigin.y), from: textView).y
            if y > bounds.maxY { break }

            if showsGitColumn, let gitMarks {
                drawGitMarks(gitMarks, line: line, lineStart: start, top: y, firstFragment: fragment,
                             layoutManager: layoutManager, textView: textView)
            }

            let label = String(line + 1) as NSString
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: line == currentLine ? currentTextColor : textColor,
            ]
            let size = label.size(withAttributes: attributes)
            let point = NSPoint(
                x: ruleThickness - rightPadding - size.width,
                y: y + (min(fragment.height, fontHeight * 1.6) - fontHeight) / 2
            )
            label.draw(at: point, withAttributes: attributes)
            if let folding, folding.region(headerStart: start) != nil {
                drawFoldMarker(folded: folding.isFolded(headerStart: start),
                               in: NSRect(x: ruleThickness - foldWidth - 1, y: y, width: foldWidth,
                                          height: min(fragment.height, fontHeight * 1.6)))
            }
            line += 1
        }
    }

    /// 一行的 Git 标记：新增 / 修改画竖条（自动换行的行占满各段），删除画在行与行之间的小三角。
    /// 折叠起来的块在首行画里面最显眼的一种。
    private func drawGitMarks(_ marks: GitGutterMarks, line: Int, lineStart: Int, top: CGFloat, firstFragment: NSRect,
                              layoutManager: NSLayoutManager, textView: NSTextView) {
        // 这一行最后一个字符所在的那段决定竖条的下沿
        var bottom = top + firstFragment.height
        let length = textView.textStorage?.length ?? 0
        let nextStart = line + 1 < lineIndex.count ? lineIndex.start(ofLine: line + 1) : length
        if nextStart - 1 > lineStart, nextStart - 1 < length {
            let last = layoutManager.lineFragmentRect(forGlyphAt: layoutManager.glyphIndexForCharacter(at: nextStart - 1),
                                                      effectiveRange: nil)
            bottom = max(bottom, top + (last.maxY - firstFragment.minY))
        }

        var kind = marks.kind(ofLine: line)
        var deletedInside = false
        if let folding, folding.isFolded(headerStart: lineStart), let fold = folding.hiddenRange(containing: nextStart) {
            let lastHidden = lineIndex.line(at: NSMaxRange(fold))
            if lastHidden > line, let inside = marks.strongestKind(in: (line + 1)...lastHidden) {
                if inside == .deleted { deletedInside = true } else if kind == nil || inside == .modified { kind = inside }
            }
        }
        if let kind, kind != .deleted {
            (kind == .added ? gitColors.added : gitColors.modified).setFill()
            NSRect(x: 1, y: top, width: 3, height: max(2, bottom - top)).fill()
        }
        if marks.deletions.contains(line), kind != .modified { drawDeletionMarker(at: top) }
        // 删在折叠起来的块里，或删在文件末尾（最后一行后面没有换行）：画在这一行下沿
        if (deletedInside && kind == nil) || (line == lineIndex.count - 1 && marks.deletions.contains(line + 1)) {
            drawDeletionMarker(at: bottom)
        }
    }

    private func drawDeletionMarker(at y: CGFloat) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 0, y: y - 3.5))
        path.line(to: NSPoint(x: 5, y: y))
        path.line(to: NSPoint(x: 0, y: y + 3.5))
        path.close()
        gitColors.deleted.setFill()
        path.fill()
    }

    /// 行号栏里 point 所在的行（点在最后一行下面时为 nil）
    private func line(at point: NSPoint) -> Int? {
        guard let textView, let layoutManager = textView.layoutManager, let container = textView.textContainer else { return nil }
        let y = convert(point, to: textView).y - textView.textContainerOrigin.y
        let length = textView.textStorage?.length ?? 0
        if layoutManager.extraLineFragmentRect.height > 0, y >= layoutManager.extraLineFragmentRect.minY,
           y < layoutManager.extraLineFragmentRect.maxY {
            return lineIndex.count - 1
        }
        guard layoutManager.numberOfGlyphs > 0 else { return nil }
        let glyph = layoutManager.glyphIndex(for: NSPoint(x: 0, y: y), in: container)
        let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        guard y >= fragment.minY - 4, y < fragment.maxY + 4 else { return nil }
        return lineIndex.line(at: min(layoutManager.characterIndexForGlyph(at: glyph), length))
    }

    /// 折叠三角：展开时向下，折叠后向右
    private func drawFoldMarker(folded: Bool, in rect: NSRect) {
        let size: CGFloat = 6
        let center = NSPoint(x: rect.midX, y: rect.midY)
        let path = NSBezierPath()
        if folded {
            path.move(to: NSPoint(x: center.x - size * 0.35, y: center.y - size / 2))
            path.line(to: NSPoint(x: center.x + size * 0.5, y: center.y))
            path.line(to: NSPoint(x: center.x - size * 0.35, y: center.y + size / 2))
        } else {
            path.move(to: NSPoint(x: center.x - size / 2, y: center.y - size * 0.35))
            path.line(to: NSPoint(x: center.x + size / 2, y: center.y - size * 0.35))
            path.line(to: NSPoint(x: center.x, y: center.y + size * 0.5))
        }
        path.close()
        (folded ? currentTextColor : textColor).setFill()
        path.fill()
    }

    // MARK: 点击折叠栏

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if showsGitColumn, gitMarks?.isEmpty == false, point.x <= Self.gitColumnWidth + 3, let line = line(at: point) {
            onGitMarkClick?(line)
            return
        }
        guard let folding, let textView, let layoutManager = textView.layoutManager, let container = textView.textContainer,
              point.x >= ruleThickness - Self.foldColumnWidth - 2 else { return super.mouseDown(with: event) }
        let textPoint = convert(point, to: textView)
        let y = textPoint.y - textView.textContainerOrigin.y
        guard layoutManager.numberOfGlyphs > 0 else { return }
        let glyph = layoutManager.glyphIndex(for: NSPoint(x: 0, y: y), in: container)
        let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        guard y >= fragment.minY, y < fragment.maxY else { return }
        let location = layoutManager.characterIndexForGlyph(at: glyph)
        let lineStart = lineIndex.start(ofLine: lineIndex.line(at: location))
        guard folding.region(headerStart: lineStart) != nil else { return }
        folding.toggle(headerStart: lineStart)
    }
}
