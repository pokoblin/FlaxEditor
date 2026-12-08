import AppKit
import EditorCore

/// 粘性滚动：浮在编辑区顶部，显示当前所在的函数、类型、标题等的首行（带行号），点击跳过去。
///
/// 放在滚动视图里、剪裁视图之上；首行用文本视图同一个 layoutManager 画（颜色、字体与正文一致）。
final class StickyScrollView: NSView {
    static let maxRows = 5

    private weak var textView: NSTextView?
    private weak var ruler: LineNumberRulerView?
    /// 当前固定的块，由外到内
    private(set) var headers: [StickyScroll.Block] = []
    private var rowHeight: CGFloat = 0

    var backgroundColor: NSColor = .textBackgroundColor { didSet { needsDisplay = true } }
    var separatorColor: NSColor = .separatorColor { didSet { needsDisplay = true } }
    /// 点了某一行
    var onSelect: ((StickyScroll.Block, Int) -> Void)?

    init(textView: NSTextView, ruler: LineNumberRulerView) {
        self.textView = textView
        self.ruler = ruler
        super.init(frame: .zero)
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    /// 按当前滚动位置重新计算要固定的行，调整位置和高度
    func update(blocks: [StickyScroll.Block], lineIndex: LineIndex, enabled: Bool) {
        guard enabled, !blocks.isEmpty, let textView, let layoutManager = textView.layoutManager,
              let container = textView.textContainer, let scrollView = superview as? NSScrollView,
              layoutManager.numberOfGlyphs > 0 else {
            return setHeaders([], height: 0)
        }
        let length = (textView.string as NSString).length
        let visible = textView.visibleRect
        let origin = textView.textContainerOrigin
        // 行高取顶端那一行的行片段
        let topGlyph = layoutManager.glyphIndex(for: NSPoint(x: 0, y: visible.minY - origin.y + 1), in: container)
        let height = layoutManager.lineFragmentRect(forGlyphAt: topGlyph, effectiveRange: nil).height
        guard height > 0 else { return setHeaders([], height: 0) }
        // 最多占可见高度的三分之一
        let maxRows = max(0, min(Self.maxRows, Int(visible.height / 3 / height)))
        let shown = StickyScroll.headers(blocks: blocks, maxCount: maxRows) { row in
            let y = visible.minY - origin.y + CGFloat(row) * height + 1
            guard y < visible.maxY - origin.y else { return nil }
            let glyph = layoutManager.glyphIndex(for: NSPoint(x: 0, y: y), in: container)
            let location = layoutManager.characterIndexForGlyph(at: glyph)
            return lineIndex.start(ofLine: lineIndex.line(at: min(location, length)))
        }.filter { $0.lineStart < length }

        // 盖住剪裁视图顶端（和行号栏）
        let clip = scrollView.contentView.frame
        let left = scrollView.rulersVisible && scrollView.hasVerticalRuler ? (ruler?.frame.minX ?? clip.minX) : clip.minX
        let totalHeight = CGFloat(shown.count) * height
        let top = scrollView.isFlipped ? clip.minY : clip.maxY - totalHeight
        frame = NSRect(x: left, y: top, width: clip.maxX - left, height: totalHeight)
        rowHeight = height
        setHeaders(shown, height: totalHeight)
    }

    private func setHeaders(_ shown: [StickyScroll.Block], height: CGFloat) {
        let changed = shown != headers
        headers = shown
        isHidden = shown.isEmpty
        if changed { window?.invalidateCursorRects(for: self) }
        // 横向滚动、重新上色后内容也会变，总是重画
        needsDisplay = true
    }

    // MARK: 绘制

    override func draw(_ dirtyRect: NSRect) {
        backgroundColor.setFill()
        bounds.fill()
        guard let textView, let layoutManager = textView.layoutManager, !headers.isEmpty else { return }
        let length = (textView.string as NSString).length
        let rulerWidth = rulerVisibleWidth
        let containerOrigin = convert(textView.textContainerOrigin, from: textView)

        for (row, header) in headers.enumerated() where header.lineStart < length {
            let rowY = CGFloat(row) * rowHeight
            var fragmentGlyphs = NSRange()
            let glyph = layoutManager.glyphIndexForCharacter(at: header.lineStart)
            let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: &fragmentGlyphs)
            // 正文：只画这一行的第一个行片段，不画到行号栏上
            NSGraphicsContext.saveGraphicsState()
            NSRect(x: rulerWidth, y: rowY, width: bounds.width - rulerWidth, height: rowHeight).clip()
            layoutManager.drawGlyphs(forGlyphRange: fragmentGlyphs,
                                     at: NSPoint(x: containerOrigin.x, y: rowY - fragment.minY))
            NSGraphicsContext.restoreGraphicsState()
            drawLineNumber(for: header.lineStart, row: row, width: rulerWidth)
        }
        separatorColor.setFill()
        NSRect(x: 0, y: bounds.maxY - 1, width: bounds.width, height: 1).fill()
    }

    private var rulerVisibleWidth: CGFloat {
        guard let scrollView = superview as? NSScrollView, scrollView.rulersVisible, scrollView.hasVerticalRuler,
              let ruler else { return 0 }
        return ruler.ruleThickness
    }

    private func drawLineNumber(for location: Int, row: Int, width: CGFloat) {
        guard width > 0, let ruler else { return }
        let line = ruler.lineIndex.line(at: location)
        let label = String(line + 1) as NSString
        let attributes: [NSAttributedString.Key: Any] = [.font: ruler.font, .foregroundColor: ruler.textColor]
        let size = label.size(withAttributes: attributes)
        let fontHeight = ruler.font.ascender - ruler.font.descender
        let rightPadding = 6 + LineNumberRulerView.foldColumnWidth
        label.draw(at: NSPoint(x: width - rightPadding - size.width,
                               y: CGFloat(row) * rowHeight + (min(rowHeight, fontHeight * 1.6) - fontHeight) / 2),
                   withAttributes: attributes)
    }

    // MARK: 点击

    override func resetCursorRects() {
        if !headers.isEmpty { addCursorRect(bounds, cursor: .pointingHand) }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard rowHeight > 0 else { return }
        let row = Int(point.y / rowHeight)
        guard headers.indices.contains(row) else { return }
        onSelect?(headers[row], row)
    }
}
