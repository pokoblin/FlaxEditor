import Foundation

/// 高亮记号种类。声明顺序即优先级：同一位置多条规则都能匹配时，排在前面的种类胜出。
/// 注释、字符串、字符排在最前，所以字符串里的「//」、注释里的引号都不会被误判。
public enum TokenKind: String, CaseIterable, Sendable {
    case comment, string, character, attribute, keyword, value, command, type, variable, number
    /// 以下几种主要由 tree-sitter 高亮产生（正则定义也可以用）
    case function, property, constant, `operator`, punctuation

    /// 语法定义文件里对应的键（复数）
    public var jsonKey: String { self == .property ? "properties" : rawValue + "s" }

    /// 注释、字符串、字符：括号匹配、大纲和折叠要跳过的内容
    public var isProtected: Bool { self == .comment || self == .string || self == .character }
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
    /// 对应的 tree-sitter 语法（没有时只用正则高亮）
    public internal(set) var treeSitter: TreeSitterSpec?
    /// 词表规则里的词（关键字、类型、命令等），给单词补全用
    public internal(set) var vocabulary: [String: TokenKind] = [:]

    private let regex: NSRegularExpression?
    /// rules[i] 在合并正则中的捕获组序号
    private let groupIndices: [Int]
    /// 找注释、字符串、字符用的合并正则（tree-sitter 负责上色时，大纲、折叠和括号匹配只需要这几种）
    private let protectedRegex: NSRegularExpression?
    private let protectedRules: [SyntaxRule]
    private let protectedGroupIndices: [Int]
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

        let compiled = Self.combine(rules)
        regex = compiled.regex
        error = compiled.failure
        groupIndices = compiled.indices
        // 其他种类的规则要是能盖住字符串、注释的开头（如 JSON 的键、XML 的 <?…?>），也要留着，
        // 否则会把它们里面的引号当成字符串；只有以 \b 开头、不含引号和注释符号的词类规则（关键字、类型、数字）可以去掉，
        // 这些正好最费时
        let protected = rules.filter { $0.kind.isProtected || Self.mayCoverProtectedStart($0.pattern) }
        let compiledProtected = compiled.failure == nil && !protected.isEmpty ? Self.combine(protected) : (regex: nil, indices: [], failure: nil)
        protectedRules = protected
        protectedRegex = compiledProtected.regex
        protectedGroupIndices = compiledProtected.indices
    }

    /// 规则的匹配里可能出现字符串或注释的开头（保守判断）
    static func mayCoverProtectedStart(_ pattern: String) -> Bool {
        var rest = Substring(pattern)
        for prefix in ["(?i:", "(?:"] where rest.hasPrefix(prefix) { rest = rest.dropFirst(prefix.count) }
        guard rest.hasPrefix("\\b") else { return true }
        return pattern.contains { "\"'`/#-;%<!*".contains($0) }
    }

    /// 把规则合并成一个正则（每条规则一个外层捕获组），并记下各规则的捕获组序号
    private static func combine(_ rules: [SyntaxRule]) -> (regex: NSRegularExpression?, indices: [Int], failure: String?) {
        var parts: [String] = []
        var indices: [Int] = []
        var group = 1
        for rule in rules {
            guard let single = try? NSRegularExpression(pattern: rule.pattern) else {
                return (nil, indices, L("Invalid %@ rule: %@", rule.kind.jsonKey, rule.pattern))
            }
            indices.append(group)
            parts.append("(" + Self.renumberBackreferences(rule.pattern, offset: group) + ")")
            group += 1 + single.numberOfCaptureGroups
        }
        guard !parts.isEmpty else { return (nil, indices, L("No rules")) }
        do {
            return (try NSRegularExpression(pattern: parts.joined(separator: "|"), options: [.anchorsMatchLines]), indices, nil)
        } catch {
            return (nil, indices, L("Invalid combined regular expression: %@", error.localizedDescription))
        }
    }

    /// 定义是否可用
    public var isValid: Bool { error == nil && regex != nil }

    /// 对 range 内的文本分词（默认全文）。isCancelled 返回 true 时提前结束并返回已得到的部分。
    /// protectedOnly 为 true 时只找注释、字符串和字符（比全部规则快得多）。
    public func tokenize(_ text: String, in range: NSRange? = nil, protectedOnly: Bool = false,
                         isCancelled: () -> Bool = { false }) -> [SyntaxToken] {
        guard let regex = protectedOnly ? protectedRegex : regex else { return [] }
        let range = range ?? NSRange(location: 0, length: (text as NSString).length)
        var tokens: [SyntaxToken] = []
        var count = 0
        let rules = protectedOnly ? protectedRules : rules
        let groupIndices = protectedOnly ? protectedGroupIndices : groupIndices
        regex.enumerateMatches(in: text, options: [], range: range) { match, _, stop in
            guard let match, match.range.length > 0 else { return }
            count += 1
            if count & 0xFFF == 0, isCancelled() { stop.pointee = true; return }
            for index in rules.indices where match.range(at: groupIndices[index]).location != NSNotFound {
                // 只找注释和字符串时，其他规则只用来占住位置，不出结果
                if !protectedOnly || rules[index].kind.isProtected {
                    tokens.append(SyntaxToken(range: match.range, kind: rules[index].kind))
                }
                break
            }
        }
        return tokens
    }

    /// 增量分词的结果
    public struct Retokenized: Sendable {
        public let tokens: [SyntaxToken]
        /// 新文本里重新扫描过的范围（之外的记号沿用旧结果，只平移位置）
        public let rescanned: NSRange
    }

    /// 文本改动后的增量分词：从改动所在行开始重新扫描，扫到和旧结果重合（同一位置、同一种类的记号）就停，
    /// 后面的记号直接平移。previous 必须是改动前全文的 tokenize 结果（protectedOnly 相同）；
    /// editedRange 是新文本里改过的范围，changeInLength 是长度变化。被取消时返回 nil。
    ///
    /// 只在改动所在行之前就没匹配上、改动之后才能匹配的跨行结构（例如前面有一个没闭合的块注释开头，
    /// 这次输入了结束符）不会被发现，调用方要在空闲时再做一次全文分词兜底。
    public func retokenize(_ text: String, previous: [SyntaxToken], editedRange: NSRange, changeInLength: Int,
                           protectedOnly: Bool = false, isCancelled: () -> Bool = { false }) -> Retokenized? {
        guard let regex = protectedOnly ? protectedRegex : regex else { return Retokenized(tokens: [], rescanned: NSRange(location: 0, length: 0)) }
        let string = text as NSString
        let length = string.length
        let editStart = min(editedRange.location, length)
        let editEnd = min(NSMaxRange(editedRange), length)
        // 从改动所在行的上一行行首开始（有的规则会向前看到下一行，如字幕序号）；
        // 有旧记号跨过行首（块注释、多行字符串）就从那个记号开头开始
        var start = string.lineRange(for: NSRange(location: editStart, length: 0)).location
        if start > 0 { start = string.lineRange(for: NSRange(location: start - 1, length: 0)).location }
        // 只在改动所在行之后的行里判断重合：同一行后面的匹配可能会回看到改过的字
        // 行首之前的旧记号全部保留：第一个结束位置超过 start 的记号之前都不动
        var keep = Self.firstIndex(in: previous) { NSMaxRange($0.range) > start }
        if keep < previous.count, previous[keep].range.location < start {
            start = previous[keep].range.location
        }
        // 与旧结果对齐：旧文本里位置 >= oldResume 的记号平移 changeInLength 后就是新文本里的位置
        let oldResume = editEnd - changeInLength
        let convergeFrom = NSMaxRange(string.lineRange(for: NSRange(location: editEnd, length: 0)))
        var tokens = Array(previous[..<keep])
        var converged: Int?
        var count = 0
        let rules = protectedOnly ? protectedRules : rules
        let groupIndices = protectedOnly ? protectedGroupIndices : groupIndices
        var cancelled = false
        regex.enumerateMatches(in: text, options: [.withTransparentBounds, .withoutAnchoringBounds],
                               range: NSRange(location: start, length: length - start)) { match, _, stop in
            guard let match, match.range.length > 0 else { return }
            count += 1
            if count & 0xFFF == 0, isCancelled() { cancelled = true; stop.pointee = true; return }
            guard let index = rules.indices.first(where: { match.range(at: groupIndices[$0]).location != NSNotFound }) else { return }
            let kind = rules[index].kind
            let recorded = !protectedOnly || kind.isProtected
            // 改动之后的行里出现和旧结果一样的记号：扫描状态已重合
            if recorded, match.range.location >= convergeFrom {
                let oldLocation = match.range.location - changeInLength
                keep = Self.firstIndex(in: previous, from: keep) { $0.range.location >= oldLocation }
                if keep < previous.count, previous[keep].range.location == oldLocation,
                   previous[keep].range.length == match.range.length, previous[keep].kind == kind,
                   oldLocation >= oldResume {
                    converged = keep
                    stop.pointee = true
                    return
                }
            }
            if recorded { tokens.append(SyntaxToken(range: match.range, kind: kind)) }
        }
        if cancelled { return nil }
        let rescanEnd: Int
        if let converged {
            rescanEnd = previous[converged].range.location + changeInLength
            tokens.reserveCapacity(tokens.count + previous.count - converged)
            for token in previous[converged...] {
                tokens.append(SyntaxToken(range: NSRange(location: token.range.location + changeInLength, length: token.range.length), kind: token.kind))
            }
        } else {
            rescanEnd = length
        }
        return Retokenized(tokens: tokens, rescanned: NSRange(location: start, length: rescanEnd - start))
    }

    /// 有序记号里第一个满足条件的下标（条件对前面的记号为假、后面为真）
    private static func firstIndex(in tokens: [SyntaxToken], from lower: Int = 0, where predicate: (SyntaxToken) -> Bool) -> Int {
        var low = lower, high = tokens.count
        while low < high {
            let mid = (low + high) / 2
            if predicate(tokens[mid]) { high = mid } else { low = mid + 1 }
        }
        return low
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
    /// 只用来包住选区的配对，如 Markdown 的 ["**", "__", "~~"]
    public var surround: [String]?
    /// 省略时按括号缩进
    public var indent: Indent?
    /// tree-sitter 语法：字符串（语法名）或 {"grammar": 语法名, "extensions": {"tsx": "tsx", "scss": ""}}
    public var treeSitter: TreeSitterSpec?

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
        surround = try container.decodeIfPresent([String].self, forKey: Key("surround"))
        indent = try container.decodeIfPresent(Indent.self, forKey: Key("indent"))
        if let name = try? container.decodeIfPresent(String.self, forKey: Key("treeSitter")) {
            treeSitter = TreeSitterSpec(grammar: name)
        } else {
            treeSitter = try container.decodeIfPresent(TreeSitterSpec.self, forKey: Key("treeSitter"))
        }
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
                throw InvalidRule(description: L("%@: invalid outline regular expression: %@", name, spec.regex))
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
                throw InvalidRule(description: L("%@: invalid indent.%@ regular expression: %@", name, key, pattern))
            }
            return regex
        }
        var editing = EditingRules.standard
        if let pairs { editing.pairs = EditingRules.pairs(pairs) }
        if let surround { editing.surroundOnly = EditingRules.pairs(surround) }
        if let indent {
            editing.increaseIndent = try compile(indent.increase, "increase")
            editing.decreaseIndent = try compile(indent.decrease, "decrease")
        }
        definition.editing = editing
        definition.treeSitter = treeSitter
        var vocabulary: [String: TokenKind] = [:]
        for kind in TokenKind.allCases where kind != .comment && kind != .string && kind != .character {
            for rule in rules[kind] ?? [] {
                for word in rule.words ?? [] where word.count >= 2 && vocabulary[word] == nil { vocabulary[word] = kind }
            }
        }
        definition.vocabulary = vocabulary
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
            throw InvalidRule(description: L("%@: a rule needs words, regex or begin", name))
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

// MARK: - 语法定义注册表

/// 一个语法定义文件的加载结果（设置里的语言列表用）
public struct SyntaxEntry: @unchecked Sendable {
    public enum Source: Equatable, Sendable {
        case builtIn
        case user(URL)
    }

    /// 语言名；读取失败时为文件名
    public let name: String
    public let source: Source
    public let definition: SyntaxDefinition?
    /// 读取或编译失败的原因
    public let error: String?
    /// 用户定义覆盖了同名的内置定义
    public internal(set) var overridesBuiltIn = false

    public var isUser: Bool { source != .builtIn }
}

/// 语法定义：内置（包内 Syntaxes/）+ 用户文件夹（同名覆盖内置、不同名新增）+ 扩展名映射，可随时重新加载
public enum SyntaxDefinitions {
    private struct State {
        var entries: [SyntaxEntry]
        var definitions: [SyntaxDefinition]
        var overrides: [String: String]
    }

    private static let lock = NSLock()
    /// 内置定义所在的文件夹
    public static var builtInDirectory: URL? { Bundle.module.url(forResource: "Syntaxes", withExtension: nil) }

    private static let builtIn: [SyntaxEntry] = {
        guard let directory = builtInDirectory else {
            return [SyntaxEntry(name: "Syntaxes", source: .builtIn, definition: nil, error: L("The Syntaxes folder is missing"))]
        }
        return load(directory: directory, source: { _ in .builtIn })
    }()
    private static var state = makeState(user: [], overrides: [:])

    private static func makeState(user: [SyntaxEntry], overrides: [String: String]) -> State {
        let userNames = Set(user.compactMap { $0.definition?.name })
        var entries = builtIn.filter { !userNames.contains($0.name) }
        let builtInNames = Set(builtIn.compactMap { $0.definition?.name })
        entries += user.map { entry in
            var entry = entry
            entry.overridesBuiltIn = entry.definition.map { builtInNames.contains($0.name) } ?? false
            return entry
        }
        entries.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return State(entries: entries, definitions: entries.compactMap(\.definition), overrides: overrides)
    }

    /// 读取文件夹里的 *.json 定义（文件名排序，同名时后读到的覆盖前面的）
    public static func load(directory: URL, source: (URL) -> SyntaxEntry.Source) -> [SyntaxEntry] {
        let files = ((try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension.lowercased() == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        var entries: [SyntaxEntry] = []
        for url in files {
            let entry: SyntaxEntry
            do {
                let file = try JSONDecoder().decode(SyntaxFile.self, from: Data(contentsOf: url))
                let definition = try file.makeDefinition()
                // 正则编译失败的定义不可用，只在列表里报错
                let error = definition.error.map { L("%@: %@", url.lastPathComponent, $0) }
                entry = SyntaxEntry(name: definition.name, source: source(url), definition: error == nil ? definition : nil, error: error)
            } catch {
                entry = SyntaxEntry(name: url.lastPathComponent, source: source(url), definition: nil,
                                    error: L("%@: %@", url.lastPathComponent, describe(error)))
            }
            entries.removeAll { $0.definition != nil && $0.name == entry.name && entry.definition != nil }
            entries.append(entry)
        }
        return entries
    }

    private static func describe(_ error: Error) -> String {
        switch error {
        case DecodingError.dataCorrupted(let context):
            if let detail = (context.underlyingError as NSError?)?.userInfo[NSDebugDescriptionErrorKey] as? String {
                return L("Invalid JSON (%@)", detail)
            }
            return L("Invalid JSON")
        case DecodingError.keyNotFound(let key, _):
            return L("Missing “%@”", key.stringValue)
        case DecodingError.typeMismatch(_, let context), DecodingError.valueNotFound(_, let context):
            return L("Wrong type for “%@”", context.codingPath.map(\.stringValue).joined(separator: "."))
        default:
            return "\(error)"
        }
    }

    /// 重新加载用户定义和扩展名映射（键为扩展名或完整文件名，值为语言名）
    public static func reload(userDirectory: URL?, extensionOverrides: [String: String]) {
        let user = userDirectory.map { load(directory: $0, source: { .user($0) }) } ?? []
        var overrides: [String: String] = [:]
        for (key, language) in extensionOverrides {
            let normalized = normalizeOverrideKey(key)
            if !normalized.isEmpty { overrides[normalized] = language }
        }
        let new = makeState(user: user, overrides: overrides)
        lock.lock()
        state = new
        lock.unlock()
    }

    /// 「.md」「*.md」「MD」→「md」；含大写字母或不像扩展名的保留原样作为完整文件名
    public static func normalizeOverrideKey(_ key: String) -> String {
        var key = key.trimmingCharacters(in: .whitespaces)
        if key.hasPrefix("*") { key.removeFirst() }
        if key.hasPrefix(".") { key.removeFirst() }
        return key.contains(".") ? key : key.lowercased()
    }

    private static var current: State {
        lock.lock()
        defer { lock.unlock() }
        return state
    }

    /// 全部可用定义（按名称排序）
    public static var all: [SyntaxDefinition] { current.definitions }

    /// 全部定义文件（含读取失败的用户文件）
    public static var entries: [SyntaxEntry] { current.entries }

    public static var extensionOverrides: [String: String] { current.overrides }

    /// 读取失败的定义文件及原因
    public static var loadErrors: [String] { current.entries.compactMap(\.error) }

    public static func named(_ name: String) -> SyntaxDefinition? {
        all.first { $0.name == name }
    }

    /// 识别顺序：扩展名映射（完整文件名 → 扩展名）→ 完整文件名 → 扩展名 → 首行 #!
    public static func detect(fileName: String?, firstLine: String?) -> SyntaxDefinition? {
        let state = current
        let all = state.definitions
        if let fileName {
            let name = (fileName as NSString).lastPathComponent
            let ext = (name as NSString).pathExtension.lowercased()
            if let language = state.overrides[name] ?? state.overrides[name.lowercased()] ?? (ext.isEmpty ? nil : state.overrides[ext]),
               let match = all.first(where: { $0.name == language }) {
                return match
            }
            if let match = all.first(where: { $0.fileNames.contains(name) }) { return match }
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

/// 语法定义里的 tree-sitter 设置
public struct TreeSitterSpec: Decodable, Equatable, Sendable {
    /// 语法名（TreeSitterGrammars.names 之一）
    public var grammar: String
    /// 按扩展名改用其他语法，空字符串表示该扩展名不用 tree-sitter
    public var extensions: [String: String]

    public init(grammar: String, extensions: [String: String] = [:]) {
        self.grammar = grammar
        self.extensions = extensions
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        grammar = try container.decode(String.self, forKey: .grammar)
        extensions = try container.decodeIfPresent([String: String].self, forKey: .extensions) ?? [:]
    }

    private enum CodingKeys: String, CodingKey { case grammar, extensions }

    /// 某个扩展名的文件用哪种语法（nil 表示不用 tree-sitter）
    public func grammar(forExtension ext: String?) -> String? {
        if let ext, let name = extensions[ext.lowercased()] { return name.isEmpty ? nil : name }
        return grammar
    }
}
