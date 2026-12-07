import Foundation

/// 选中文本在文中的其他出现位置（高亮同样的词）
public enum SelectionInstances {
    public struct Options: Equatable, Sendable {
        /// 只在选区是完整单词（首尾都在单词边界、首尾是单词字符）时高亮，且只匹配整词
        public var wholeWord: Bool
        /// 区分大小写
        public var caseSensitive: Bool
        /// 部分选中时至少要选几个字符（整词模式至少 2 个）
        public var minLength: Int
        /// 选区超过这么长不高亮
        public var maxLength: Int

        public init(wholeWord: Bool = true, caseSensitive: Bool = true, minLength: Int = 2, maxLength: Int = 200) {
            self.wholeWord = wholeWord
            self.caseSensitive = caseSensitive
            self.minLength = minLength
            self.maxLength = maxLength
        }
    }

    /// 选区与规则对应的搜索表达式；选区不该高亮时返回 nil
    public static func pattern(for selection: NSRange, in text: NSString, options: Options) -> NSRegularExpression? {
        guard selection.length > 0, NSMaxRange(selection) <= text.length, selection.length <= options.maxLength else { return nil }
        let selected = text.substring(with: selection)
        // 跨行、纯空白不高亮
        guard selected.rangeOfCharacter(from: .newlines) == nil,
              !selected.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        let escaped = NSRegularExpression.escapedPattern(for: selected)
        let flags: NSRegularExpression.Options = options.caseSensitive ? [] : [.caseInsensitive]
        if options.wholeWord {
            // 选区首尾在单词边界上、且首尾都是单词字符（选中半个单词不算；可跨多个单词）
            guard let check = try? NSRegularExpression(pattern: #"\A\b\w.*\w\b\z"#),
                  check.firstMatch(in: text as String, options: [.withTransparentBounds], range: selection) != nil else { return nil }
            return try? NSRegularExpression(pattern: #"\b"# + escaped + #"\b"#, options: flags)
        }
        guard selection.length >= max(1, options.minLength) else { return nil }
        return try? NSRegularExpression(pattern: escaped, options: flags)
    }

    public struct Result: Equatable, Sendable {
        /// 其他出现位置（不含选区本身），按位置排序
        public var ranges: [NSRange]
        /// 超过上限，只给出了前 limit 处
        public var isTruncated: Bool
    }

    /// 在 searchRange 内找选区文本的其他出现位置。limit 为最多返回几处；isCancelled 返回 true 时尽快停下（返回 nil）
    public static func find(_ selection: NSRange, in text: NSString, options: Options = Options(),
                            searchRange: NSRange? = nil, limit: Int = 5000,
                            isCancelled: () -> Bool = { false }) -> Result? {
        guard let regex = pattern(for: selection, in: text, options: options) else { return nil }
        let range = searchRange ?? NSRange(location: 0, length: text.length)
        var ranges: [NSRange] = []
        var truncated = false
        var cancelled = false
        var count = 0
        regex.enumerateMatches(in: text as String, options: [.withTransparentBounds], range: range) { match, _, stop in
            count += 1
            if count % 256 == 0, isCancelled() { cancelled = true; stop.pointee = true; return }
            guard let match, match.range != selection else { return }
            if ranges.count >= limit { truncated = true; stop.pointee = true; return }
            ranges.append(match.range)
        }
        if cancelled || isCancelled() { return nil }
        return Result(ranges: ranges, isTruncated: truncated)
    }
}
