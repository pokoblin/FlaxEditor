import AppKit

extension NSTextView {
    /// 一次性替换多个区间，作为单步撤销。
    /// - Parameters:
    ///   - ranges: 升序且互不重叠的区间
    ///   - strings: 与 ranges 一一对应的替换文本
    ///   - selectedRanges: 替换后要设置的选区（基于替换后的文本）
    @discardableResult
    func replace(ranges: [NSRange], with strings: [String], selectedRanges newSelection: [NSRange]? = nil, actionName: String? = nil) -> Bool {
        guard let storage = textStorage, !ranges.isEmpty, ranges.count == strings.count else { return false }
        guard shouldChangeText(inRanges: ranges.map { NSValue(range: $0) }, replacementStrings: strings) else { return false }

        storage.beginEditing()
        for (range, string) in zip(ranges, strings).reversed() {
            storage.replaceCharacters(in: range, with: string)
        }
        storage.endEditing()
        didChangeText()

        if let actionName { undoManager?.setActionName(actionName) }
        if let newSelection, !newSelection.isEmpty {
            selectedRanges = newSelection.map { NSValue(range: $0) }
        }
        return true
    }
}
