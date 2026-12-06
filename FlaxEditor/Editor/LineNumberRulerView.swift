import AppKit
import EditorCore

/// 左侧行号栏（TextKit 1）
final class LineNumberRulerView: NSRulerView {
    var lineIndex = LineIndex() {
        didSet {
            if oldValue.count != lineIndex.count { updateThickness() }
            needsDisplay = true
        }
    }

    var font: NSFont = .monospacedDigitSystemFont(ofSize: 10.5, weight: .regular) {
        didSet { updateThickness(); needsDisplay = true }
    }
    var textColor: NSColor = .tertiaryLabelColor { didSet { needsDisplay = true } }
    var currentTextColor: NSColor = .secondaryLabelColor { didSet { needsDisplay = true } }
    var backgroundColor: NSColor = .textBackgroundColor { didSet { needsDisplay = true } }

    private var textView: NSTextView? { clientView as? NSTextView }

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
        let thickness = ceil(digitWidth * CGFloat(digits) + 14)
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
        let rightPadding: CGFloat = 6

        var line = lineIndex.line(at: charRange.location)
        while line < lineIndex.count {
            let start = lineIndex.start(ofLine: line)
            if start > NSMaxRange(charRange) { break }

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
            line += 1
        }
    }
}
