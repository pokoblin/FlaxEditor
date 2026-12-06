import Foundation

/// 高亮记号种类。声明顺序即优先级：同一位置多条规则都能匹配时，排在前面的种类胜出。
/// 注释、字符串、字符排在最前，所以字符串里的「//」、注释里的引号都不会被误判。
public enum TokenKind: String, CaseIterable, Sendable {
    case comment, string, character, attribute, keyword, value, command, type, variable, number

    /// 语法定义文件里对应的键（复数）
    public var jsonKey: String { rawValue + "s" }
}

public struct SyntaxToken: Equatable, Sendable {
    public let range: NSRange
    public let kind: TokenKind

    public init(range: NSRange, kind: TokenKind) {
        self.range = range
        self.kind = kind
    }
}

/// 一条已编译成正则片段的规则
public struct SyntaxRule: Equatable, Sendable {
    public let kind: TokenKind
    public let pattern: String
}

/// 一种语言的语法定义（从 Syntaxes/*.json 读取）。
///
/// 解析方式：全部规则合并成一个交替正则，从左到右单遍扫描。每个位置取最先出现的匹配，
/// 已被注释或字符串覆盖的文本不会再被其他规则匹配；同一位置多条规则能匹配时按 TokenKind 优先级。
public final class SyntaxDefinition: @unchecked Sendable {
    public struct BlockComment: Equatable, Sendable {
        public let begin: String
        public let end: String
    }

    public let name: String
    /// 小写扩展名（不含点）
    public let extensions: Set<String>
    /// 完整文件名（如 Makefile）
    public let fileNames: Set<String>
    /// 首行 #! 中的解释器名（如 python3、bash）
    public let interpreters: Set<String>
    public let lineComment: String?
    public let blockComment: BlockComment?
    public let rules: [SyntaxRule]
    public let outlineRules: [OutlineRule]
    /// 自动补全的配对和缩进规则
    public internal(set) var editing: EditingRules = .standard

    private let regex: NSRegularExpression?
    /// rules[i] 在合并正则中的捕获组序号
    private let groupIndices: [Int]
    /// 编译错误（定义有误时）
    public let error: String?

    public init(name: String, extensions: [String] = [], fileNames: [String] = [], interpreters: [String] = [],
                lineComment: String? = nil, blockComment: BlockComment? = nil, rules: [SyntaxRule],
                outlineRules: [OutlineRule] = []) {
        self.outlineRules = outlineRules
        self.name = name
        self.extensions = Set(extensions.map { $0.lowercased() })
        self.fileNames = Set(fileNames)
        self.interpreters = Set(interpreters)
        self.lineComment = lineComment
        self.blockComment = blockComment
        // 按种类优先级稳定排序
        let order = Dictionary(uniqueKeysWithValues: TokenKind.allCases.enumerated().map { ($1, $0) })
        let rules = rules.enumerated()
            .sorted { (order[$0.element.kind]!, $0.offset) < (order[$1.element.kind]!, $1.offset) }
            .map(\.element)
        self.rules = rules

        var parts: [String] = []
        var indices: [Int] = []
        var group = 1
        var failure: String?
        for rule in rules {
            guard let single = try? NSRegularExpression(pattern: rule.pattern) else {
                failure = "\(rule.kind.jsonKey) 规则无效：\(rule.pattern)"
                break
            }
            indices.append(group)
            parts.append("(" + Self.renumberBackreferences(rule.pattern, offset: group) + ")")
            group += 1 + single.numberOfCaptureGroups
        }
        var compiled: NSRegularExpression?
        if failure == nil {
            if parts.isEmpty {
                failure = "没有规则"
            } else {
                do {
                    compiled = try NSRegularExpression(pattern: parts.joined(separator: "|"), options: [.anchorsMatchLines])
                } catch {
                    failure = "合并正则无效：\(error.localizedDescription)"
                }
            }
        }
        regex = compiled
        error = failure
        groupIndices = indices
    }

    /// 定义是否可用
    public var isValid: Bool { error == nil && regex != nil }

    /// 对 range 内的文本分词（默认全文）。isCancelled 返回 true 时提前结束并返回已得到的部分。
    public func tokenize(_ text: String, in range: NSRange? = nil, isCancelled: () -> Bool = { false }) -> [SyntaxToken] {
        guard let regex else { return [] }
        let range = range ?? NSRange(location: 0, length: (text as NSString).length)
        var tokens: [SyntaxToken] = []
        var count = 0
        let rules = rules
        let groupIndices = groupIndices
        regex.enumerateMatches(in: text, options: [], range: range) { match, _, stop in
            guard let match, match.range.length > 0 else { return }
            count += 1
            if count & 0xFFF == 0, isCancelled() { stop.pointee = true; return }
            for index in rules.indices where match.range(at: groupIndices[index]).location != NSNotFound {
                tokens.append(SyntaxToken(range: match.range, kind: rules[index].kind))
                break
            }
        }
        return tokens
    }

    /// 合并后捕获组序号会变，规则里的 \1 这类反向引用要加上偏移
    static func renumberBackreferences(_ pattern: String, offset: Int) -> String {
        var result = ""
        var iterator = pattern.makeIterator()
        while let character = iterator.next() {
            guard character == "\\", let next = iterator.next() else {
                result.append(character)
                continue
            }
            if let digit = next.wholeNumberValue, digit > 0 {
                result += "\\\(digit + offset)"
            } else {
                result.append(character)
                result.append(next)
            }
        }
        return result
    }
}

// MARK: - 定义文件

/// 语法定义文件格式：
/// ```json
/// {
///   "name": "Swift",
///   "extensions": ["swift"], "filenames": [], "interpreters": [],
///   "lineComment": "//", "blockComment": { "begin": "/*", "end": "*/" },
///   "keywords": [ { "words": ["if", "else"] } ],
///   "strings":  [ { "begin": "\"", "end": "\"", "escape": "\\" } ],
///   "numbers":  [ { "regex": "\\b\\d+\\b" } ]
/// }
/// ```
/// 规则键：comments strings characters attributes keywords values commands types variables numbers。
/// 每条规则三选一：words（词表）、regex（正则）、begin/end（配对，可带 escape、multiline）。
/// 都可加 "ignoreCase": true。没写 comments 时由 lineComment / blockComment 生成。
///
/// 大纲："outline": [ { "regex": "^\\s*func\\s+(\\w+)", "name": 1, "kind": "function" } ]，
/// 逐行匹配（^ $ 按行），name 是名称所在捕获组，可选 level（以该组长度为层级）、inComments（只在注释里匹配，如 MARK）。
public struct SyntaxFile: Decodable {
    public struct Rule: Decodable {
        public var words: [String]?
        public var regex: String?
        public var begin: String?
        public var end: String?
        public var escape: String?
        public var multiline: Bool?
        public var ignoreCase: Bool?
    }

    public struct Outline: Decodable {
        public var regex: String
        public var name: Int?
        public var kind: String
        public var level: Int?
        public var inComments: Bool?
    }

    public struct Block: Decodable {
        public var begin: String
        public var end: String
    }

    /// 缩进规则：increase 匹配光标前的文本时回车多缩进一级；decrease 在输入后匹配当前行时少缩进一级
    public struct Indent: Decodable {
        public var increase: String?
        public var decrease: String?
    }

    public var name: String
    public var extensions: [String]
    public var filenames: [String]
    public var interpreters: [String]
    public var lineComment: String?
    public var blockComment: Block?
    public var rules: [TokenKind: [Rule]]
    public var outline: [Outline]
    /// 自动补全的配对，如 ["()", "[]", "{}", "\"\""]；省略时用默认配对
    public var pairs: [String]?
    /// 省略时按括号缩进
    public var indent: Indent?

    private struct Key: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(_ string: String) { stringValue = string }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        name = try container.decode(String.self, forKey: Key("name"))
        extensions = try container.decodeIfPresent([String].self, forKey: Key("extensions")) ?? []
        filenames = try container.decodeIfPresent([String].self, forKey: Key("filenames")) ?? []
        interpreters = try container.decodeIfPresent([String].self, forKey: Key("interpreters")) ?? []
        lineComment = try container.decodeIfPresent(String.self, forKey: Key("lineComment"))
        blockComment = try container.decodeIfPresent(Block.self, forKey: Key("blockComment"))
        outline = try container.decodeIfPresent([Outline].self, forKey: Key("outline")) ?? []
        pairs = try container.decodeIfPresent([String].self, forKey: Key("pairs"))
        indent = try container.decodeIfPresent(Indent.self, forKey: Key("indent"))
        var rules: [TokenKind: [Rule]] = [:]
        for kind in TokenKind.allCases {
            if let list = try container.decodeIfPresent([Rule].self, forKey: Key(kind.jsonKey)) {
                rules[kind] = list
            }
        }
        self.rules = rules
    }

    public func makeDefinition() throws -> SyntaxDefinition {
        var compiled: [SyntaxRule] = []
        var commentRules = rules[.comment]
        if commentRules == nil {
            var derived: [Rule] = []
            if let lineComment { derived.append(Rule(begin: lineComment, end: "\n")) }
            if let blockComment { derived.append(Rule(begin: blockComment.begin, end: blockComment.end, multiline: true)) }
            commentRules = derived
        }
        for kind in TokenKind.allCases {
            let list = kind == .comment ? (commentRules ?? []) : (rules[kind] ?? [])
            for rule in list {
                compiled.append(SyntaxRule(kind: kind, pattern: try Self.pattern(for: rule, in: name)))
            }
        }
        let outlineRules = try outline.map { spec -> OutlineRule in
            guard let regex = try? NSRegularExpression(pattern: spec.regex, options: [.anchorsMatchLines]) else {
                throw InvalidRule(description: "\(name)：outline 正则无效：\(spec.regex)")
            }
            return OutlineRule(regex: regex, nameGroup: spec.name ?? 1, kind: spec.kind,
                               levelGroup: spec.level, matchesInComments: spec.inComments ?? false)
        }
        let definition = SyntaxDefinition(
            name: name, extensions: extensions, fileNames: filenames, interpreters: interpreters,
            lineComment: lineComment,
            blockComment: blockComment.map { SyntaxDefinition.BlockComment(begin: $0.begin, end: $0.end) },
            rules: compiled, outlineRules: outlineRules)
        func compile(_ pattern: String?, _ key: String) throws -> NSRegularExpression? {
            guard let pattern, !pattern.isEmpty else { return nil }
            guard let regex = try? NSRegularExpression(pattern: pattern) else {
                throw InvalidRule(description: "\(name)：indent.\(key) 正则无效：\(pattern)")
            }
            return regex
        }
        var editing = EditingRules.standard
        if let pairs { editing.pairs = EditingRules.pairs(pairs) }
        if let indent {
            editing.increaseIndent = try compile(indent.increase, "increase")
            editing.decreaseIndent = try compile(indent.decrease, "decrease")
        }
        definition.editing = editing
        return definition
    }

    public struct InvalidRule: Error, CustomStringConvertible {
        public let description: String
    }

    static func pattern(for rule: Rule, in name: String) throws -> String {
        var pattern: String
        if let words = rule.words, !words.isEmpty {
            pattern = "(?:" + words.sorted { $0.count > $1.count }.map(wordPattern).joined(separator: "|") + ")"
        } else if let regex = rule.regex {
            pattern = regex
        } else if let begin = rule.begin {
            pattern = pairPattern(begin: begin, end: rule.end ?? begin, escape: rule.escape, multiline: rule.multiline ?? false)
        } else {
            throw InvalidRule(description: "\(name)：规则缺少 words / regex / begin")
        }
        if rule.ignoreCase == true { pattern = "(?i:" + pattern + ")" }
        return pattern
    }

    private static func isWordCharacter(_ character: Character?) -> Bool {
        guard let character else { return false }
        return character.isLetter || character.isNumber || character == "_"
    }

    /// 词表项：两端是单词字符时加 \b
    static func wordPattern(_ word: String) -> String {
        (isWordCharacter(word.first) ? "\\b" : "")
            + NSRegularExpression.escapedPattern(for: word)
            + (isWordCharacter(word.last) ? "\\b" : "")
    }

    /// begin…end 配对。单行配对在行尾截止；未闭合的块一直到文末。
    static func pairPattern(begin: String, end: String, escape: String?, multiline: Bool) -> String {
        let b = NSRegularExpression.escapedPattern(for: begin)
        if end == "\n" {
            // 行注释：到行尾
            return b + "[^\\n]*"
        }
        let e = NSRegularExpression.escapedPattern(for: end)
        let any = multiline ? "[\\s\\S]" : "[^\\n]"
        let stop = multiline ? "\\z" : "$"
        var body = ""
        if let escape, !escape.isEmpty {
            body += NSRegularExpression.escapedPattern(for: escape) + "[\\s\\S]|"
        }
        // 结束符是单个字符时用字符类，避免逐字符前瞻
        if end.utf16.count == 1, (escape ?? "").utf16.count <= 1 {
            let excluded = classEscaped(end) + (escape.map(classEscaped) ?? "") + (multiline ? "" : "\\n")
            body += "[^" + excluded + "]"
        } else {
            body += "(?!" + e + ")" + any
        }
        return b + "(?:" + body + ")*(?:" + e + "|" + stop + ")"
    }

    /// 放进字符类里的单个字符
    private static func classEscaped(_ character: String) -> String {
        character.isEmpty ? "" : "\\" + character
    }
}

extension SyntaxFile.Rule {
    init(begin: String, end: String, multiline: Bool = false) {
        self.begin = begin
        self.end = end
        self.multiline = multiline
    }
}

// MARK: - 内置定义

/// 内置语法定义与语言识别
public enum SyntaxDefinitions {
    private static let loaded: (definitions: [SyntaxDefinition], errors: [String]) = {
        guard let directory = Bundle.module.url(forResource: "Syntaxes", withExtension: nil),
              let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        else { return ([], ["找不到 Syntaxes 目录"]) }
        var errors: [String] = []
        let definitions = files.filter { $0.pathExtension == "json" }.compactMap { url -> SyntaxDefinition? in
            do {
                let file = try JSONDecoder().decode(SyntaxFile.self, from: Data(contentsOf: url))
                let definition = try file.makeDefinition()
                if let error = definition.error { errors.append("\(url.lastPathComponent)：\(error)") }
                return definition
            } catch {
                errors.append("\(url.lastPathComponent)：\(error)")
                return nil
            }
        }
        return (definitions.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }, errors)
    }()

    /// 全部内置定义（按名称排序）
    public static var all: [SyntaxDefinition] { loaded.definitions }

    /// 读取失败的定义文件及原因（测试用）
    public static var loadErrors: [String] { loaded.errors }

    public static func named(_ name: String) -> SyntaxDefinition? {
        all.first { $0.name == name }
    }

    /// 识别顺序：完整文件名 → 扩展名 → 首行 #!
    public static func detect(fileName: String?, firstLine: String?) -> SyntaxDefinition? {
        if let fileName {
            let name = (fileName as NSString).lastPathComponent
            if let match = all.first(where: { $0.fileNames.contains(name) }) { return match }
            let ext = (name as NSString).pathExtension.lowercased()
            if !ext.isEmpty, let match = all.first(where: { $0.extensions.contains(ext) }) { return match }
        }
        guard let line = firstLine, line.hasPrefix("#!") else { return nil }
        // #!/usr/bin/env python3 → python3；#!/bin/bash → bash
        let parts = line.dropFirst(2).split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        var interpreter = parts.first.map { ($0 as NSString).lastPathComponent } ?? ""
        if interpreter == "env" { interpreter = parts.dropFirst().first { !$0.hasPrefix("-") && !$0.contains("=") } ?? "" }
        if let match = all.first(where: { $0.interpreters.contains(interpreter) }) { return match }
        // python3.12 之类带版本号的
        let base = String(interpreter.prefix { !$0.isNumber && $0 != "." })
        return all.first { $0.interpreters.contains(base) }
    }
}
