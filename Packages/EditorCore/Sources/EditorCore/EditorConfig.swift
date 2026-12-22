import Foundation

/// .editorconfig 的解析、匹配和合并（https://spec.editorconfig.org/ 0.17.2）。只处理文本，不碰文件系统
public struct EditorConfigFile: Equatable, Sendable {
    public struct Section: Equatable, Sendable {
        public var glob: String
        /// 键已转成小写，值保持原样
        public var pairs: [Pair]
    }

    public struct Pair: Equatable, Sendable {
        public var key: String
        public var value: String
    }

    public var isRoot = false
    public var sections: [Section] = []
    private var globs: [EditorConfigGlob] = []

    public init(_ text: String) {
        let text = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard let first = line.first, first != "#", first != ";" else { continue }
            if first == "[", line.last == "]", line.count >= 2 {
                let glob = String(line.dropFirst().dropLast())
                sections.append(Section(glob: glob, pairs: []))
                globs.append(EditorConfigGlob(glob))
                continue
            }
            guard let equals = line.firstIndex(of: "=") else { continue }
            let key = line[..<equals].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else { continue }
            if sections.isEmpty {
                // 第一段之前只有 root 有意义
                if key == "root" { isRoot = value.lowercased() == "true" }
            } else {
                sections[sections.count - 1].pairs.append(Pair(key: key, value: value))
            }
        }
    }

    /// 对这个文件生效的键值（后面的段覆盖前面的）；relativePath 相对本文件所在目录，用 / 分隔
    public func pairs(matching relativePath: String) -> [Pair] {
        zip(sections, globs).flatMap { $1.matches(relativePath) ? $0.pairs : [] }
    }
}

// MARK: - 通配符

/// 段名的通配符。用「位置集合」逐个节点推进，不回溯：再刁钻的模式也不会指数级变慢
public struct EditorConfigGlob: Equatable, Sendable {
    private indirect enum Node: Equatable, Sendable {
        case literal(Character)
        /// ?
        case any
        /// *
        case star
        /// **
        case globstar
        /// `/**/`：一个 /，或两个 / 之间的任意内容
        case directories
        case set([ClosedRange<Character>], negated: Bool)
        case alternatives([[Node]])
        case numbers(ClosedRange<Int>)
    }

    private var nodes: [Node]?
    /// 规范要求至少支持 1024 个字符；更长的不认
    private static let maxLength = 4096
    private static let maxDepth = 64

    public init(_ pattern: String) {
        var characters = Array(pattern)
        guard characters.count <= Self.maxLength else { nodes = nil; return }
        // 含 / 的相对 .editorconfig 所在目录，不含的匹配任意深度。两种都补成以 / 开头，和 matches 里的路径对应
        if Self.containsSlash(characters) {
            if characters.first != "/" { characters.insert("/", at: 0) }
        } else {
            characters = Array("/**/") + characters
        }
        nodes = Self.parse(characters[...], depth: 0)
    }

    public func matches(_ relativePath: String) -> Bool {
        guard let nodes else { return false }
        let path = Array("/" + relativePath)
        return Self.advance([0], through: nodes, in: path).contains(path.count)
    }

    // MARK: 解析

    private static func containsSlash(_ characters: [Character]) -> Bool {
        var index = 0
        while index < characters.count {
            if characters[index] == "/" { return true }
            index = next(after: index, in: characters[...])
        }
        return false
    }

    /// 下一个要看的位置：跳过转义的字符和整个 [..]
    private static func next(after index: Int, in characters: ArraySlice<Character>) -> Int {
        switch characters[index] {
        case "\\": return min(index + 2, characters.endIndex)
        case "[": return bracketEnd(from: index, in: characters).map { $0 + 1 } ?? index + 1
        default: return index + 1
        }
    }

    /// [ 对应的 ]；没有配对、内容为空或内容里有 / 时返回 nil（[ 按普通字符处理）
    private static func bracketEnd(from start: Int, in characters: ArraySlice<Character>) -> Int? {
        var index = start + 1
        if index < characters.endIndex, characters[index] == "!" { index += 1 }
        let first = index
        while index < characters.endIndex {
            switch characters[index] {
            case "\\": index += 2
            case "/": return nil
            case "]": return index > first ? index : nil
            default: index += 1
            }
        }
        return nil
    }

    /// { 对应的 } 和顶层逗号的位置
    private static func brace(from start: Int, in characters: ArraySlice<Character>) -> (end: Int, commas: [Int])? {
        var depth = 0
        var commas: [Int] = []
        var index = start
        while index < characters.endIndex {
            switch characters[index] {
            case "{": depth += 1
            case "}":
                depth -= 1
                if depth == 0 { return (index, commas) }
            case "," where depth == 1: commas.append(index)
            default: break
            }
            index = next(after: index, in: characters)
        }
        return nil
    }

    private static func parse(_ characters: ArraySlice<Character>, depth: Int) -> [Node] {
        var result: [Node] = []
        var index = characters.startIndex
        while index < characters.endIndex {
            switch characters[index] {
            case "\\" where index + 1 < characters.endIndex:
                result.append(.literal(characters[index + 1]))
                index += 2
            case "?":
                result.append(.any)
                index += 1
            case "/" where characters[index...].starts(with: ["/", "*", "*", "/"]):
                result.append(.directories)
                index += 4
            case "*":
                var end = index
                while end < characters.endIndex, characters[end] == "*" { end += 1 }
                result.append(end - index > 1 ? .globstar : .star)
                index = end
            case "[":
                guard let end = bracketEnd(from: index, in: characters) else { fallthrough }
                result.append(set(characters[(index + 1)..<end]))
                index = end + 1
            case "{":
                guard characters[index] == "{", depth < maxDepth, let (end, commas) = brace(from: index, in: characters) else { fallthrough }
                let content = characters[(index + 1)..<end]
                if !commas.isEmpty {
                    let starts = [index + 1] + commas.map { $0 + 1 }
                    result.append(.alternatives(zip(starts, commas + [end]).map { parse(characters[$0..<$1], depth: depth + 1) }))
                } else if let range = numbers(content) {
                    result.append(.numbers(range))
                } else {
                    // {single}：花括号就是普通字符
                    result.append(.literal("{"))
                    result += parse(content, depth: depth + 1)
                    result.append(.literal("}"))
                }
                index = end + 1
            default:
                result.append(.literal(characters[index]))
                index += 1
            }
        }
        return result
    }

    private static func set(_ content: ArraySlice<Character>) -> Node {
        var content = content
        let negated = content.first == "!"
        if negated { content = content.dropFirst() }
        // 先去掉转义，记下哪些 - 是普通字符
        var items: [(character: Character, escaped: Bool)] = []
        var index = content.startIndex
        while index < content.endIndex {
            if content[index] == "\\", index + 1 < content.endIndex {
                items.append((content[index + 1], true))
                index += 2
            } else {
                items.append((content[index], false))
                index += 1
            }
        }
        var ranges: [ClosedRange<Character>] = []
        var position = 0
        while position < items.count {
            let lower = items[position].character
            if position + 2 < items.count, items[position + 1].character == "-", !items[position + 1].escaped,
               lower <= items[position + 2].character {
                ranges.append(lower...items[position + 2].character)
                position += 3
            } else {
                ranges.append(lower...lower)
                position += 1
            }
        }
        return .set(ranges, negated: negated)
    }

    /// n1..n2，n1 必须小于 n2
    private static func numbers(_ content: ArraySlice<Character>) -> ClosedRange<Int>? {
        let text = String(content)
        guard let dots = text.range(of: ".."), let lower = integer(text[..<dots.lowerBound]), let upper = integer(text[dots.upperBound...]),
              lower < upper else { return nil }
        return lower...upper
    }

    private static func integer(_ text: Substring) -> Int? {
        let digits = text.first == "-" || text.first == "+" ? text.dropFirst() : text
        guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int(text)
    }

    // MARK: 匹配

    private static func advance(_ starts: Set<Int>, through nodes: [Node], in path: [Character]) -> Set<Int> {
        var positions = starts
        for node in nodes {
            if positions.isEmpty { break }
            positions = advance(positions, through: node, in: path)
        }
        return positions
    }

    private static func advance(_ positions: Set<Int>, through node: Node, in path: [Character]) -> Set<Int> {
        func step(_ matches: (Character) -> Bool) -> Set<Int> {
            Set(positions.filter { $0 < path.count && matches(path[$0]) }.map { $0 + 1 })
        }
        switch node {
        case .literal(let character):
            return step { $0 == character }
        case .any:
            return step { $0 != "/" }
        case .set(let ranges, let negated):
            return step { character in character != "/" && ranges.contains { $0.contains(character) } != negated }
        case .star:
            var result = positions
            var reachable = false
            for index in 0...path.count {
                if positions.contains(index) { reachable = true }
                if reachable { result.insert(index) }
                if index < path.count, path[index] == "/" { reachable = false }
            }
            return result
        case .globstar:
            return positions.min().map { Set($0...path.count) } ?? []
        case .directories:
            // 从某个 / 开始，到它自己或后面任意一个 / 之后
            guard let first = positions.filter({ $0 < path.count && path[$0] == "/" }).min() else { return [] }
            return Set((first..<path.count).filter { path[$0] == "/" }.map { $0 + 1 })
        case .alternatives(let branches):
            return branches.reduce(into: Set()) { $0.formUnion(advance(positions, through: $1, in: path)) }
        case .numbers(let range):
            var result = Set<Int>()
            for start in positions {
                var end = start
                if end < path.count, path[end] == "-" || path[end] == "+" { end += 1 }
                let digits = end
                while end < path.count, path[end].isASCII, path[end].isNumber {
                    end += 1
                    // 007 这种带前导零的不算数字
                    if path[digits] == "0", end - digits > 1 { break }
                    guard let value = Int(String(path[start..<end])) else { break }
                    if range.contains(value) { result.insert(end) }
                }
            }
            return result
        }
    }
}

// MARK: - 合并后的结果

/// 各级 .editorconfig 合并后对一个文件生效的设置。不认识的键和不合法的值当作没写
public struct EditorConfigProperties: Equatable, Sendable {
    public enum IndentSize: Equatable, Sendable {
        case columns(Int)
        /// indent_size = tab：和制表符一样宽
        case tab
    }

    public enum EndOfLine: String, Equatable, Sendable { case lf, crlf, cr }

    public enum Charset: String, Equatable, Sendable {
        case latin1, utf8 = "utf-8", utf8BOM = "utf-8-bom", utf16BE = "utf-16be", utf16LE = "utf-16le"
    }

    public var indentStyle: IndentStyle?
    public var indentSize: IndentSize?
    public var tabWidth: Int?
    public var endOfLine: EndOfLine?
    public var charset: Charset?
    public var trimTrailingWhitespace: Bool?
    public var insertFinalNewline: Bool?
    /// 上面这些设置来自哪些目录的 .editorconfig，近的在前
    public var sources: [String] = []

    public init() {}

    public var isEmpty: Bool { sources.isEmpty }

    /// 宽度上限：再大没有意义，还会让排版出问题
    static let maxWidth = 32

    /// 从 path 所在目录逐级向上找，到 root = true 或根目录为止。
    /// load 返回目录里的 .editorconfig（没有时 nil）。同时返回查过的目录（近的在前），用来监视变化
    public static func resolve(path: String, load: (_ directory: String) -> EditorConfigFile?)
        -> (properties: EditorConfigProperties, directories: [String]) {
        var directories: [String] = []
        var values: [String: (value: String, directory: String)] = [:]
        var directory = (path as NSString).deletingLastPathComponent
        while !directory.isEmpty {
            directories.append(directory)
            if let file = load(directory) {
                let prefix = directory.hasSuffix("/") ? directory : directory + "/"
                var own: [String: String] = [:]
                for pair in file.pairs(matching: String(path.dropFirst(prefix.count))) { own[pair.key] = pair.value }
                // 近的文件优先：已经有的键不再改（写了 unset 也算有）
                for (key, value) in own where values[key] == nil { values[key] = (value, directory) }
                if file.isRoot { break }
            }
            let parent = (directory as NSString).deletingLastPathComponent
            if parent == directory { break }
            directory = parent
        }
        return (EditorConfigProperties(values: values, directories: directories), directories)
    }

    private init(values: [String: (value: String, directory: String)], directories: [String]) {
        var used = Set<String>()
        func read<T>(_ key: String, _ parse: (String) -> T?) -> T? {
            guard let entry = values[key], let value = parse(entry.value.lowercased()) else { return nil }
            used.insert(entry.directory)
            return value
        }
        func width(_ text: String) -> Int? {
            guard text.allSatisfy({ $0.isASCII && $0.isNumber }), let value = Int(text), value > 0 else { return nil }
            return min(value, Self.maxWidth)
        }
        func bool(_ text: String) -> Bool? { ["true": true, "false": false][text] }

        indentStyle = read("indent_style") { ["tab": .tabs, "space": .spaces][$0] }
        indentSize = read("indent_size") { $0 == "tab" ? .tab : width($0).map(IndentSize.columns) }
        tabWidth = read("tab_width", width)
        endOfLine = read("end_of_line", EndOfLine.init)
        charset = read("charset", Charset.init)
        trimTrailingWhitespace = read("trim_trailing_whitespace", bool)
        insertFinalNewline = read("insert_final_newline", bool)
        sources = directories.filter(used.contains)
    }
}

// MARK: - 缩进

/// 一个文档实际使用的缩进：.editorconfig > 按内容识别 > 全局设置
public struct IndentSettings: Equatable, Sendable {
    /// 制表符显示的列数
    public var tabWidth: Int
    /// 每级缩进的列数
    public var indentWidth: Int
    public var usesTabs: Bool

    public init(config: EditorConfigProperties, detected: IndentStyle?, tabWidth: Int, insertsSpaces: Bool) {
        var columns: Int?
        if case .columns(let value) = config.indentSize { columns = value }
        self.tabWidth = config.tabWidth ?? columns ?? tabWidth
        indentWidth = columns ?? self.tabWidth
        usesTabs = (config.indentStyle ?? detected ?? (insertsSpaces ? .spaces : .tabs)) == .tabs
    }

    /// 按一次 Tab 或自动缩进一级插入的文字
    public var unit: String { usesTabs ? "\t" : String(repeating: " ", count: indentWidth) }
}
