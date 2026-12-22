import Foundation

/// Markdown 列表里回车：续上下一项的符号，空项回车退出这一级列表
public enum MarkdownList {
    /// 一行列表项的开头
    struct Item {
        let indent: String
        /// 符号本身：- * + 或 1. 1)
        let marker: String
        let spacing: String
        let isTask: Bool
        /// 开头（缩进、符号、空格、任务框）的长度
        let length: Int
        /// 开头之后没有内容
        let isEmpty: Bool

        /// 有序列表的序号和分隔符
        var number: Int? { Int(marker.dropLast()) }
        var delimiter: Character { marker.last! }
        var width: Int { MarkdownList.width(of: indent) }

        func prefix(number: Int?) -> String {
            indent + (number.map { "\($0)\(delimiter)" } ?? marker) + spacing + (isTask ? "[ ] " : "")
        }
    }

    private static let itemPattern = try! NSRegularExpression(pattern: "^([ \\t]*)([-*+]|\\d{1,9}[.)])([ \\t]+)(\\[[ xX]\\](?:[ \\t]+|$))?")
    private static let breakPattern = try! NSRegularExpression(pattern: "^[ \\t]*([-*])(?:[ \\t]*\\1){2,}[ \\t]*$")
    private static let fencePattern = try! NSRegularExpression(pattern: "^[ \\t]*(`{3,}|~{3,})(.*)$", options: .anchorsMatchLines)
    /// 光标前的文本超过这么长时不再从头判断是否在代码块里
    private static let fenceScanLimit = 2_000_000

    static func item(in line: String) -> Item? {
        let text = line as NSString
        let full = NSRange(location: 0, length: text.length)
        guard let match = itemPattern.firstMatch(in: line, range: full),
              breakPattern.firstMatch(in: line, range: full) == nil else { return nil }
        return Item(indent: text.substring(with: match.range(at: 1)), marker: text.substring(with: match.range(at: 2)),
                    spacing: text.substring(with: match.range(at: 3)), isTask: match.range(at: 4).location != NSNotFound,
                    length: match.range.length,
                    isEmpty: text.substring(from: match.range.length).allSatisfy(\.isWhitespace))
    }

    /// 光标所在行是列表项时，回车该做的替换；不是列表（或在代码块、符号前面）时返回 nil。
    /// following：后面同级序号跟着加一的替换
    static func newline(in string: NSString, at range: NSRange) -> (piece: MultiCursor.Piece, following: [Replacement])? {
        let start = string.lineRange(for: NSRange(location: range.location, length: 0)).location
        let end = MultiCursor.lineContentEnd(string, containing: range.location)
        guard let item = item(in: string.substring(with: NSRange(location: start, length: end - start))) else { return nil }
        let caret = range.location - start

        if item.isEmpty, range.length == 0 {
            guard caret > (item.indent as NSString).length, !isInsideFence(string, before: start) else { return nil }
            // 空项：退到上一级接着列，没有上一级就结束列表
            let parent = parent(of: item, in: string, before: start)
            let next = parent.flatMap { $0.number.map { $0 + 1 } }
            let text = parent?.prefix(number: next) ?? ""
            let piece = MultiCursor.Piece(range: NSRange(location: start, length: end - start), string: text,
                                          selection: NSRange(location: (text as NSString).length, length: 0))
            return (piece, parent.map { renumbering(after: $0, from: next, in: string, at: end) } ?? [])
        }

        guard caret >= item.length, !isInsideFence(string, before: start) else { return nil }
        // 光标后面的空白一起换掉，免得新的一项开头多出空格
        var stop = NSMaxRange(range)
        let stopEnd = MultiCursor.lineContentEnd(string, containing: stop)
        while stop < stopEnd, [0x20, 0x09].contains(string.character(at: stop)) { stop += 1 }

        var next = item.number
        // 全写成同一个序号（1. 1. 1.）的列表照旧，其余加一
        if let number = item.number, !usesSameNumber(item, in: string, lineStart: start, lineEnd: end) { next = number + 1 }
        let text = "\n" + item.prefix(number: next)
        let piece = MultiCursor.Piece(range: NSRange(location: range.location, length: stop - range.location), string: text,
                                      selection: NSRange(location: (text as NSString).length, length: 0))
        let following = next == item.number ? [] : renumbering(after: item, from: next, in: string, at: stopEnd)
        return (piece, following)
    }

    // MARK: 上下文

    static func width(of indent: String) -> Int {
        indent.reduce(0) { $1 == "\t" ? ($0 / 4 + 1) * 4 : $0 + 1 }
    }

    private static func line(in string: NSString, at location: Int) -> String {
        let start = string.lineRange(for: NSRange(location: location, length: 0)).location
        return string.substring(with: NSRange(location: start, length: MultiCursor.lineContentEnd(string, containing: location) - start))
    }

    private static func parent(of item: Item, in string: NSString, before start: Int) -> Item? {
        var location = start
        while location > 0 {
            location = string.lineRange(for: NSRange(location: location - 1, length: 0)).location
            let text = line(in: string, at: location)
            if text.allSatisfy(\.isWhitespace) { continue }
            let indent = width(of: String(text.prefix { $0 == " " || $0 == "\t" }))
            guard indent < item.width else { continue }
            if let candidate = self.item(in: text) { return candidate }
            if indent == 0 { return nil }
        }
        return nil
    }

    /// 紧挨着的上一行或下一行是同级、同一个序号的项
    private static func usesSameNumber(_ item: Item, in string: NSString, lineStart: Int, lineEnd: Int) -> Bool {
        func matches(_ location: Int) -> Bool {
            guard let other = self.item(in: line(in: string, at: location)) else { return false }
            return other.marker == item.marker && other.width == item.width
        }
        return (lineStart > 0 && matches(lineStart - 1)) || (lineEnd + 1 < string.length && matches(lineEnd + 1))
    }

    /// 从 end 所在行的下一行起，把同级里连续的序号（number、number + 1 …）各加一
    private static func renumbering(after item: Item, from number: Int?, in string: NSString, at end: Int) -> [Replacement] {
        guard var expected = number else { return [] }
        var result: [Replacement] = []
        var location = NSMaxRange(string.lineRange(for: NSRange(location: end, length: 0)))
        while location < string.length {
            let text = line(in: string, at: location)
            if !text.allSatisfy(\.isWhitespace) {
                let indent = String(text.prefix { $0 == " " || $0 == "\t" })
                if width(of: indent) <= item.width {
                    guard let sibling = self.item(in: text), sibling.width == item.width, sibling.delimiter == item.delimiter,
                          sibling.number == expected else { break }
                    result.append(Replacement(
                        range: NSRange(location: location + (indent as NSString).length, length: (sibling.marker as NSString).length - 1),
                        string: "\(expected + 1)"))
                    expected += 1
                }
            }
            location = NSMaxRange(string.lineRange(for: NSRange(location: location, length: 0)))
        }
        return result
    }

    /// location（行首）是否在 ``` 或 ~~~ 代码块里
    static func isInsideFence(_ string: NSString, before location: Int) -> Bool {
        guard location > 0, location <= fenceScanLimit else { return false }
        var open: String?
        for match in fencePattern.matches(in: string as String, range: NSRange(location: 0, length: location)) {
            let fence = string.substring(with: match.range(at: 1))
            let rest = string.substring(with: match.range(at: 2))
            if let current = open {
                if fence.first == current.first, fence.count >= current.count, rest.allSatisfy(\.isWhitespace) { open = nil }
            } else if fence.first == "~" || !rest.contains("`") {
                open = fence
            }
        }
        return open != nil
    }
}
