import AppKit

/// 纯文本编辑视图（TextKit 1）：当前行高亮、自动缩进、粘贴时统一换行符
final class EditorTextView: NSTextView {
    var currentLineColor: NSColor? {
        didSet { setNeedsDisplay(visibleRect) }
    }

    // MARK: 当前行高亮

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard let color = currentLineColor, let lineRect = currentLineRect(), lineRect.intersects(rect) else { return }
        color.setFill()
        NSBezierPath(rect: lineRect.intersection(rect)).fill()
    }

    private func currentLineRect() -> NSRect? {
        guard let layoutManager, let textContainer, let storage = textStorage,
              selectedRanges.count == 1 else { return nil }
        let selection = selectedRange()
        guard selection.length == 0 else { return nil }

        let text = storage.string as NSString
        let location = min(selection.location, text.length)
        var rect: NSRect
        if location == text.length, text.length == 0 || text.character(at: text.length - 1) == 0x0A {
            // 光标在末尾空行
            rect = layoutManager.extraLineFragmentRect
        } else {
            let lineRange = text.lineRange(for: NSRange(location: location, length: 0))
            let glyphRange = layoutManager.glyphRange(forCharacterRange: lineRange, actualCharacterRange: nil)
            rect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
        }
        guard rect.height > 0 else { return nil }
        rect.origin.x = 0
        rect.size.width = bounds.width
        rect.origin.y += textContainerOrigin.y
        return rect
    }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        if currentLineColor != nil { setNeedsDisplay(visibleRect) }
    }

    // MARK: 输入

    /// 回车时沿用当前行的缩进
    override func insertNewline(_ sender: Any?) {
        guard let storage = textStorage else { return super.insertNewline(sender) }
        let text = storage.string as NSString
        let selection = selectedRange()
        let lineStart = text.lineRange(for: NSRange(location: selection.location, length: 0)).location
        var end = lineStart
        while end < selection.location {
            let char = text.character(at: end)
            guard char == 0x20 || char == 0x09 else { break }
            end += 1
        }
        let indent = text.substring(with: NSRange(location: lineStart, length: end - lineStart))
        insertText("\n" + indent, replacementRange: selection)
    }

    /// 输入 / 粘贴 / 拖放进来的文本统一为 LF
    override func insertText(_ string: Any, replacementRange: NSRange) {
        if let plain = string as? String, plain.contains("\r") {
            super.insertText(plain.normalizingLineEndings(), replacementRange: replacementRange)
        } else if let attributed = string as? NSAttributedString, attributed.string.contains("\r") {
            super.insertText(attributed.string.normalizingLineEndings(), replacementRange: replacementRange)
        } else {
            super.insertText(string, replacementRange: replacementRange)
        }
    }

    override func readSelection(from pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        if type == .string, let string = pboard.string(forType: .string), string.contains("\r") {
            insertText(string, replacementRange: rangeForUserTextChange)
            return true
        }
        return super.readSelection(from: pboard, type: type)
    }
}
