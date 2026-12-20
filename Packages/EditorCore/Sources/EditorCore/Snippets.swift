import Foundation

/// 代码片段。JSON 格式（一个文件可以是片段数组，或 `{"snippets": [...]}`）：
///
///     { "name": "guard let", "prefix": "guard", "scope": "Swift",
///       "body": ["guard let ${1:value} = ${2:optional} else {", "\t${3:return}", "}", "$0"] }
///
/// - scope：语言名（与「格式 › 语法」里的名称一致，不分大小写），可以是字符串或数组；省略表示所有语言
/// - body：字符串或字符串数组（按行）；`\t` 换成文档的缩进单位，续行补上当前行的缩进
/// - `$1`、`${1:默认文本}`：按编号依次跳转的占位符，编号相同的同步编辑；`$0` 是最后停留的位置
/// - 变量：`${SELECTION}`、`${CLIPBOARD}`、`${DATE}`、`${TIME}`、`${FILENAME}`，也可写 `${NAME:默认值}`
/// - `\$`、`\}`、`\\` 表示字面字符
public struct Snippet: Equatable, Decodable {
    public var name: String
    public var prefix: String
    public var scope: [String]?
    public var body: String

    public init(name: String, prefix: String, scope: [String]? = nil, body: String) {
        self.name = name
        self.prefix = prefix
        self.scope = scope
        self.body = body
    }

    private enum CodingKeys: String, CodingKey { case name, prefix, scope, body, description }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        prefix = try container.decode(String.self, forKey: .prefix)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? prefix
        if let lines = try? container.decode([String].self, forKey: .body) {
            body = lines.joined(separator: "\n")
        } else {
            body = try container.decode(String.self, forKey: .body)
        }
        if let list = try? container.decode([String].self, forKey: .scope) {
            scope = list
        } else if let single = try container.decodeIfPresent(String.self, forKey: .scope) {
            scope = single.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        } else {
            scope = nil
        }
    }

    /// 是否适用于某种语言（nil 为纯文本）
    public func applies(to language: String?) -> Bool {
        guard let scope, !scope.isEmpty else { return true }
        guard let language else { return false }
        return scope.contains { $0.caseInsensitiveCompare(language) == .orderedSame }
    }
}

// MARK: - 片段库

public struct SnippetLibrary {
    public private(set) var snippets: [Snippet]
    /// 读取失败的文件和原因
    public private(set) var errors: [String]

    public init(snippets: [Snippet], errors: [String] = []) {
        self.snippets = snippets
        self.errors = errors
    }

    /// 内置片段目录
    public static var builtInDirectory: URL? {
        Bundle.module.url(forResource: "Snippets", withExtension: nil)
    }

    /// 依次读取各目录下的 *.json；后面目录里前缀和语言都相同的片段覆盖前面的
    public static func load(directories: [URL]) -> SnippetLibrary {
        var snippets: [Snippet] = []
        var errors: [String] = []
        let fileManager = FileManager.default
        for directory in directories {
            guard let files = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { continue }
            for file in files.filter({ $0.pathExtension.lowercased() == "json" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                do {
                    let loaded = try decode(Data(contentsOf: file))
                    for snippet in loaded {
                        snippets.removeAll { $0.prefix == snippet.prefix && $0.scope == snippet.scope }
                        snippets.append(snippet)
                    }
                } catch {
                    errors.append(L("%@: %@", file.lastPathComponent, describe(error)))
                }
            }
        }
        return SnippetLibrary(snippets: snippets, errors: errors)
    }

    public static func decode(_ data: Data) throws -> [Snippet] {
        struct File: Decodable {
            var language: String?
            var scope: String?
            var snippets: [Snippet]
        }
        let decoder = JSONDecoder()
        if let list = try? decoder.decode([Snippet].self, from: data) { return list }
        let file = try decoder.decode(File.self, from: data)
        // 文件级的 language / scope 作为没写 scope 的片段的默认值
        let fileScope = (file.language ?? file.scope).map { [$0] }
        return file.snippets.map { snippet in
            var snippet = snippet
            if snippet.scope == nil { snippet.scope = fileScope }
            return snippet
        }
    }

    private static func describe(_ error: Error) -> String {
        switch error {
        case let DecodingError.dataCorrupted(context): return context.underlyingError.map { "\($0.localizedDescription)" } ?? context.debugDescription
        case let DecodingError.keyNotFound(key, _): return L("Missing “%@”", key.stringValue)
        case let DecodingError.typeMismatch(_, context): return L("Wrong format (%@)", context.codingPath.map(\.stringValue).joined(separator: "."))
        default: return error.localizedDescription
        }
    }

    /// 适用于某种语言的片段，按名称排序；语言专用的排在通用的前面
    public func snippets(for language: String?) -> [Snippet] {
        snippets.filter { $0.applies(to: language) }.sorted {
            let a = $0.scope?.isEmpty == false, b = $1.scope?.isEmpty == false
            return a != b ? a : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    /// 光标前的文本以某个片段前缀结尾时返回该片段（取最长的前缀）。
    /// 前缀以字母数字开头时，它前面必须不是字母数字，避免 `xfor` 触发 `for`。
    public func match(textBeforeCaret text: String, language: String?) -> Snippet? {
        let candidates = snippets(for: language).filter { !$0.prefix.isEmpty && text.hasSuffix($0.prefix) }
        let valid = candidates.filter { snippet in
            let before = text.dropLast(snippet.prefix.count)
            guard let first = snippet.prefix.first, first.isLetter || first.isNumber || first == "_",
                  let previous = before.last else { return true }
            return !(previous.isLetter || previous.isNumber || previous == "_")
        }
        // 最长前缀优先；同前缀时语言专用的优先（snippets(for:) 已排好）
        return valid.max { $0.prefix.count < $1.prefix.count }.flatMap { best in
            valid.first { $0.prefix == best.prefix }
        }
    }
}

// MARK: - 解析与展开

/// 展开后的片段：纯文本和各占位符在其中的位置（UTF-16，相对片段开头）
public struct ExpandedSnippet: Equatable {
    public struct TabStop: Equatable {
        public var index: Int
        public var ranges: [NSRange]

        public init(index: Int, ranges: [NSRange]) {
            self.index = index
            self.ranges = ranges
        }
    }

    public var text: String
    /// 跳转顺序：1、2、3…，最后是 0（没写 $0 时是片段末尾）
    public var tabStops: [TabStop]

    public init(text: String, tabStops: [TabStop]) {
        self.text = text
        self.tabStops = tabStops
    }
}

public enum SnippetParser {
    indirect enum Node: Equatable {
        case text(String)
        case tabStop(Int, [Node])
        case variable(String, [Node]?)
    }

    /// 展开片段正文。
    /// - indent：续行要补的缩进（插入处所在行的缩进）
    /// - indentUnit：正文里 `\t` 换成的缩进单位
    /// - variables：变量值，键为大写变量名
    public static func expand(_ body: String, indent: String = "", indentUnit: String = "\t",
                              variables: [String: String] = [:]) -> ExpandedSnippet {
        let nodes = parse(Array(body), at: 0, stopAtBrace: false).nodes
        // 同编号的占位符里，第一个带默认文本的提供默认值
        var defaults: [Int: [Node]] = [:]
        collectDefaults(nodes, into: &defaults)

        let output = NSMutableString()
        var stops: [Int: [NSRange]] = [:]
        var order: [Int] = []

        func emit(_ text: String, convertTabs: Bool) {
            var line = ""
            for character in text {
                if character == "\n" {
                    output.append(line + "\n" + indent)
                    line = ""
                } else if character == "\t", convertTabs {
                    line += indentUnit
                } else {
                    line.append(character)
                }
            }
            output.append(line)
        }

        func render(_ nodes: [Node], depth: Int) {
            for node in nodes {
                switch node {
                case let .text(text):
                    emit(text, convertTabs: true)
                case let .tabStop(index, children):
                    let start = output.length
                    // 镜像（没写默认文本的同编号占位符）用第一个默认文本；防止自己引用自己时无限递归
                    let content = children.isEmpty && depth < 8 ? (defaults[index] ?? []) : children
                    render(content, depth: depth + 1)
                    if stops[index] == nil { order.append(index) }
                    stops[index, default: []].append(NSRange(location: start, length: output.length - start))
                case let .variable(name, fallback):
                    if let value = variables[name] ?? variables[aliases[name] ?? ""], !value.isEmpty {
                        emit(value, convertTabs: false)
                    } else if let fallback {
                        render(fallback, depth: depth + 1)
                    }
                }
            }
        }
        render(nodes, depth: 0)

        let text = output as String
        var tabStops = order.filter { $0 > 0 }.sorted().map { ExpandedSnippet.TabStop(index: $0, ranges: stops[$0]!) }
        let final = stops[0] ?? [NSRange(location: output.length, length: 0)]
        tabStops.append(ExpandedSnippet.TabStop(index: 0, ranges: final))
        return ExpandedSnippet(text: text, tabStops: tabStops)
    }

    private static let aliases = ["TM_SELECTED_TEXT": "SELECTION", "TM_FILENAME": "FILENAME", "CURRENT_DATE": "DATE"]

    private static func collectDefaults(_ nodes: [Node], into defaults: inout [Int: [Node]]) {
        for node in nodes {
            switch node {
            case let .tabStop(index, children):
                if !children.isEmpty, defaults[index] == nil { defaults[index] = children }
                collectDefaults(children, into: &defaults)
            case let .variable(_, fallback):
                if let fallback { collectDefaults(fallback, into: &defaults) }
            case .text:
                break
            }
        }
    }

    /// 递归下降解析；stopAtBrace 为 true 时遇到未转义的 } 结束（占位符的默认文本）
    static func parse(_ chars: [Character], at start: Int, stopAtBrace: Bool) -> (nodes: [Node], end: Int) {
        var nodes: [Node] = []
        var text = ""
        var index = start

        func flush() {
            if !text.isEmpty { nodes.append(.text(text)); text = "" }
        }

        while index < chars.count {
            let char = chars[index]
            if char == "\\", index + 1 < chars.count, "$}\\".contains(chars[index + 1]) {
                text.append(chars[index + 1])
                index += 2
                continue
            }
            if char == "}", stopAtBrace {
                flush()
                return (nodes, index + 1)
            }
            if char == "$", index + 1 < chars.count {
                let next = chars[index + 1]
                if next.isASCII, next.isNumber {
                    var end = index + 1
                    while end < chars.count, chars[end].isASCII, chars[end].isNumber { end += 1 }
                    // 数字溢出时按字面处理
                    if let number = Int(String(chars[(index + 1)..<end])) {
                        flush()
                        nodes.append(.tabStop(number, []))
                        index = end
                        continue
                    }
                }
                if isNameStart(next) {
                    var end = index + 1
                    while end < chars.count, isNameChar(chars[end]) { end += 1 }
                    flush()
                    nodes.append(.variable(String(chars[(index + 1)..<end]), nil))
                    index = end
                    continue
                }
                if next == "{", let parsed = parseBraced(chars, at: index + 2) {
                    flush()
                    nodes.append(parsed.node)
                    index = parsed.end
                    continue
                }
            }
            text.append(char)
            index += 1
        }
        flush()
        return (nodes, index)
    }

    /// 解析 `${` 之后的部分：`1}`、`1:默认}`、`NAME}`、`NAME:默认}`；格式不对返回 nil（按字面处理）
    private static func parseBraced(_ chars: [Character], at start: Int) -> (node: Node, end: Int)? {
        var index = start
        if index < chars.count, chars[index].isASCII, chars[index].isNumber {
            while index < chars.count, chars[index].isASCII, chars[index].isNumber { index += 1 }
            guard let number = Int(String(chars[start..<index])), index < chars.count else { return nil }
            if chars[index] == "}" { return (.tabStop(number, []), index + 1) }
            guard chars[index] == ":" else { return nil }
            let inner = parse(chars, at: index + 1, stopAtBrace: true)
            guard inner.end <= chars.count, inner.end > index + 1, chars[inner.end - 1] == "}" else { return nil }
            return (.tabStop(number, inner.nodes), inner.end)
        }
        guard index < chars.count, isNameStart(chars[index]) else { return nil }
        while index < chars.count, isNameChar(chars[index]) { index += 1 }
        let name = String(chars[start..<index])
        guard index < chars.count else { return nil }
        if chars[index] == "}" { return (.variable(name, nil), index + 1) }
        guard chars[index] == ":" else { return nil }
        let inner = parse(chars, at: index + 1, stopAtBrace: true)
        guard inner.end <= chars.count, inner.end > index + 1, chars[inner.end - 1] == "}" else { return nil }
        return (.variable(name, inner.nodes), inner.end)
    }

    private static func isNameStart(_ char: Character) -> Bool { char.isASCII && (char.isLetter || char == "_") }
    private static func isNameChar(_ char: Character) -> Bool { char.isASCII && (char.isLetter || char.isNumber || char == "_") }
}

// MARK: - 跳转会话

/// 片段展开后的占位符跳转：记住各占位符的位置，随编辑调整，Tab / ⇧Tab 前后切换
public struct SnippetSession: Equatable {
    public private(set) var tabStops: [ExpandedSnippet.TabStop]
    public private(set) var current: Int

    /// offset：片段插入处在文档里的位置
    public init(expanded: ExpandedSnippet, offset: Int) {
        tabStops = expanded.tabStops.map { stop in
            ExpandedSnippet.TabStop(index: stop.index, ranges: stop.ranges.map { NSRange(location: $0.location + offset, length: $0.length) })
        }
        current = 0
    }

    public var currentRanges: [NSRange] { tabStops[current].ranges }

    /// 当前是否是最后一站（$0）
    public var isAtEnd: Bool { current == tabStops.count - 1 }

    /// 是否只有 $0 一站（没有占位符的片段，展开后不需要会话）
    public var hasPlaceholders: Bool { tabStops.count > 1 }

    /// 跳到下一个 / 上一个占位符；已经在两头时返回 false
    public mutating func advance(backward: Bool = false) -> Bool {
        let next = current + (backward ? -1 : 1)
        guard tabStops.indices.contains(next) else { return false }
        current = next
        return true
    }

    /// 文本编辑后调整位置；当前占位符紧贴两端的输入算进占位符
    public mutating func adjust(for changes: [RangeTracking.Change]) {
        for (stopIndex, stop) in tabStops.enumerated() {
            let grows = stopIndex == current
            tabStops[stopIndex].ranges = stop.ranges.map { RangeTracking.adjust($0, for: changes, growsAtEdges: grows) }
        }
    }

    /// 位置（或选区）是否在当前占位符里
    public func contains(_ range: NSRange) -> Bool {
        currentRanges.contains { range.location >= $0.location && NSMaxRange(range) <= NSMaxRange($0) }
    }
}
