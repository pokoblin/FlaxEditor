import Foundation

/// 「全部查找」的一条结果
public struct FindResult: Equatable, Sendable {
    /// 匹配在全文中的范围
    public var range: NSRange
    /// 行号（从 1 起）
    public var line: Int
    /// 列号（从 1 起，按字符计）
    public var column: Int
    /// 所在行的文字（过长时截取匹配附近，首尾加 …）
    public var context: String
    /// 匹配在 context 里的范围
    public var contextRange: NSRange
}

public enum FindAll {
    /// 截取上下文时匹配前后各保留的字符数
    static let contextRadius = 60

    /// 全部匹配（空匹配跳过）；scopes 为 nil 时全文，否则只在这些范围里找
    public static func results(in string: String, regex: NSRegularExpression, scopes: [NSRange]? = nil,
                               limit: Int = 10_000) -> (results: [FindResult], truncated: Bool) {
        let text = string as NSString
        let ranges = scopes ?? [NSRange(location: 0, length: text.length)]
        var results: [FindResult] = []
        var truncated = false
        var line = 1, lineStart = 0, scanned = 0
        outer: for scope in ranges {
            for match in regex.matches(in: string, range: scope) where match.range.length > 0 {
                if results.count >= limit { truncated = true; break outer }
                let range = match.range
                // 行号：从上一次的位置接着数换行
                while scanned < range.location {
                    if text.character(at: scanned) == 0x0A { line += 1; lineStart = scanned + 1 }
                    scanned += 1
                }
                results.append(result(for: range, line: line, lineStart: lineStart, in: text))
            }
        }
        return (results, truncated)
    }

    static func result(for range: NSRange, line: Int, lineStart: Int, in text: NSString) -> FindResult {
        let lineEnd = LineProcessing.contentsEnd(of: text, at: lineStart)
        let column = text.substring(with: NSRange(location: lineStart, length: range.location - lineStart)).count + 1
        // 去掉行首缩进；太长时只取匹配附近
        var start = lineStart
        while start < range.location, [0x20, 0x09].contains(text.character(at: start)) { start += 1 }
        var end = lineEnd
        var prefix = "", suffix = ""
        if range.location - start > contextRadius {
            start = text.rangeOfComposedCharacterSequence(at: range.location - contextRadius).location
            prefix = "…"
        }
        let matchEnd = min(NSMaxRange(range), max(lineEnd, range.location))
        if end - matchEnd > contextRadius * 2 {
            end = NSMaxRange(text.rangeOfComposedCharacterSequence(at: matchEnd + contextRadius * 2 - 1))
            suffix = "…"
        }
        end = max(end, start)
        let body = text.substring(with: NSRange(location: start, length: end - start))
        let matchLength = min(NSMaxRange(range), end) - range.location
        let contextRange = NSRange(location: (prefix as NSString).length + range.location - start, length: max(0, matchLength))
        return FindResult(range: range, line: line, column: column, context: prefix + body + suffix, contextRange: contextRange)
    }
}

/// 「转到行」：解析「行」或「行:列」
public enum GoToLine {
    public static func parse(_ input: String) -> (line: Int, column: Int?)? {
        let parts = input.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), let line = Int(parts[0].trimmingCharacters(in: .whitespaces)) else { return nil }
        if parts.count == 2 {
            let columnText = parts[1].trimmingCharacters(in: .whitespaces)
            if columnText.isEmpty { return (line, nil) }
            guard let column = Int(columnText) else { return nil }
            return (line, column)
        }
        return (line, nil)
    }

    /// 行列（从 1 起）对应的位置；超出范围时夹到最近的有效位置。负数行号从末尾数（-1 为最后一行）
    public static func location(line: Int, column: Int?, in text: NSString) -> Int {
        let index = LineIndex(string: text)
        var target = line < 0 ? index.count + line : line - 1
        target = min(max(target, 0), index.count - 1)
        let start = index.start(ofLine: target)
        let end = LineProcessing.contentsEnd(of: text, at: start)
        guard let column, column > 1 else { return start }
        // 列按字符（字素簇）数
        var location = start
        var remaining = column - 1
        while remaining > 0, location < end {
            location = NSMaxRange(text.rangeOfComposedCharacterSequence(at: location))
            remaining -= 1
        }
        return min(location, end)
    }
}

/// 字数统计
public struct TextStatistics: Equatable, Sendable {
    public var characters: Int
    public var words: Int
    public var lines: Int
    public var bytes: Int

    public init(characters: Int, words: Int, lines: Int, bytes: Int) {
        self.characters = characters
        self.words = words
        self.lines = lines
        self.bytes = bytes
    }

    /// characters 按字素簇（用户看到的字符）计，单词按系统分词（中日文按词），字节按 UTF-8
    public static func count(_ string: String, isCancelled: @escaping () -> Bool = { false }) -> TextStatistics? {
        let characters = string.count
        var words = 0
        let ns = string as NSString
        var cancelled = false
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: [.byWords, .substringNotRequired]) { _, _, _, stop in
            words += 1
            if words % 4096 == 0, isCancelled() { cancelled = true; stop.pointee = true }
        }
        guard !cancelled else { return nil }
        var lines = string.isEmpty ? 0 : 1
        for unit in string.utf16 where unit == 0x0A { lines += 1 }
        if string.hasSuffix("\n") { lines -= 1 }
        return TextStatistics(characters: characters, words: words, lines: lines, bytes: string.utf8.count)
    }
}
