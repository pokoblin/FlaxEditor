import Foundation

/// 大纲环：按主要标题把全文分段，算出读到了哪里
public struct ReadingProgress: Equatable, Sendable {
    /// 各段的起点（0…1，升序，第一个总是 0）；只有一段时不分段
    public let segments: [Double]
    /// 读到的位置（0…1）
    public let fraction: Double
    /// 所在标题在大纲里的序号；在第一个标题之前时为 nil
    public let current: Int?

    /// 段太多时小环上分不清，画成一整圈
    static let maximumSegments = 16

    /// headings：各标题的层级和位置；position：读到的字符；length：全文长度
    public init?(headings: [(level: Int, location: Int)], position: Int, length: Int) {
        guard !headings.isEmpty, length > 0 else { return nil }
        let total = Double(length)
        fraction = min(max(Double(position) / total, 0), 1)
        current = headings.lastIndex { $0.location <= position }
        let main = Self.mainHeadings(headings)
        // 主要标题之前的引言并进第一段
        let starts = main.dropFirst().map { Double($0) / total }.filter { $0 > 0 && $0 < 1 }
        segments = [0] + (starts.count < Self.maximumSegments ? starts : [])
    }

    /// 最上面一级标题；这一级只有一个（文章标题）时用下一级
    static func mainHeadings(_ headings: [(level: Int, location: Int)]) -> [Int] {
        for level in Set(headings.map(\.level)).sorted() {
            let found = headings.filter { $0.level == level }
            if found.count > 1 { return found.map(\.location) }
        }
        return headings.prefix(1).map(\.location)
    }

    /// 可见区从 first 到 last，滚动了 scrolled（0…1）：开头算第一个可见字符，到底算最后一个，中间按比例过渡
    public static func position(first: Int, last: Int, scrolled: Double) -> Int {
        first + Int((Double(max(last - first, 0)) * min(max(scrolled, 0), 1)).rounded())
    }
}
