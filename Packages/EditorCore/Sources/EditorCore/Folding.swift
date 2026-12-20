import Foundation

/// 可折叠的块。折叠时隐藏 range：从首行内容末尾（换行符）开始——
/// 大括号块到右括号之前（显示成 `{ … }`），缩进块到最后一行内容末尾。
public struct FoldRegion: Equatable, Sendable {
    /// 首行行首
    public var headerStart: Int
    public var range: NSRange

    public init(headerStart: Int, range: NSRange) {
        self.headerStart = headerStart
        self.range = range
    }
}

public enum Folding {
    /// 计算可折叠的块：下一行缩进更深的行（到缩进回落之前），以及跨行的 { } / [ ] 块
    /// （开括号须是该行最后一个非空白字符）。同一行两种都有时取括号块。结果按 range.location 升序。
    /// - skipping：注释、字符串区间（升序），其中的括号不算
    public static func regions(in string: NSString, tabWidth: Int = 4, skipping: [NSRange] = [],
                               isCancelled: () -> Bool = { false }) -> [FoldRegion] {
        let length = string.length
        guard length > 0 else { return [] }
        var chars = [unichar](repeating: 0, count: length)
        string.getCharacters(&chars, range: NSRange(location: 0, length: length))

        // 逐行：行首、内容末尾、缩进宽度、是否空行、最后一个非空白字符位置
        struct Line { var start: Int; var contentEnd: Int; var indent: Int; var blank: Bool; var lastNonSpace: Int }
        var lines: [Line] = []
        var start = 0
        while start <= length {
            var index = start
            var indent = 0
            while index < length, chars[index] == 0x20 || chars[index] == 0x09 {
                indent += chars[index] == 0x09 ? max(1, tabWidth) - indent % max(1, tabWidth) : 1
                index += 1
            }
            var end = index
            var lastNonSpace = -1
            while end < length, chars[end] != 0x0A, chars[end] != 0x0D {
                if chars[end] != 0x20, chars[end] != 0x09 { lastNonSpace = end }
                end += 1
            }
            lines.append(Line(start: start, contentEnd: end, indent: indent, blank: lastNonSpace < 0, lastNonSpace: lastNonSpace))
            if end >= length { break }
            start = end + (chars[end] == 0x0D && end + 1 < length && chars[end + 1] == 0x0A ? 2 : 1)
            if lines.count % 4096 == 0, isCancelled() { return [] }
        }

        var byHeader: [Int: FoldRegion] = [:]

        // 缩进块：单调栈，遇到缩进不深于栈顶的行时栈顶的块结束于上一个非空行
        var stack: [Int] = []
        var lastNonBlank = -1
        func close(_ header: Int, endLine: Int) {
            guard endLine > header else { return }
            let from = lines[header].contentEnd
            byHeader[lines[header].start] = FoldRegion(headerStart: lines[header].start,
                                                       range: NSRange(location: from, length: lines[endLine].contentEnd - from))
        }
        for (index, line) in lines.enumerated() where !line.blank {
            while let top = stack.last, lines[top].indent >= line.indent {
                stack.removeLast()
                close(top, endLine: lastNonBlank)
            }
            stack.append(index)
            lastNonBlank = index
        }
        while let top = stack.popLast() { close(top, endLine: lastNonBlank) }

        // 括号块
        let skipper = BracketMatcher.Skipper(ranges: skipping, origin: -1)
        var opens: [(char: unichar, location: Int, line: Int)] = []
        var lineIndex = 0
        for location in 0..<length {
            // 放在循环开头：放在后面会被非括号字符的 continue 跳过，几乎从不检查
            if location % 65536 == 0, isCancelled() { return [] }
            while lineIndex + 1 < lines.count, lines[lineIndex + 1].start <= location { lineIndex += 1 }
            let char = chars[location]
            guard char == 0x7B || char == 0x7D || char == 0x5B || char == 0x5D else { continue }
            if !skipping.isEmpty, skipper.skips(location) { continue }
            if char == 0x7B || char == 0x5B {
                opens.append((char, location, lineIndex))
            } else {
                let open: unichar = char == 0x7D ? 0x7B : 0x5B
                guard let matchIndex = opens.lastIndex(where: { $0.char == open }) else { continue }
                let opener = opens[matchIndex]
                opens.removeSubrange(matchIndex...)
                let header = lines[opener.line]
                guard opener.line < lineIndex, header.lastNonSpace == opener.location else { continue }
                byHeader[header.start] = FoldRegion(headerStart: header.start,
                                                    range: NSRange(location: header.contentEnd, length: location - header.contentEnd))
            }
        }

        return byHeader.values.sorted { $0.range.location < $1.range.location }
    }
}

extension Folding {
    /// 标题分节（Markdown 等）：每个标题折叠到下一个同级或更高级的标题之前，去掉末尾的空白行。
    /// headings：标题所在位置和级别（数字越小级别越高）
    public static func sections(in string: NSString, headings: [(location: Int, level: Int)]) -> [FoldRegion] {
        let length = string.length
        guard length > 0, !headings.isEmpty else { return [] }
        let sorted = headings.sorted { $0.location < $1.location }
        let starts = sorted.map { heading -> Int in
            var start = 0
            string.getLineStart(&start, end: nil, contentsEnd: nil, for: NSRange(location: min(heading.location, length), length: 0))
            return start
        }
        // 从后往前找各标题之后第一个级别不低于它的标题（单调栈）
        var limits = [Int](repeating: length, count: sorted.count)
        var stack: [Int] = []
        for index in sorted.indices.reversed() {
            while let top = stack.last, sorted[top].level > sorted[index].level { stack.removeLast() }
            if let top = stack.last { limits[index] = starts[top] }
            stack.append(index)
        }
        var regions: [FoldRegion] = []
        let whitespace = CharacterSet.whitespacesAndNewlines
        for index in sorted.indices {
            var contentsEnd = 0
            string.getLineStart(nil, end: nil, contentsEnd: &contentsEnd, for: NSRange(location: starts[index], length: 0))
            var end = limits[index]
            while end > contentsEnd, let scalar = Unicode.Scalar(string.character(at: end - 1)), whitespace.contains(scalar) { end -= 1 }
            guard end > contentsEnd else { continue }
            regions.append(FoldRegion(headerStart: starts[index], range: NSRange(location: contentsEnd, length: end - contentsEnd)))
        }
        return regions
    }

    /// 合并两组折叠块：同一首行的以 preferred 为准；结果按 range.location 升序
    public static func merge(_ base: [FoldRegion], preferring preferred: [FoldRegion]) -> [FoldRegion] {
        guard !preferred.isEmpty else { return base }
        var byHeader = Dictionary(base.map { ($0.headerStart, $0) }, uniquingKeysWith: { a, _ in a })
        for region in preferred { byHeader[region.headerStart] = region }
        return byHeader.values.sorted { $0.range.location < $1.range.location }
    }
}
