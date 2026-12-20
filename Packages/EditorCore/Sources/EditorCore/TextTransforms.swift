import Foundation

/// 文本变换失败（如 JSON 解析出错）；offset 是出错处在被变换文本里的 UTF-16 偏移
public struct TextTransformError: Error, Equatable {
    public var message: String
    public var offset: Int?

    public init(_ message: String, offset: Int? = nil) {
        self.message = message
        self.offset = offset
    }
}

/// 作用于字符的变换（有选区时变换选中文字，否则全文）
public enum TextTransform: String, CaseIterable, Sendable {
    case toFullwidth, toHalfwidth, toFullwidthAlphanumerics, toHalfwidthAlphanumerics
    case nfc, nfd, nfkc, nfkd, nfkcCasefold
    case urlEncode, urlDecode, base64Encode, base64Decode
    case htmlEncode, htmlDecode, jsonEscape, jsonUnescape
}

/// 文本变换的纯函数层：「文本 › 变换」菜单
public enum TextTransforms {
    // MARK: 字符变换

    public static func transform(_ string: String, _ kind: TextTransform) throws -> String {
        switch kind {
        case .toFullwidth: return widen(string, alphanumericsOnly: false)
        case .toHalfwidth: return narrow(string, alphanumericsOnly: false)
        case .toFullwidthAlphanumerics: return widen(string, alphanumericsOnly: true)
        case .toHalfwidthAlphanumerics: return narrow(string, alphanumericsOnly: true)
        case .nfc: return string.precomposedStringWithCanonicalMapping
        case .nfd: return string.decomposedStringWithCanonicalMapping
        case .nfkc: return string.precomposedStringWithCompatibilityMapping
        case .nfkd: return string.decomposedStringWithCompatibilityMapping
        case .nfkcCasefold:
            // NFKC_Casefold：兼容分解、大小写折叠、去掉默认可忽略字符，再按 NFKC 组合
            let folded = string.precomposedStringWithCompatibilityMapping
                .folding(options: .caseInsensitive, locale: nil)
            let scalars = folded.unicodeScalars.filter { !$0.properties.isDefaultIgnorableCodePoint }
            return String(String.UnicodeScalarView(scalars)).precomposedStringWithCompatibilityMapping
        case .urlEncode:
            var allowed = CharacterSet.alphanumerics.intersection(CharacterSet(charactersIn: Unicode.Scalar(0)...Unicode.Scalar(0x7F)))
            allowed.insert(charactersIn: "-._~")
            return string.addingPercentEncoding(withAllowedCharacters: allowed) ?? string
        case .urlDecode:
            // 只做百分号解码；+ 原样保留（只有表单编码才把 + 当空格）
            guard let decoded = string.removingPercentEncoding else {
                throw TextTransformError(L("Not valid percent-encoded text"))
            }
            return decoded
        case .base64Encode:
            return Data(string.utf8).base64EncodedString()
        case .base64Decode:
            let compact = string.filter { !$0.isWhitespace }
            var padded = compact.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            if padded.count % 4 != 0 { padded += String(repeating: "=", count: 4 - padded.count % 4) }
            guard let data = Data(base64Encoded: padded) else {
                throw TextTransformError(L("Not valid Base64"))
            }
            guard let decoded = String(data: data, encoding: .utf8) else {
                throw TextTransformError(L("The decoded data isn’t UTF-8 text"))
            }
            return decoded
        case .htmlEncode:
            return encodeHTMLEntities(string)
        case .htmlDecode:
            return decodeHTMLEntities(string)
        case .jsonEscape:
            return escapeJSONString(string)
        case .jsonUnescape:
            return try unescapeJSONString(string)
        }
    }

    // MARK: HTML 实体、JSON 字符串转义

    static func encodeHTMLEntities(_ string: String) -> String {
        var result = ""
        result.reserveCapacity(string.utf8.count)
        for character in string {
            switch character {
            case "&": result += "&amp;"
            case "<": result += "&lt;"
            case ">": result += "&gt;"
            case "\"": result += "&quot;"
            case "'": result += "&#39;"
            default: result.append(character)
            }
        }
        return result
    }

    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{A0}",
        "copy": "©", "reg": "®", "trade": "™", "hellip": "…", "mdash": "—", "ndash": "–",
        "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "laquo": "«", "raquo": "»",
        "middot": "·", "bull": "•", "deg": "°", "times": "×", "divide": "÷", "plusmn": "±",
        "euro": "€", "pound": "£", "yen": "¥", "cent": "¢", "sect": "§", "para": "¶",
        "larr": "←", "rarr": "→", "uarr": "↑", "darr": "↓", "harr": "↔",
    ]

    /// &amp; 等常用命名实体和 &#123; / &#x1F; 数字实体；认不出的原样保留
    static func decodeHTMLEntities(_ string: String) -> String {
        guard string.contains("&") else { return string }
        var result = ""
        var rest = Substring(string)
        while let amp = rest.firstIndex(of: "&") {
            result += rest[..<amp]
            let tail = rest[rest.index(after: amp)...]
            if let semicolon = tail.prefix(32).firstIndex(of: ";") {
                let name = tail[..<semicolon]
                var decoded: String?
                if name.hasPrefix("#x") || name.hasPrefix("#X") {
                    decoded = UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
                } else if name.hasPrefix("#") {
                    decoded = UInt32(name.dropFirst()).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
                } else {
                    decoded = namedEntities[String(name)]
                }
                if let decoded {
                    result += decoded
                    rest = tail[tail.index(after: semicolon)...]
                    continue
                }
            }
            result.append("&")
            rest = tail
        }
        result += rest
        return result
    }

    /// 转成 JSON 字符串字面量里的写法（不加两边的引号；非 ASCII 字符不转）
    static func escapeJSONString(_ string: String) -> String {
        var result = ""
        result.reserveCapacity(string.utf8.count)
        for scalar in string.unicodeScalars {
            switch scalar {
            case "\"": result += "\\\""
            case "\\": result += "\\\\"
            case "\n": result += "\\n"
            case "\r": result += "\\r"
            case "\t": result += "\\t"
            case "\u{08}": result += "\\b"
            case "\u{0C}": result += "\\f"
            case _ where scalar.value < 0x20:
                result += String(format: "\\u%04X", scalar.value)
            default:
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    /// 还原 JSON 字符串里的转义（\n、\"、\uXXXX 及代理对）
    static func unescapeJSONString(_ string: String) throws -> String {
        let units = Array(string.utf16)
        var output: [UInt16] = []
        output.reserveCapacity(units.count)
        var index = 0
        func hex(at position: Int) -> UInt16? {
            guard position + 4 <= units.count else { return nil }
            return UInt16(String(utf16CodeUnits: Array(units[position..<position + 4]), count: 4), radix: 16)
        }
        while index < units.count {
            let unit = units[index]
            guard unit == 0x5C else { output.append(unit); index += 1; continue }
            guard index + 1 < units.count else { throw TextTransformError(L("Invalid escape sequence"), offset: index) }
            let next = units[index + 1]
            switch next {
            case 0x22, 0x5C, 0x2F: output.append(next)
            case 0x6E: output.append(0x0A)
            case 0x72: output.append(0x0D)
            case 0x74: output.append(0x09)
            case 0x62: output.append(0x08)
            case 0x66: output.append(0x0C)
            case 0x75:
                guard let value = hex(at: index + 2) else { throw TextTransformError(L("Invalid escape sequence"), offset: index) }
                output.append(value)
                index += 6
                continue
            default:
                throw TextTransformError(L("Invalid escape sequence"), offset: index)
            }
            index += 2
        }
        return String(utf16CodeUnits: output, count: output.count)
    }

    /// 半角 ASCII → 全角（U+FF01–U+FF5E，空格 → U+3000）
    static func widen(_ string: String, alphanumericsOnly: Bool) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in string.unicodeScalars {
            let value = scalar.value
            if alphanumericsOnly {
                let isAlnum = (0x30...0x39).contains(value) || (0x41...0x5A).contains(value) || (0x61...0x7A).contains(value)
                scalars.append(isAlnum ? Unicode.Scalar(value + 0xFEE0)! : scalar)
            } else if (0x21...0x7E).contains(value) {
                scalars.append(Unicode.Scalar(value + 0xFEE0)!)
            } else if value == 0x20 {
                scalars.append(Unicode.Scalar(0x3000)!)
            } else {
                scalars.append(scalar)
            }
        }
        return String(scalars)
    }

    /// 全角 → 半角 ASCII（只动 U+FF01–U+FF5E 和全角空格，片假名等不变）
    static func narrow(_ string: String, alphanumericsOnly: Bool) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in string.unicodeScalars {
            let value = scalar.value
            if alphanumericsOnly {
                let isAlnum = (0xFF10...0xFF19).contains(value) || (0xFF21...0xFF3A).contains(value) || (0xFF41...0xFF5A).contains(value)
                scalars.append(isAlnum ? Unicode.Scalar(value - 0xFEE0)! : scalar)
            } else if (0xFF01...0xFF5E).contains(value) {
                scalars.append(Unicode.Scalar(value - 0xFEE0)!)
            } else if value == 0x3000 {
                scalars.append(" ")
            } else {
                scalars.append(scalar)
            }
        }
        return String(scalars)
    }

    /// 对各选区（无选区时全文）做字符变换，合成一次编辑；没有变化时返回 nil
    public static func apply(_ string: String, selectedRanges: [NSRange],
                             _ transform: (String) throws -> String) throws -> EditingResult? {
        let text = string as NSString
        let selected = LineProcessing.hasSelection(selectedRanges)
        let targets = selected
            ? LineProcessing.merged(selectedRanges.filter { $0.length > 0 })
            : [NSRange(location: 0, length: text.length)]
        var replacements: [Replacement] = []
        var selections: [NSRange] = []
        var delta = 0
        for range in targets {
            let original = text.substring(with: range)
            let converted: String
            do {
                converted = try transform(original)
            } catch var error as TextTransformError {
                error.offset = error.offset.map { $0 + range.location }
                throw error
            }
            let newLength = (converted as NSString).length
            selections.append(NSRange(location: range.location + delta, length: newLength))
            if converted != original { replacements.append(Replacement(range: range, string: converted)) }
            delta += newLength - range.length
        }
        guard !replacements.isEmpty else { return nil }
        if !selected {
            let length = text.length + delta
            selections = (selectedRanges.isEmpty ? [NSRange(location: 0, length: 0)] : selectedRanges)
                .map { NSRange(location: min($0.location, length), length: 0) }
        }
        return EditingResult(replacements: replacements, selectedRanges: selections)
    }

    // MARK: JSON

    /// 格式化（indent 非 nil）或压缩（indent 为 nil）JSON；保留键的顺序和数字的原样写法
    public static func formatJSON(_ string: String, indent: String?) throws -> String {
        var formatter = JSONFormatter(string, indent: indent)
        return try formatter.run()
    }

    // MARK: XML

    /// 格式化（indent 非 nil）或压缩（indent 为 nil）XML：标签、属性、注释、CDATA 原样保留，
    /// 只调整标签之间的空白；只含文字的元素留在一行
    public static func formatXML(_ string: String, indent: String?) throws -> String {
        var parser = XMLFormatter(string)
        let nodes = try parser.parse()
        var output = ""
        XMLFormatter.write(nodes, indent: indent, depth: 0, into: &output)
        return output
    }

    // MARK: 行变换（有选区时为选区覆盖的整行，否则全文）

    /// 行首缩进转空格 / 转制表符（行首以外的制表符不动）
    public static func convertIndentation(_ string: String, selectedRanges: [NSRange], toSpaces: Bool, tabWidth: Int) -> EditingResult? {
        let width = max(1, tabWidth)
        return LineProcessing.transformLines(string, selectedRanges: selectedRanges) { lines in
            lines.map { line in
                let leading = line.prefix { $0 == " " || $0 == "\t" }
                guard !leading.isEmpty else { return line }
                var column = 0
                for char in leading { column = char == "\t" ? (column / width + 1) * width : column + 1 }
                let indent = toSpaces
                    ? String(repeating: " ", count: column)
                    : String(repeating: "\t", count: column / width) + String(repeating: " ", count: column % width)
                return indent + line.dropFirst(leading.count)
            }
        }
    }

    /// 连续多个空行（含只有空白的行）合并成一个
    public static func mergeBlankLines(_ string: String, selectedRanges: [NSRange]) -> EditingResult? {
        LineProcessing.transformLines(string, selectedRanges: selectedRanges) { lines in
            var result: [String] = []
            var previousBlank = false
            for line in lines {
                let blank = line.allSatisfy { $0 == " " || $0 == "\t" || $0 == "\r" }
                if blank, previousBlank { continue }
                result.append(blank ? "" : line)
                previousBlank = blank
            }
            return result
        }
    }

    /// 每行加前缀 / 后缀（skipEmpty 时空行不加）
    public static func addAffixes(_ string: String, selectedRanges: [NSRange], prefix: String, suffix: String,
                                  skipEmpty: Bool = false) -> EditingResult? {
        LineProcessing.transformLines(string, selectedRanges: selectedRanges) { lines in
            lines.map { line in skipEmpty && line.isEmpty ? line : prefix + line + suffix }
        }
    }

    public struct LineNumbering: Equatable, Sendable {
        public var start: Int
        public var step: Int
        /// 补零到相同位数
        public var zeroPadded: Bool
        public var separator: String

        public init(start: Int = 1, step: Int = 1, zeroPadded: Bool = false, separator: String = ". ") {
            self.start = start
            self.step = step
            self.zeroPadded = zeroPadded
            self.separator = separator
        }

        public func numbers(count: Int) -> [String] {
            let values = (0..<count).map { start + $0 * step }
            let width = values.map { String(abs($0)).count }.max() ?? 1
            return values.map { value in
                guard zeroPadded else { return String(value) }
                let digits = String(abs(value))
                return (value < 0 ? "-" : "") + String(repeating: "0", count: width - digits.count) + digits
            }
        }
    }

    /// 行编号
    public static func numberLines(_ string: String, selectedRanges: [NSRange], numbering: LineNumbering) -> EditingResult? {
        LineProcessing.transformLines(string, selectedRanges: selectedRanges) { lines in
            zip(numbering.numbers(count: lines.count), lines).map { $0 + numbering.separator + $1 }
        }
    }

    /// 按行长度排序（字符数，稳定排序）
    public static func sortByLength(_ string: String, selectedRanges: [NSRange], descending: Bool = false) -> EditingResult? {
        LineProcessing.transformLines(string, selectedRanges: selectedRanges) { lines in
            lines.enumerated().sorted { a, b in
                let (la, lb) = (a.element.count, b.element.count)
                if la != lb { return descending ? la > lb : la < lb }
                return a.offset < b.offset
            }.map(\.element)
        }
    }

    /// 统计重复行（类似 sort | uniq -c）：按次数降序，次数相同按首次出现的顺序
    public static func countDuplicateLines(_ string: String, selectedRanges: [NSRange]) -> String {
        let lines = LineProcessing.targetLines(string, selectedRanges: selectedRanges)
        var counts: [String: Int] = [:]
        var order: [String] = []
        for line in lines {
            if counts[line] == nil { order.append(line) }
            counts[line, default: 0] += 1
        }
        let sorted = order.enumerated().sorted { a, b in
            let (ca, cb) = (counts[a.element]!, counts[b.element]!)
            return ca != cb ? ca > cb : a.offset < b.offset
        }.map(\.element)
        let width = String(counts.values.max() ?? 0).count
        return sorted.map { line in
            let count = String(counts[line]!)
            return String(repeating: " ", count: width - count.count) + count + "  " + line
        }.joined(separator: "\n") + "\n"
    }

    // MARK: 包裹选区

    /// 用前后缀包裹每个选区；空选区插入一对并把光标放在中间
    public static func wrap(_ string: String, selectedRanges: [NSRange], prefix: String, suffix: String) -> EditingResult? {
        guard !selectedRanges.isEmpty, !(prefix.isEmpty && suffix.isEmpty) else { return nil }
        let text = string as NSString
        let prefixLength = (prefix as NSString).length, suffixLength = (suffix as NSString).length
        var replacements: [Replacement] = []
        var selections: [NSRange] = []
        var delta = 0
        for range in selectedRanges.sorted(by: { $0.location < $1.location }) {
            let location = min(range.location, text.length)
            let range = NSRange(location: location, length: min(range.length, text.length - location))
            if let last = replacements.last, range.location < NSMaxRange(last.range) { continue }
            replacements.append(Replacement(range: range, string: prefix + text.substring(with: range) + suffix))
            selections.append(NSRange(location: range.location + delta + prefixLength, length: range.length))
            delta += prefixLength + suffixLength
        }
        return EditingResult(replacements: replacements, selectedRanges: selections)
    }

    /// 包裹预设的结束符
    public static func closing(for opening: String) -> String {
        switch opening {
        case "(": return ")"
        case "[": return "]"
        case "{": return "}"
        case "<": return ">"
        case "“": return "”"
        case "「": return "」"
        default: return opening
        }
    }
}

// MARK: - JSON 格式化

/// 逐字符检查 JSON 语法并重新排版（不经过 JSONSerialization，键序、数字写法原样保留）
struct JSONFormatter {
    private let chars: [unichar]
    private let indent: String?
    private var index = 0
    private var output = ""
    private var depth = 0
    /// 嵌套层数上限：逐层递归解析，过深会把栈用完
    static let maxDepth = 512

    init(_ string: String, indent: String?) {
        chars = Array(string.utf16)
        self.indent = indent
    }

    mutating func run() throws -> String {
        skipWhitespace()
        guard index < chars.count else { throw error(L("The text is empty")) }
        try value()
        skipWhitespace()
        guard index >= chars.count else { throw error(L("Unexpected text after the JSON value")) }
        return output
    }

    private func error(_ message: String) -> TextTransformError {
        TextTransformError(message, offset: min(index, chars.count))
    }

    private var current: unichar? { index < chars.count ? chars[index] : nil }

    private mutating func skipWhitespace() {
        while let c = current, c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D { index += 1 }
    }

    private mutating func newline() {
        guard let indent else { return }
        output += "\n" + String(repeating: indent, count: depth)
    }

    private mutating func value() throws {
        guard let c = current else { throw error(L("Unexpected end of text")) }
        switch c {
        case 0x7B: try container(close: 0x7D, isObject: true)   // {
        case 0x5B: try container(close: 0x5D, isObject: false)  // [
        case 0x22: try string()
        case 0x2D, 0x30...0x39: try number()
        case 0x74: try literal("true")
        case 0x66: try literal("false")
        case 0x6E: try literal("null")
        default: throw error(L("Unexpected character"))
        }
    }

    private mutating func container(close: unichar, isObject: Bool) throws {
        output.append(Character(UnicodeScalar(chars[index])!))
        index += 1
        skipWhitespace()
        if current == close {
            output.append(Character(UnicodeScalar(close)!))
            index += 1
            return
        }
        guard depth < Self.maxDepth else { throw error(L("The JSON is nested too deeply")) }
        depth += 1
        var first = true
        while true {
            if !first { output += "," }
            first = false
            newline()
            if isObject {
                guard current == 0x22 else { throw error(L("Expected a string key")) }
                try string()
                skipWhitespace()
                guard current == 0x3A else { throw error(L("Expected “:”")) }
                index += 1
                output += indent == nil ? ":" : ": "
                skipWhitespace()
            }
            try value()
            skipWhitespace()
            if current == 0x2C { index += 1; skipWhitespace(); continue }
            if current == close { break }
            throw error(isObject ? L("Expected “,” or “}”") : L("Expected “,” or “]”"))
        }
        index += 1
        depth -= 1
        newline()
        output.append(Character(UnicodeScalar(close)!))
    }

    private mutating func string() throws {
        let start = index
        index += 1
        while true {
            guard let c = current else { index = start; throw error(L("Unterminated string")) }
            if c == 0x22 { index += 1; break }
            if c < 0x20 { throw error(L("Control character in string")) }
            if c == 0x5C {
                index += 1
                guard let e = current else { throw error(L("Unterminated string")) }
                switch e {
                case 0x22, 0x5C, 0x2F, 0x62, 0x66, 0x6E, 0x72, 0x74: index += 1
                case 0x75:
                    for offset in 1...4 {
                        guard index + offset < chars.count, isHex(chars[index + offset]) else { throw error(L("Invalid escape sequence")) }
                    }
                    index += 5
                default: throw error(L("Invalid escape sequence"))
                }
                continue
            }
            index += 1
        }
        output += String(utf16CodeUnits: Array(chars[start..<index]), count: index - start)
    }

    private func isHex(_ c: unichar) -> Bool {
        (0x30...0x39).contains(c) || (0x41...0x46).contains(c) || (0x61...0x66).contains(c)
    }

    private mutating func number() throws {
        let start = index
        if current == 0x2D { index += 1 }
        func digits() -> Int {
            var count = 0
            while let c = current, (0x30...0x39).contains(c) { index += 1; count += 1 }
            return count
        }
        if current == 0x30 {
            index += 1
        } else if digits() == 0 {
            throw error(L("Invalid number"))
        }
        if current == 0x2E {
            index += 1
            guard digits() > 0 else { throw error(L("Invalid number")) }
        }
        if current == 0x65 || current == 0x45 {
            index += 1
            if current == 0x2B || current == 0x2D { index += 1 }
            guard digits() > 0 else { throw error(L("Invalid number")) }
        }
        output += String(utf16CodeUnits: Array(chars[start..<index]), count: index - start)
    }

    private mutating func literal(_ word: String) throws {
        let units = Array(word.utf16)
        guard index + units.count <= chars.count, Array(chars[index..<(index + units.count)]) == units else {
            throw error(L("Unexpected character"))
        }
        index += units.count
        output += word
    }
}


/// XML 格式化：先切成节点树（不解析属性和实体），再按层级输出
struct XMLFormatter {
    indirect enum Node {
        /// start 为开始标签原文；selfClosing 时没有 end
        case element(name: String, start: String, children: [Node], end: String?)
        case text(String)
        /// 注释、CDATA、处理指令、DOCTYPE：原样输出
        case raw(String)
    }

    private let chars: [unichar]
    private var index = 0
    /// 元素嵌套层数上限：输出和释放节点树都是递归的，过深会把栈用完
    static let maxDepth = 512

    init(_ string: String) { chars = Array(string.utf16) }

    private func text(_ range: Range<Int>) -> String { String(utf16CodeUnits: Array(chars[range]), count: range.count) }

    private func hasPrefix(_ prefix: String, at position: Int) -> Bool {
        let units = Array(prefix.utf16)
        guard position + units.count <= chars.count else { return false }
        return Array(chars[position..<position + units.count]) == units
    }

    /// 从 position 起找 terminator，返回其后的位置
    private func find(_ terminator: String, from position: Int) -> Int? {
        let units = Array(terminator.utf16)
        var i = position
        while i + units.count <= chars.count {
            if chars[i] == units[0], Array(chars[i..<i + units.count]) == units { return i + units.count }
            i += 1
        }
        return nil
    }

    /// 标签结尾的 >（跳过引号里的 >）
    private func tagEnd(from position: Int) -> Int? {
        var i = position
        var quote: unichar?
        while i < chars.count {
            let c = chars[i]
            if let q = quote { if c == q { quote = nil } } else if c == 0x22 || c == 0x27 { quote = c } else if c == 0x3E { return i + 1 }
            i += 1
        }
        return nil
    }

    private func tagName(_ range: Range<Int>) -> String {
        var end = range.lowerBound
        while end < range.upperBound {
            let c = chars[end]
            if c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0x2F || c == 0x3E { break }
            end += 1
        }
        return text(range.lowerBound..<end)
    }

    mutating func parse() throws -> [Node] {
        var stack: [(name: String, start: String, offset: Int, children: [Node])] = [("", "", 0, [])]
        func append(_ node: Node) { stack[stack.count - 1].children.append(node) }
        while index < chars.count {
            let start = index
            guard chars[index] == 0x3C else {
                while index < chars.count, chars[index] != 0x3C { index += 1 }
                append(.text(text(start..<index)))
                continue
            }
            if hasPrefix("<!--", at: index) {
                guard let end = find("-->", from: index + 4) else { throw TextTransformError(L("The comment isn’t closed"), offset: start) }
                index = end
                append(.raw(text(start..<end)))
            } else if hasPrefix("<![CDATA[", at: index) {
                guard let end = find("]]>", from: index + 9) else { throw TextTransformError(L("The CDATA section isn’t closed"), offset: start) }
                index = end
                append(.raw(text(start..<end)))
            } else if hasPrefix("<?", at: index) {
                guard let end = find("?>", from: index + 2) else { throw TextTransformError(L("The tag isn’t closed"), offset: start) }
                index = end
                append(.raw(text(start..<end)))
            } else if hasPrefix("<!", at: index) {
                // DOCTYPE 可能带 [ ] 内部子集
                var i = index + 2
                var depth = 0
                while i < chars.count {
                    if chars[i] == 0x5B { depth += 1 } else if chars[i] == 0x5D { depth -= 1 } else if chars[i] == 0x3E, depth <= 0 { break }
                    i += 1
                }
                guard i < chars.count else { throw TextTransformError(L("The tag isn’t closed"), offset: start) }
                index = i + 1
                append(.raw(text(start..<index)))
            } else if hasPrefix("</", at: index) {
                guard let end = tagEnd(from: index + 2) else { throw TextTransformError(L("The tag isn’t closed"), offset: start) }
                index = end
                let name = tagName(start + 2..<end - 1)
                guard stack.count > 1 else { throw TextTransformError(L("Unexpected closing tag </%@>", name), offset: start) }
                let open = stack.removeLast()
                guard open.name == name else { throw TextTransformError(L("Expected </%@>", open.name), offset: start) }
                append(.element(name: open.name, start: open.start, children: open.children, end: text(start..<end)))
            } else {
                guard let end = tagEnd(from: index + 1) else { throw TextTransformError(L("The tag isn’t closed"), offset: start) }
                index = end
                let name = tagName(start + 1..<end - 1)
                let raw = text(start..<end)
                if end - start >= 2, chars[end - 2] == 0x2F {
                    append(.element(name: name, start: raw, children: [], end: nil))
                } else {
                    guard stack.count <= Self.maxDepth else { throw TextTransformError(L("The XML is nested too deeply"), offset: start) }
                    stack.append((name, raw, start, []))
                }
            }
        }
        if stack.count > 1, let open = stack.last {
            throw TextTransformError(L("The element <%@> isn’t closed", open.name), offset: open.offset)
        }
        return stack[0].children
    }

    private static func isBlank(_ string: String) -> Bool { string.allSatisfy(\.isWhitespace) }

    private static func writeVerbatim(_ nodes: [Node], into output: inout String) {
        for node in nodes {
            switch node {
            case .raw(let string), .text(let string):
                output += string
            case .element(_, let start, let children, let end):
                output += start
                writeVerbatim(children, into: &output)
                if let end { output += end }
            }
        }
    }

    static func write(_ nodes: [Node], indent: String?, depth: Int, into output: inout String) {
        let nodes = nodes.filter { if case .text(let string) = $0 { return !isBlank(string) }; return true }
        for node in nodes {
            if let indent {
                if !output.isEmpty { output += "\n" }
                output += String(repeating: indent, count: depth)
            }
            switch node {
            case .raw(let string):
                output += string
            case .text(let string):
                output += indent == nil ? string : string.trimmingCharacters(in: .whitespacesAndNewlines)
            case .element(_, let start, let children, let end):
                output += start
                guard let end else { continue }
                let content = children.filter { if case .text(let string) = $0 { return !isBlank(string) }; return true }
                let hasText = content.contains { if case .text = $0 { return true }; return false }
                if hasText, content.count > 1 {
                    // 混合内容（文字和标签交错，如 <p>Hello <b>world</b></p>）：空白有意义，整段原样输出
                    writeVerbatim(children, into: &output)
                    output += end
                } else if content.isEmpty {
                    output += end
                } else if content.count == 1, case .text(let string) = content[0] {
                    output += indent == nil ? string : string.trimmingCharacters(in: .whitespacesAndNewlines)
                    output += end
                } else {
                    write(content, indent: indent, depth: depth + 1, into: &output)
                    if let indent { output += "\n" + String(repeating: indent, count: depth) }
                    output += end
                }
            }
        }
    }
}
