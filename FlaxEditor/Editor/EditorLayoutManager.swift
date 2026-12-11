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
    /// 折叠隐藏的字符不画
    nonisolated(unsafe) weak var folding: FoldingController?

    private var symbolCache: [String: NSAttributedString] = [:]

    private func invalidateDisplayForAllText() {
        guard let storage = textStorage else { return }
        invalidateDisplay(forCharacterRange: NSRange(location: 0, length: storage.length))
    }

    override func drawGlyphs(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawGlyphs(forGlyphRange: glyphsToShow, at: origin)
        guard showsInvisibles, let storage = textStorage else { return }
        let characterRange = self.characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        let text = storage.string as NSString
        for (characterIndex, kind) in Invisible.scan(text, in: characterRange) {
            if let folding, Thread.isMainThread, MainActor.assumeIsolated({ folding.isHidden(characterIndex) }) { continue }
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

    private func attributedSymbol(_ symbol: String) -> NSAttributedString {
        if let cached = symbolCache[symbol] { return cached }
        let string = NSAttributedString(string: symbol, attributes: [.font: invisiblesFont, .foregroundColor: invisiblesColor])
        symbolCache[symbol] = string
        return string
    }
}
