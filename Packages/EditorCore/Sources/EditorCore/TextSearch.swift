import Foundation

public struct FindOptions: Equatable {
    public var usesRegex = false
    public var ignoresCase = true
    public var wholeWord = false

    public init(usesRegex: Bool = false, ignoresCase: Bool = true, wholeWord: Bool = false) {
        self.usesRegex = usesRegex
        self.ignoresCase = ignoresCase
        self.wholeWord = wholeWord
    }
}

/// 查找替换的纯函数层
public enum TextSearch {
    public static func regex(pattern: String, options: FindOptions) throws -> NSRegularExpression {
        var body = options.usesRegex ? pattern : NSRegularExpression.escapedPattern(for: pattern)
        if options.wholeWord { body = "\\b(?:" + body + ")\\b" }
        var regexOptions: NSRegularExpression.Options = [.anchorsMatchLines]
        if options.ignoresCase { regexOptions.insert(.caseInsensitive) }
        return try NSRegularExpression(pattern: body, options: regexOptions)
    }

    /// 把用户输入的替换文本转为 NSRegularExpression 模板。
    /// 正则模式下支持 $1 引用，并额外把 \n、\t 解释为换行、制表符。
    public static func template(for replacement: String, options: FindOptions) -> String {
        guard options.usesRegex else { return NSRegularExpression.escapedTemplate(for: replacement) }
        var result = ""
        var iterator = replacement.makeIterator()
        while let char = iterator.next() {
            guard char == "\\" else { result.append(char); continue }
            switch iterator.next() {
            case "n"?: result.append("\n")
            case "t"?: result.append("\t")
            case let next?: result.append("\\"); result.append(next)
            case nil: result.append("\\\\")
            }
        }
        return result
    }

    /// 计算替换：返回升序、互不重叠的 (区间, 替换文本)。
    /// - only：只替换这些区间上的命中（nil 为全部）；excluding：跳过这些区间上的命中
    public static func replacements(in text: String, regex: NSRegularExpression, template: String,
                                    only: Set<NSRange>? = nil, excluding: Set<NSRange> = []) -> [(range: NSRange, string: String)] {
        var result: [(range: NSRange, string: String)] = []
        regex.enumerateMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length)) { match, _, _ in
            guard let match, match.range.length > 0 else { return }
            if let only, !only.contains(match.range) { return }
            if excluding.contains(match.range) { return }
            result.append((match.range, regex.replacementString(for: match, in: text, offset: 0, template: template)))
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
