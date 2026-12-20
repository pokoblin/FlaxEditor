import Foundation

/// 缩进参考线：每行的缩进级别（空行沿用上下文），以及光标所在块的那一条
public enum IndentGuides {
    /// 行首空白的列数（制表符按 tabWidth 对齐）；整行都是空白时返回 nil
    public static func indentColumns(of line: NSRange, in text: NSString, tabWidth: Int) -> Int? {
        let tabWidth = max(1, tabWidth)
        var column = 0
        var index = line.location
        let end = NSMaxRange(line)
        while index < end {
            switch text.character(at: index) {
            case 0x20: column += 1
            case 0x09: column = (column / tabWidth + 1) * tabWidth
            case 0x0A, 0x0D: return nil
            default: return column
            }
            index += 1
        }
        return nil
    }

    /// 列数换算成级别：不足一级也算一级（2 空格缩进在 4 宽的单位下也画第一条线）
    @inline(__always)
    static func level(columns: Int, indentWidth: Int) -> Int {
        (columns + indentWidth - 1) / indentWidth
    }

    /// 一段连续行（lines 按顺序排好）的缩进级别。空行取上下最近非空行：两边相同取该级别，
    /// 不同时取较浅的一级再加一（块内的空行线不断，块结束后的空行不多画）；向外最多看 lookaround 行
    public static func levels(in text: NSString, lines: [NSRange], indentWidth: Int, tabWidth: Int,
                              lookaround: Int = 200) -> [Int] {
        let indentWidth = max(1, indentWidth)
        let tabWidth = max(1, tabWidth)
        let columns = lines.map { indentColumns(of: $0, in: text, tabWidth: tabWidth) }
        guard columns.contains(where: { $0 == nil }) else {
            return columns.map { level(columns: $0!, indentWidth: indentWidth) }
        }

        // 每个位置上方 / 下方最近的非空行列数（区间外的向文本里继续找）
        var above = [Int?](repeating: nil, count: lines.count)
        var last: Int? = lines.first.flatMap { nearestColumns(before: $0.location, in: text, tabWidth: tabWidth, limit: lookaround) }
        for (index, value) in columns.enumerated() {
            if let value { last = value } else { above[index] = last }
        }
        var below = [Int?](repeating: nil, count: lines.count)
        var next: Int? = lines.last.flatMap { nearestColumns(after: NSMaxRange($0), in: text, tabWidth: tabWidth, limit: lookaround) }
        for index in lines.indices.reversed() {
            if let value = columns[index] { next = value } else { below[index] = next }
        }

        return lines.indices.map { index in
            if let value = columns[index] { return level(columns: value, indentWidth: indentWidth) }
            let up = above[index].map { level(columns: $0, indentWidth: indentWidth) } ?? 0
            let down = below[index].map { level(columns: $0, indentWidth: indentWidth) } ?? 0
            return up == down ? up : min(up, down) + 1
        }
    }

    private static func nearestColumns(before location: Int, in text: NSString, tabWidth: Int, limit: Int) -> Int? {
        var end = location
        var count = 0
        while end > 0, count < limit {
            let line = text.lineRange(for: NSRange(location: end - 1, length: 0))
            if let columns = indentColumns(of: line, in: text, tabWidth: tabWidth) { return columns }
            end = line.location
            count += 1
        }
        return nil
    }

    private static func nearestColumns(after location: Int, in text: NSString, tabWidth: Int, limit: Int) -> Int? {
        var start = location
        var count = 0
        while start < text.length, count < limit {
            let line = text.lineRange(for: NSRange(location: start, length: 0))
            if let columns = indentColumns(of: line, in: text, tabWidth: tabWidth) { return columns }
            start = NSMaxRange(line)
            count += 1
        }
        return nil
    }

    /// 光标所在块的参考线：返回线的级别下标（第 guide 条，从 0 起）和覆盖的行下标区间。
    /// 光标行如果是块的开头（下一行更深），取下一行那一级；只在给出的这段行里找
    public static func activeGuide(levels: [Int], caretLine: Int) -> (guide: Int, lines: ClosedRange<Int>)? {
        guard levels.indices.contains(caretLine) else { return nil }
        var level = levels[caretLine]
        if caretLine + 1 < levels.count, levels[caretLine + 1] > level { level = levels[caretLine + 1] }
        guard level > 0 else { return nil }
        var start = caretLine
        while start > 0, levels[start - 1] >= level { start -= 1 }
        var end = caretLine
        while end + 1 < levels.count, levels[end + 1] >= level { end += 1 }
        if levels[caretLine] < level { start = caretLine + 1 }
        return (level - 1, start...end)
    }
}
