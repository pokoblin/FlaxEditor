import AppKit
import EditorCore

extension EditorViewController {
    /// 格式 › 对齐 Markdown 表格：光标在表格里只对齐这一个，否则对齐全文的表格（一步撤销）
    @objc func formatMarkdownTables(_ sender: Any?) {
        let text = textView.string as NSString
        let location = textView.selectedRange().location
        let ranges = MarkdownTable.table(in: text, at: location).map { [$0] } ?? MarkdownTable.tables(in: text)
        var targets: [NSRange] = []
        var strings: [String] = []
        for range in ranges {
            let original = text.substring(with: range)
            let formatted = MarkdownTable.format(original)
            if formatted != original {
                targets.append(range)
                strings.append(formatted)
            }
        }
        guard !targets.isEmpty else { return NSSound.beep() }
        // 光标留在原来那一行的行首附近
        let lineStart = text.lineRange(for: NSRange(location: location, length: 0)).location
        var shift = 0
        for (range, string) in zip(targets, strings) where NSMaxRange(range) <= lineStart {
            shift += (string as NSString).length - range.length
        }
        textView.replace(ranges: targets, with: strings, selectedRanges: [NSRange(location: max(0, lineStart + shift), length: 0)],
                         actionName: String(localized: "Format Markdown Tables"))
    }
}
