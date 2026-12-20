import Foundation

public struct FindOptions: Equatable {
    public var usesRegex = false
    public var ignoresCase = true
    public var wholeWord = false
    /// 正则模式下 . 也匹配换行
    public var dotMatchesLineSeparators = false
    /// 正则模式下 ^ $ 匹配每行的行首行尾（否则只匹配全文首尾）
    public var anchorsMatchLines = true
    /// 正则模式下按 Unicode（UAX #29）判断词边界
    public var usesUnicodeWordBoundaries = false
    /// 正则模式下替换文本里的 \n \t 转成换行、制表符
    public var unescapesReplacement = true
    /// 普通查找时逐字精确比较（否则 é 与 e+◌́ 这类等价写法视为相同）
    public var isLiteral = false
    /// 普通查找时忽略变音符号（ö = o）
    public var ignoresDiacritics = false
    /// 普通查找时忽略全角半角（ａ = a）
    public var ignoresWidth = false

    public init(usesRegex: Bool = false, ignoresCase: Bool = true, wholeWord: Bool = false, dotMatchesLineSeparators: Bool = false,
                anchorsMatchLines: Bool = true, usesUnicodeWordBoundaries: Bool = false, unescapesReplacement: Bool = true,
                isLiteral: Bool = false, ignoresDiacritics: Bool = false, ignoresWidth: Bool = false) {
        self.usesRegex = usesRegex
        self.ignoresCase = ignoresCase
        self.wholeWord = wholeWord
        self.dotMatchesLineSeparators = dotMatchesLineSeparators
        self.anchorsMatchLines = anchorsMatchLines
        self.usesUnicodeWordBoundaries = usesUnicodeWordBoundaries
        self.unescapesReplacement = unescapesReplacement
        self.isLiteral = isLiteral
        self.ignoresDiacritics = ignoresDiacritics
        self.ignoresWidth = ignoresWidth
    }
}

/// 查找替换的纯函数层
public enum TextSearch {
    public static func regex(pattern: String, options: FindOptions) throws -> NSRegularExpression {
        var body = options.usesRegex ? pattern : textualPattern(for: pattern, options: options)
        // 前后不能紧挨着字母、数字、下划线（\\b 对 `foo()`、`$var`、`-x` 这类以符号开头或结尾的词不成立）
        if options.wholeWord { body = "(?<!" + wordCharacter + ")(?:" + body + ")(?!" + wordCharacter + ")" }
        var regexOptions: NSRegularExpression.Options = []
        if options.ignoresCase { regexOptions.insert(.caseInsensitive) }
        if options.usesRegex {
            if options.anchorsMatchLines { regexOptions.insert(.anchorsMatchLines) }
            if options.dotMatchesLineSeparators { regexOptions.insert(.dotMatchesLineSeparators) }
            if options.usesUnicodeWordBoundaries { regexOptions.insert(.useUnicodeWordBoundaries) }
        }
        return try NSRegularExpression(pattern: body, options: regexOptions)
    }

    /// 「全词匹配」里算作单词组成部分的字符
    static let wordCharacter = "[\\p{L}\\p{M}\\p{N}_]"

    /// 普通查找的查找词转成正则：按选项让每个字符也匹配它的等价写法、带变音符号或全角半角的变体
    static func textualPattern(for query: String, options: FindOptions) -> String {
        guard !options.isLiteral || options.ignoresDiacritics || options.ignoresWidth else {
            return NSRegularExpression.escapedPattern(for: query)
        }
        var folding: String.CompareOptions = []
        if options.ignoresDiacritics { folding.insert(.diacriticInsensitive) }
        if options.ignoresWidth { folding.insert(.widthInsensitive) }
        var pattern = ""
        for character in query.precomposedStringWithCanonicalMapping {
            let text = String(character)
            // Swift 的 String 按规范等价比较，é 和 e+◌́ 会被当成同一个，所以按 UTF-16 去重
            var variants: [String] = []
            func add(_ string: String) {
                if !variants.contains(where: { Array($0.utf16) == Array(string.utf16) }) { variants.append(string) }
            }
            add(text)
            if !options.isLiteral { add(text.decomposedStringWithCanonicalMapping) }
            if !folding.isEmpty {
                let folded = text.folding(options: folding, locale: nil)
                add(folded)
                FoldingTable.variants(of: folded, options: folding).forEach(add)
                if !options.isLiteral { variants.map(\.decomposedStringWithCanonicalMapping).forEach(add) }
            }
            if variants.count == 1 {
                pattern += NSRegularExpression.escapedPattern(for: text)
            } else {
                // 长的写在前面，免得只匹配到前一部分
                let sorted = variants.sorted { ($0 as NSString).length > ($1 as NSString).length }
                pattern += "(?:" + sorted.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|") + ")"
            }
            // 文本里另外附加的组合用变音符号
            if options.ignoresDiacritics, !character.unicodeScalars.allSatisfy({ $0.properties.generalCategory == .nonspacingMark }) {
                pattern += "\\p{Mn}*"
            }
        }
        return pattern
    }

    /// 把用户输入的替换文本解析为替换模板（语法见 ReplacementTemplate）
    public static func template(for replacement: String, options: FindOptions) -> ReplacementTemplate {
        ReplacementTemplate(replacement, usesRegex: options.usesRegex, unescapes: options.unescapesReplacement)
    }

    /// 计算替换：返回升序、互不重叠的 (区间, 替换文本)。
    /// 空匹配（`^`、`$`、前瞻等）也算：区间长度为 0，替换就是在该处插入；插入内容为空的空匹配略过。
    /// - only：只替换这些区间上的命中（nil 为全部）；excluding：跳过这些区间上的命中
    public static func replacements(in text: String, regex: NSRegularExpression, template: ReplacementTemplate,
                                    only: Set<NSRange>? = nil, excluding: Set<NSRange> = []) -> [(range: NSRange, string: String)] {
        var result: [(range: NSRange, string: String)] = []
        let bound = template.bound(to: regex)
        let string = text as NSString
        regex.enumerateMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length)) { match, _, _ in
            guard let match else { return }
            if let only, !only.contains(match.range) { return }
            if excluding.contains(match.range) { return }
            let replacement = bound.expand(match, in: string)
            if match.range.length == 0, replacement.isEmpty { return }
            result.append((match.range, replacement))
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

/// 折叠后相同的字符：「e」→ é è ê ë …，「a」→ ａ。只收常用的拉丁、希腊、西里尔、假名和全角半角区段
enum FoldingTable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var tables: [UInt: [[UInt16]: [String]]] = [:]

    private static let ranges: [ClosedRange<UInt32>] = [
        0x00C0...0x024F, 0x0370...0x03FF, 0x0400...0x04FF, 0x1E00...0x1EFF, 0x1F00...0x1FFF,
        0x3040...0x30FF, 0xFF01...0xFFEE,
    ]

    static func variants(of folded: String, options: String.CompareOptions) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        let key = Array(folded.utf16)
        if let table = tables[options.rawValue] { return table[key] ?? [] }
        var table: [[UInt16]: [String]] = [:]
        for range in ranges {
            for value in range {
                guard let scalar = Unicode.Scalar(value) else { continue }
                let original = String(Character(scalar))
                let folded = Array(original.folding(options: options, locale: nil).utf16)
                if folded != Array(original.utf16) { table[folded, default: []].append(original) }
            }
        }
        tables[options.rawValue] = table
        return table[key] ?? []
    }
}
