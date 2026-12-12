import Foundation

public struct FindOptions: Equatable {
    public var usesRegex = false
    public var ignoresCase = true
    public var wholeWord = false
    /// 正则模式下 . 也匹配换行
    public var dotMatchesLineSeparators = false

    public init(usesRegex: Bool = false, ignoresCase: Bool = true, wholeWord: Bool = false, dotMatchesLineSeparators: Bool = false) {
        self.usesRegex = usesRegex
        self.ignoresCase = ignoresCase
        self.wholeWord = wholeWord
        self.dotMatchesLineSeparators = dotMatchesLineSeparators
    }
}

/// 查找替换的纯函数层
public enum TextSearch {
    public static func regex(pattern: String, options: FindOptions) throws -> NSRegularExpression {
        var body = options.usesRegex ? pattern : NSRegularExpression.escapedPattern(for: pattern)
        if options.wholeWord { body = "\\b(?:" + body + ")\\b" }
        var regexOptions: NSRegularExpression.Options = [.anchorsMatchLines]
        if options.ignoresCase { regexOptions.insert(.caseInsensitive) }
        if options.usesRegex, options.dotMatchesLineSeparators { regexOptions.insert(.dotMatchesLineSeparators) }
        return try NSRegularExpression(pattern: body, options: regexOptions)
    }

    /// 把用户输入的替换文本解析为替换模板（语法见 ReplacementTemplate）
    public static func template(for replacement: String, options: FindOptions) -> ReplacementTemplate {
        ReplacementTemplate(replacement, usesRegex: options.usesRegex)
    }

    /// 计算替换：返回升序、互不重叠的 (区间, 替换文本)。
    /// - only：只替换这些区间上的命中（nil 为全部）；excluding：跳过这些区间上的命中
    public static func replacements(in text: String, regex: NSRegularExpression, template: ReplacementTemplate,
                                    only: Set<NSRange>? = nil, excluding: Set<NSRange> = []) -> [(range: NSRange, string: String)] {
        var result: [(range: NSRange, string: String)] = []
        let bound = template.bound(to: regex)
        let string = text as NSString
        regex.enumerateMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length)) { match, _, _ in
            guard let match, match.range.length > 0 else { return }
            if let only, !only.contains(match.range) { return }
            if excluding.contains(match.range) { return }
            result.append((match.range, bound.expand(match, in: string)))
        }
        return result
    }

    /// 按 replacements 的结果生成新文本
    public static func apply(_ replacements: [(range: NSRange, string: String)], to text: String) -> String {
        let result = NSMutableString(string: text)
        for item in replacements.reversed() {
            result.replaceCharacters(in: item.range, with: item.string)
        }
        return result as String
    }
}
