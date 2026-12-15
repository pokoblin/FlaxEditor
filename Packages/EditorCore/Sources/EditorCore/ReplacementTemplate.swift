import Foundation

/// 替换文本模板。
///
/// 正则模式下支持：
/// - `$0`…`$99` 捕获组（多位数字只在组存在时才连读，如只有 1 组时 `$10` 是第 1 组加字面 0）
/// - `${name}` 命名捕获组，`${12}` 编号组
/// - `\U` `\L` 之后转大写 / 小写，直到 `\E`；`\u` `\l` 只转下一个字符
/// - `\n` `\t` 换行 / 制表符，`\\` `\$` 字面字符，其余 `\x` 为字面 x
///
/// 非正则模式下整段按字面替换。
public struct ReplacementTemplate: Equatable, Sendable {
    enum Token: Equatable, Sendable {
        case literal(String)
        /// $ 后的一串数字，展开时按组数决定读几位
        case digits(String)
        /// ${12}：编号确定的组
        case group(Int)
        case named(String)
        case upper, lower, endCase, upperNext, lowerNext
    }

    let tokens: [Token]

    /// unescapes 为 false 时 \n \t 原样保留，不转成换行、制表符
    public init(_ replacement: String, usesRegex: Bool, unescapes: Bool = true) {
        tokens = usesRegex ? Self.parse(replacement, unescapes: unescapes) : [.literal(replacement)]
    }

    /// 不含捕获组和大小写转换：每处替换结果都相同
    public var isLiteral: Bool {
        tokens.allSatisfy { if case .literal = $0 { true } else { false } }
    }

    static func parse(_ text: String, unescapes: Bool = true) -> [Token] {
        var tokens: [Token] = []
        var literal = ""
        func flush() {
            if !literal.isEmpty { tokens.append(.literal(literal)); literal = "" }
        }
        let chars = Array(text)
        var index = 0
        while index < chars.count {
            let char = chars[index]
            index += 1
            switch char {
            case "\\":
                guard index < chars.count else { literal.append("\\"); continue }
                let next = chars[index]
                index += 1
                switch next {
                case "n": literal.append(unescapes ? "\n" : "\\n")
                case "t": literal.append(unescapes ? "\t" : "\\t")
                case "U": flush(); tokens.append(.upper)
                case "L": flush(); tokens.append(.lower)
                case "E": flush(); tokens.append(.endCase)
                case "u": flush(); tokens.append(.upperNext)
                case "l": flush(); tokens.append(.lowerNext)
                default: literal.append(next)
                }
            case "$":
                if index < chars.count, chars[index].isASCII, chars[index].isNumber {
                    var digits = ""
                    while index < chars.count, chars[index].isASCII, chars[index].isNumber {
                        digits.append(chars[index]); index += 1
                    }
                    flush(); tokens.append(.digits(digits))
                } else if index < chars.count, chars[index] == "{",
                          let close = chars[index...].firstIndex(of: "}"), close > index + 1 {
                    let name = String(chars[(index + 1)..<close])
                    if name.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }) {
                        flush()
                        if let number = Int(name) { tokens.append(.group(number)) } else { tokens.append(.named(name)) }
                        index = close + 1
                    } else {
                        literal.append("$")
                    }
                } else {
                    literal.append("$")
                }
            default:
                literal.append(char)
            }
        }
        flush()
        return tokens
    }

    /// 绑定到具体的正则：知道组数和组名后才能展开
    public func bound(to regex: NSRegularExpression) -> Bound {
        Bound(template: self, groupCount: regex.numberOfCaptureGroups, groupNames: Self.groupNames(in: regex.pattern))
    }

    /// 从正则源码里找出命名组（(?<name>…)，排除后顾 (?<= 和 (?<!）
    static func groupNames(in pattern: String) -> Set<String> {
        var names: Set<String> = []
        let chars = Array(pattern)
        var index = 0
        var inClass = false
        while index < chars.count {
            let char = chars[index]
            if char == "\\" { index += 2; continue }
            if inClass { if char == "]" { inClass = false }; index += 1; continue }
            if char == "[" { inClass = true; index += 1; continue }
            if char == "(", index + 2 < chars.count, chars[index + 1] == "?", chars[index + 2] == "<" {
                var end = index + 3
                var name = ""
                while end < chars.count, chars[end].isASCII, chars[end].isLetter || chars[end].isNumber {
                    name.append(chars[end]); end += 1
                }
                if end < chars.count, chars[end] == ">", let first = name.first, first.isLetter { names.insert(name) }
            }
            index += 1
        }
        return names
    }

    public struct Bound: Sendable {
        let template: ReplacementTemplate
        let groupCount: Int
        let groupNames: Set<String>

        public func expand(_ match: NSTextCheckingResult, in text: NSString) -> String {
            var output = ""
            var mode: Token?          // .upper / .lower
            var next: Token?          // .upperNext / .lowerNext
            func append(_ piece: String) {
                guard !piece.isEmpty else { return }
                var piece = piece
                switch mode {
                case .upper?: piece = piece.uppercased()
                case .lower?: piece = piece.lowercased()
                default: break
                }
                if let pending = next, let first = piece.first {
                    let head = pending == .upperNext ? String(first).uppercased() : String(first).lowercased()
                    piece = head + piece.dropFirst()
                    next = nil
                }
                output += piece
            }
            func group(_ number: Int) -> String {
                guard number < match.numberOfRanges else { return "" }
                let range = match.range(at: number)
                return range.location == NSNotFound ? "" : text.substring(with: range)
            }
            for token in template.tokens {
                switch token {
                case .literal(let string):
                    append(string)
                case .digits(let digits):
                    // 先取一位，后面的数字只在组号仍然存在时继续读
                    let values = digits.compactMap(\.wholeNumberValue)
                    var number = values[0]
                    var used = 1
                    while used < values.count, number * 10 + values[used] <= groupCount {
                        number = number * 10 + values[used]
                        used += 1
                    }
                    append(number <= groupCount ? group(number) : "")
                    if used < values.count { append(values[used...].map(String.init).joined()) }
                case .group(let number):
                    append(number <= groupCount ? group(number) : "")
                case .named(let name):
                    if groupNames.contains(name) {
                        let range = match.range(withName: name)
                        append(range.location == NSNotFound ? "" : text.substring(with: range))
                    }
                case .upper, .lower:
                    mode = token
                case .endCase:
                    mode = nil
                case .upperNext, .lowerNext:
                    next = token
                }
            }
            return output
        }
    }
}

/// 查找、替换的历史记录
public enum FindHistory {
    public static let limit = 20

    /// 把 item 放到最前（去重），超出上限的丢掉；空串不记
    public static func adding(_ item: String, to list: [String], limit: Int = FindHistory.limit) -> [String] {
        guard !item.isEmpty else { return list }
        return Array(([item] + list.filter { $0 != item }).prefix(limit))
    }

    /// 菜单里显示的标题：换行、制表显示为符号，过长截断
    public static func title(for item: String, maxLength: Int = 60) -> String {
        var title = item.replacingOccurrences(of: "\n", with: "↵").replacingOccurrences(of: "\t", with: "⇥")
        if title.count > maxLength { title = String(title.prefix(maxLength - 1)) + "…" }
        return title
    }
}
