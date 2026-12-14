import AppKit
import EditorCore

/// 编辑器的布局管理器：在字形之后画不可见字符（空格 · 制表符 → 换行 ¬ 等）的淡色符号
/// TextKit 的布局管理器不属于主线程（类本身不隔离），画字形时在主线程上，用到折叠状态时再确认
nonisolated final class EditorLayoutManager: NSLayoutManager {
    var showsInvisibles = false {
        didSet { if showsInvisibles != oldValue { invalidateDisplayForAllText() } }
    }
    var invisiblesColor: NSColor = .tertiaryLabelColor {
        didSet {
            symbolCache = [:]
            if showsInvisibles { invalidateDisplayForAllText() }
        }
    }
    var invisiblesFont: NSFont = .monospacedSystemFont(ofSize: 12, weight: .regular) {
        didSet { symbolCache = [:] }
    }
    /// 隐藏字符（零宽、不换行空格、控制字符等）画醒目的标记；零宽字符的宽度由 FoldingController 留出
    var marksHiddenCharacters = false {
        didSet { if marksHiddenCharacters != oldValue { invalidateDisplayForAllText() } }
    }
    var hiddenCharacterColor: NSColor = .systemOrange {
        didSet { if marksHiddenCharacters { invalidateDisplayForAllText() } }
    }
    /// 折叠隐藏的字符不画
    nonisolated(unsafe) weak var folding: FoldingController?

    private var symbolCache: [String: NSAttributedString] = [:]

    private func invalidateDisplayForAllText() {
        guard let storage = textStorage else { return }
        invalidateDisplay(forCharacterRange: NSRange(location: 0, length: storage.length))
    }

    override func drawGlyphs(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawGlyphs(forGlyphRange: glyphsToShow, at: origin)
        guard showsInvisibles || marksHiddenCharacters, let storage = textStorage else { return }
        let characterRange = self.characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        let text = storage.string as NSString
        if marksHiddenCharacters { drawHiddenCharacterMarks(HiddenCharacter.scan(text, in: characterRange), at: origin) }
        guard showsInvisibles else { return }
        for (characterIndex, kind) in Invisible.scan(text, in: characterRange) {
            if marksHiddenCharacters, kind == .noBreakSpace { continue }
            if isFolded(characterIndex) { continue }
            let glyph = glyphIndexForCharacter(at: characterIndex)
            guard glyph < numberOfGlyphs else { continue }
            let lineRect = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil, withoutAdditionalLayout: true)
            guard !lineRect.isEmpty else { continue }
            let position = location(forGlyphAt: glyph)
            let symbol = attributedSymbol(kind.symbol)
            let size = symbol.size()
            var x = lineRect.minX + position.x + origin.x
            if kind == .space || kind == .noBreakSpace {
                // 空格符号放在空格宽度的中间
                let width = boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer(forGlyphAt: glyph, effectiveRange: nil)!).width
                x += max(0, (width - size.width) / 2)
            }
            // 按行片段居中计算基线（空行的换行符拿不到调整过的基线）
            let natural = defaultLineHeight(for: invisiblesFont)
            let top = lineRect.minY + origin.y + max(0, (lineRect.height - natural) / 2)
            let baseline = top + defaultBaselineOffset(for: invisiblesFont)
            symbol.draw(at: NSPoint(x: x, y: baseline - invisiblesFont.ascender))
        }
    }

    /// 隐藏字符处画一个带描边的小色块
    private func drawHiddenCharacterMarks(_ locations: [Int], at origin: NSPoint) {
        guard !locations.isEmpty else { return }
        let fill = hiddenCharacterColor.withAlphaComponent(0.35), stroke = hiddenCharacterColor.withAlphaComponent(0.9)
        for characterIndex in locations where !isFolded(characterIndex) {
            let glyph = glyphIndexForCharacter(at: characterIndex)
            guard glyph < numberOfGlyphs, let container = textContainer(forGlyphAt: glyph, effectiveRange: nil) else { continue }
            let lineRect = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil, withoutAdditionalLayout: true)
            guard !lineRect.isEmpty else { continue }
            let box = boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
            guard box.width > 0.5 else { continue }
            // 竖直方向按字体行高在行片段里居中，避开行高倍数多出的空白
            let height = min(lineRect.height, defaultLineHeight(for: invisiblesFont))
            let rect = NSRect(x: box.minX + origin.x + 1, y: lineRect.midY + origin.y - height / 2 + 1,
                              width: max(2, box.width - 2), height: height - 2)
            let path = NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2)
            fill.setFill()
            path.fill()
            stroke.setStroke()
            path.lineWidth = 1
            path.stroke()
        }
    }

    private func isFolded(_ characterIndex: Int) -> Bool {
        guard let folding, Thread.isMainThread else { return false }
        return MainActor.assumeIsolated { folding.isHidden(characterIndex) }
    }

    private func attributedSymbol(_ symbol: String) -> NSAttributedString {
        if let cached = symbolCache[symbol] { return cached }
        let string = NSAttributedString(string: symbol, attributes: [.font: invisiblesFont, .foregroundColor: invisiblesColor])
        symbolCache[symbol] = string
        return string
    }
}
