import AppKit
import EditorCore

/// 智能扩选 / 收缩（⌃⇧⌘→ / ⌃⇧⌘←）：按语法树逐级扩大选区，没有语法树时按单词、引号、括号、行、段落；
/// 多光标时每个选区各自扩。
extension EditorViewController {
    @objc func expandSelection(_ sender: Any?) {
        let text = document.textStorage.string as NSString
        let selections = textView.cursorSelections
        let ranges = selections.map(\.range)
        let syntax = highlighter?.enclosingSyntaxRanges(of: ranges)
        let skipping = highlighter?.protectedRanges ?? []
        var changed = false
        let expanded = ranges.enumerated().map { index, range -> NSRange in
            guard let next = SelectionExpansion.expand(range, in: text, syntaxRanges: syntax?[index] ?? [], skipping: skipping) else {
                return range
            }
            changed = true
            return next
        }
        guard changed else { NSSound.beep(); return }
        textView.setCursorSelections(expanded.map { TextSelection(range: $0) })
        // 扩出来的选区可能合并了，按合并后的记
        selectionExpansion.record(from: ranges, to: textView.cursorSelections.map(\.range))
    }

    @objc func shrinkSelection(_ sender: Any?) {
        guard let previous = selectionExpansion.shrink(current: textView.cursorSelections.map(\.range)) else {
            NSSound.beep()
            return
        }
        textView.setCursorSelections(previous.map { TextSelection(range: $0) })
    }
}
