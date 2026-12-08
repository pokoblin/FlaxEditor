import Foundation

/// 粘性滚动：滚动时把当前所在的函数、类型、标题等的首行固定在编辑区顶部。
public enum StickyScroll {
    /// 一个能固定在顶部的块
    public struct Block: Equatable, Sendable {
        /// 显示在顶部的那一行的行首（一般是块的首行；首行只有 { 时是上一行）
        public var lineStart: Int
        /// 块首行行首
        public var headerStart: Int
        /// 块的结束位置（不含）：顶部那一行越过它时不再固定
        public var end: Int

        public init(lineStart: Int, headerStart: Int, end: Int) {
            self.lineStart = lineStart
            self.headerStart = headerStart
            self.end = end
        }
    }

    /// 从折叠块里挑出能固定的块（按位置升序）。
    /// 有大纲时只要首行（或首行只有 { 时的上一行）上有大纲项的块，如函数、类型、标题；没有大纲时所有块都算。
    public static func blocks(regions: [FoldRegion], outline: [OutlineItem], in text: NSString) -> [Block] {
        let length = text.length
        let outlineStarts = outline.map(\.range.location).sorted()
        func hasOutlineItem(from start: Int, to end: Int) -> Bool {
            var low = 0, high = outlineStarts.count
            while low < high {
                let mid = (low + high) / 2
                if outlineStarts[mid] < start { low = mid + 1 } else { high = mid }
            }
            return low < outlineStarts.count && outlineStarts[low] <= end
        }
        var result: [Block] = []
        for region in regions {
            let headerStart = region.headerStart, contentEnd = region.range.location
            guard headerStart <= contentEnd, contentEnd <= length, NSMaxRange(region.range) <= length else { continue }
            var lineStart = headerStart
            let header = text.substring(with: NSRange(location: headerStart, length: contentEnd - headerStart))
                .trimmingCharacters(in: .whitespaces)
            // Allman 风格：{ 单独一行时显示上一行
            if header == "{" || header == "[", headerStart > 0 {
                lineStart = text.lineRange(for: NSRange(location: headerStart - 1, length: 0)).location
            }
            if !outline.isEmpty, !hasOutlineItem(from: lineStart, to: contentEnd) { continue }
            result.append(Block(lineStart: lineStart, headerStart: headerStart, end: NSMaxRange(region.range)))
        }
        return result.sorted { $0.headerStart < $1.headerStart }
    }

    /// 顶部那一行（行首为 lineStart）所在的各层块，由外到内；块的首行要在那一行之前。
    public static func chain(at lineStart: Int, in blocks: [Block]) -> [Block] {
        var result: [Block] = []
        for block in blocks {
            if block.headerStart >= lineStart { break }
            guard lineStart < block.end else { continue }
            // 块应当嵌套；不嵌套时（缩进与括号块交错）丢掉已经结束的外层
            while let last = result.last, last.end < block.end, last.end <= lineStart { result.removeLast() }
            if let last = result.last, last.lineStart == block.lineStart { continue }
            result.append(block)
        }
        return result
    }

    /// 顶部固定的各行。lineAt(n) 给出编辑区顶端往下第 n 行的行首（固定 n 行时第一行没被盖住的那一行）。
    /// 固定 k 行的条件是第 k 行仍在 k 层块里；从 1 行起逐个加，直到不满足为止。
    public static func headers(blocks: [Block], maxCount: Int, lineAt: (Int) -> Int?) -> [Block] {
        var shown: [Block] = []
        var count = 1
        while count <= maxCount, let line = lineAt(count) {
            let chain = chain(at: line, in: blocks)
            guard chain.count >= count else { break }
            shown = Array(chain.prefix(count))
            count += 1
        }
        return shown
    }
}
