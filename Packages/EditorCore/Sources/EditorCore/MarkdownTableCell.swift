import Foundation

extension MarkdownTable {
    /// 在单元格里回车时插入的换行（GFM 表格的一行不能真的换行）
    static let cellLineBreak = "<br>"

    /// location 是否在表格某一行的单元格里（首个 | 之后、末尾 | 之前；分隔行不算）。
    /// 在行首、行尾时返回 false：那里回车是要另起一行
    static func isInsideCell(_ text: NSString, at location: Int) -> Bool {
        let lineStart = text.lineRange(for: NSRange(location: location, length: 0)).location
        let lineEnd = MultiCursor.lineContentEnd(text, containing: location)
        let line = text.substring(with: NSRange(location: lineStart, length: lineEnd - lineStart))
        guard line.contains("|"), !isDelimiterRow(line) else { return false }

        let content = line as NSString
        var start = 0, end = content.length
        while start < end, [0x20, 0x09].contains(content.character(at: start)) { start += 1 }
        while end > start, [0x20, 0x09].contains(content.character(at: end - 1)) { end -= 1 }
        let caret = location - lineStart
        let pipe = UInt16(0x7C), backslash = UInt16(0x5C)
        // 有首尾的 | 时光标要在它们里面；没有时要在行内容的中间
        guard content.character(at: start) == pipe ? caret > start : caret > start && caret < end else { return false }
        let hasClosingPipe = end - 1 > start && content.character(at: end - 1) == pipe
            && content.character(at: end - 2) != backslash
        guard hasClosingPipe ? caret < end : caret < end else { return false }

        // 只看这一片带 | 的行，不扫全文
        var blockStart = lineStart
        while blockStart > 0 {
            let previous = text.lineRange(for: NSRange(location: blockStart - 1, length: 0))
            guard text.substring(with: previous).contains("|") else { break }
            blockStart = previous.location
        }
        var blockEnd = lineEnd
        // 光标在表头时，分隔行在下一行
        if lineEnd < text.length {
            blockEnd = MultiCursor.lineContentEnd(text, containing: NSMaxRange(text.lineRange(for: NSRange(location: lineEnd, length: 0))))
        }
        let block = text.substring(with: NSRange(location: blockStart, length: max(blockEnd, lineEnd) - blockStart)) as NSString
        return table(in: block, at: location - blockStart) != nil && !MarkdownList.isInsideFence(text, before: lineStart)
    }
}
