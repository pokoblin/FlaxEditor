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
}
