import Foundation

/// 智能扩选：把选区扩到包住它的下一层结构。
///
/// 候选范围来自两处：tree-sitter 语法树里包住选区的各级节点（有语法树时），
/// 以及文字本身的结构：单词、引号内 / 连引号、括号内 / 连括号；没有语法树时再加上行和段落。
/// 取严格包住当前选区的候选里最小的一个；都没有时扩到全文。
public enum SelectionExpansion {
    /// 扩选后的范围；已经是全文时返回 nil
    /// - syntaxRanges：语法树里包住选区的节点范围（任意顺序，可以含不包住选区的，会被过滤掉）
    /// - skipping：注释、字符串区间（升序），其中的括号不算
    public static func expand(_ range: NSRange, in text: NSString, syntaxRanges: [NSRange] = [], skipping: [NSRange] = []) -> NSRange? {
        let length = text.length
        let whole = NSRange(location: 0, length: length)
        guard range.length < length else { return nil }

        var candidates = syntaxRanges
        candidates += trimmedVariants(of: syntaxRanges, in: text)
        if let word = word(around: range, in: text) { candidates.append(word) }
        candidates += quoteRanges(around: range, in: text)
        candidates += bracketRanges(around: range, in: text, skipping: skipping)
        if syntaxRanges.isEmpty {
            candidates += lineRanges(around: range, in: text)
            if let paragraph = paragraph(around: range, in: text) { candidates.append(paragraph) }
        }
        candidates.append(whole)

        let best = candidates
            .filter { $0.location != NSNotFound && NSMaxRange($0) <= length }
            .filter { $0.location <= range.location && NSMaxRange($0) >= NSMaxRange(range) && $0.length > range.length }
            .min { $0.length < $1.length }
        return best
    }

    // MARK: 候选

    /// 节点范围去掉首尾空白（有的语法把换行算进节点，如 Markdown 段落）
    static func trimmedVariants(of ranges: [NSRange], in text: NSString) -> [NSRange] {
        ranges.compactMap { range in
            var start = range.location, end = NSMaxRange(range)
            while start < end, isWhitespace(text.character(at: start)) { start += 1 }
            while end > start, isWhitespace(text.character(at: end - 1)) { end -= 1 }
            let trimmed = NSRange(location: start, length: end - start)
            return trimmed == range || trimmed.length == 0 ? nil : trimmed
        }
    }

    /// 选区所在（或正好是）的单词：字母、数字、下划线
    static func word(around range: NSRange, in text: NSString) -> NSRange? {
        let length = text.length
        var start = range.location, end = NSMaxRange(range)
        // 选区里有非单词字符就不算单词
        for index in start..<end where !isWordCharacter(text.character(at: index)) { return nil }
        while start > 0, isWordCharacter(text.character(at: start - 1)) { start -= 1 }
        while end < length, isWordCharacter(text.character(at: end)) { end += 1 }
        return end > start ? NSRange(location: start, length: end - start) : nil
    }

    /// 同一行里包住选区的引号（" ' `）：引号内和连引号，由内到外
    static func quoteRanges(around range: NSRange, in text: NSString) -> [NSRange] {
        let line = text.lineRange(for: NSRange(location: range.location, length: 0))
        guard NSMaxRange(range) <= NSMaxRange(line) else { return [] }
        var results: [NSRange] = []
        // 从行首起依次配对同一种引号（跳过反斜杠转义）
        var open: (char: unichar, location: Int)?
        var index = line.location
        let end = NSMaxRange(line)
        while index < end {
            let char = text.character(at: index)
            if char == 0x5C { index += 2; continue }
            // 两边都是字母数字的 ' 是撇号（don't），不当引号
            let isApostrophe = char == 0x27 && index > line.location && index + 1 < end
                && isWordCharacter(text.character(at: index - 1)) && isWordCharacter(text.character(at: index + 1))
            if char == 0x22 || char == 0x60 || (char == 0x27 && !isApostrophe) {
                if let current = open {
                    if current.char == char {
                        let inner = NSRange(location: current.location + 1, length: index - current.location - 1)
                        if inner.location <= range.location, NSMaxRange(inner) >= NSMaxRange(range) {
                            results.append(inner)
                            results.append(NSRange(location: current.location, length: index - current.location + 1))
                        }
                        open = nil
                    }
                } else {
                    open = (char, index)
                }
            }
            index += 1
        }
        return results
    }

    /// 包住选区的各层括号：括号内和连括号
    static func bracketRanges(around range: NSRange, in text: NSString, skipping: [NSRange]) -> [NSRange] {
        var results: [NSRange] = []
        var current = range
        for _ in 0..<64 {
            guard let pair = BracketMatcher.enclosingPair(of: current, in: text, skipping: skipping) else { break }
            let inner = NSRange(location: pair.open + 1, length: pair.close - pair.open - 1)
            let outer = NSRange(location: pair.open, length: pair.close - pair.open + 1)
            results.append(inner)
            results.append(outer)
            // 内容去掉首尾空白（多行块 { … }）
            results += trimmedVariants(of: [inner], in: text)
            current = outer
        }
        return results
    }

    /// 所在行：行内容（去掉缩进）、整行内容
    static func lineRanges(around range: NSRange, in text: NSString) -> [NSRange] {
        let firstLine = text.lineRange(for: NSRange(location: range.location, length: 0))
        let lastLine = text.lineRange(for: NSRange(location: max(range.location, NSMaxRange(range) - (range.length > 0 ? 1 : 0)), length: 0))
        var contentEnd = 0
        text.getLineStart(nil, end: nil, contentsEnd: &contentEnd, for: NSRange(location: lastLine.location, length: 0))
        var start = firstLine.location
        while start < contentEnd, isWhitespace(text.character(at: start)) { start += 1 }
        let content = NSRange(location: start, length: contentEnd - start)
        let full = NSRange(location: firstLine.location, length: contentEnd - firstLine.location)
        return [content, full]
    }

    /// 所在段落：前后到空行为止的连续非空行（不含末尾换行）
    static func paragraph(around range: NSRange, in text: NSString) -> NSRange? {
        func isBlank(_ line: NSRange) -> Bool {
            for index in line.location..<NSMaxRange(line) where !isWhitespace(text.character(at: index)) { return false }
            return true
        }
        var first = text.lineRange(for: NSRange(location: range.location, length: 0))
        var last = text.lineRange(for: NSRange(location: max(range.location, NSMaxRange(range) - (range.length > 0 ? 1 : 0)), length: 0))
        guard !(isBlank(first) && isBlank(last)) else { return nil }
        while first.location > 0 {
            let previous = text.lineRange(for: NSRange(location: first.location - 1, length: 0))
            if isBlank(previous) { break }
            first = previous
        }
        while NSMaxRange(last) < text.length {
            let next = text.lineRange(for: NSRange(location: NSMaxRange(last), length: 0))
            if isBlank(next) { break }
            last = next
        }
        var contentEnd = 0
        text.getLineStart(nil, end: nil, contentsEnd: &contentEnd, for: NSRange(location: last.location, length: 0))
        return NSRange(location: first.location, length: contentEnd - first.location)
    }

    static func isWordCharacter(_ char: unichar) -> Bool {
        if char == 0x5F { return true }
        guard let scalar = Unicode.Scalar(char) else { return false }
        return CharacterSet.alphanumerics.contains(scalar)
    }

    static func isWhitespace(_ char: unichar) -> Bool {
        char == 0x20 || char == 0x09 || char == 0x0A || char == 0x0D
    }
}

/// 一串扩选的历史，用来收缩回去
public struct SelectionExpansionHistory {
    /// 每次扩选前的选区；最后一项是上一次
    private var stack: [[NSRange]] = []
    /// 最近一次扩选的结果（当前选区不是它时历史作废）
    private var expanded: [NSRange]?

    public init() {}

    public mutating func record(from previous: [NSRange], to result: [NSRange]) {
        if expanded != previous { stack = [] }
        stack.append(previous)
        expanded = result
    }

    /// 收缩：当前选区是上次扩选的结果时，返回扩选前的选区
    public mutating func shrink(current: [NSRange]) -> [NSRange]? {
        guard expanded == current, let previous = stack.popLast() else {
            stack = []
            expanded = nil
            return nil
        }
        expanded = stack.isEmpty ? nil : previous
        return previous
    }
}
