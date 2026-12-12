import Foundation
import SwiftTreeSitter
import SwiftTreeSitterLayer
import TreeSitterBash
import TreeSitterC
import TreeSitterCPP
import TreeSitterCSS
import TreeSitterGo
import TreeSitterHTML
import TreeSitterJavaScript
import TreeSitterJSON
import TreeSitterMarkdown
import TreeSitterMarkdownInline
import TreeSitterPython
import TreeSitterRust
import TreeSitterScala
import TreeSitterSwift
import TreeSitterTSX
import TreeSitterTypeScript
import TreeSitterYAML

/// 内置的 tree-sitter 语法与高亮查询。
///
/// 查询文件在 TreeSitter/<语法名>/ 下（highlights.scm、injections.scm），取自各语法仓库对应版本，
/// 有继承关系的（TypeScript 继承 JavaScript、C++ 继承 C）已按官方 tree-sitter.json 的顺序合并成一个文件。
public enum TreeSitterGrammars {
    /// 支持的语法名
    public static let names = ["swift", "python", "javascript", "typescript", "tsx", "json", "go", "rust", "c", "cpp",
                               "bash", "markdown", "markdown_inline", "html", "css", "yaml", "scala"]

    /// 显示用的名称
    public static func displayName(_ name: String) -> String {
        ["swift": "Swift", "python": "Python", "javascript": "JavaScript", "typescript": "TypeScript", "tsx": "TSX",
         "json": "JSON", "go": "Go", "rust": "Rust", "c": "C", "cpp": "C++", "bash": "Bash", "markdown": "Markdown",
         "markdown_inline": "Markdown (inline)", "html": "HTML", "css": "CSS", "yaml": "YAML",
         "scala": "Scala"][name] ?? name
    }

    static func language(_ name: String) -> OpaquePointer? {
        switch name {
        case "swift": return tree_sitter_swift()
        case "python": return tree_sitter_python()
        case "javascript": return tree_sitter_javascript()
        case "typescript": return tree_sitter_typescript()
        case "tsx": return tree_sitter_tsx()
        case "json": return tree_sitter_json()
        case "go": return tree_sitter_go()
        case "rust": return tree_sitter_rust()
        case "c": return tree_sitter_c()
        case "cpp": return tree_sitter_cpp()
        case "bash": return tree_sitter_bash()
        case "markdown": return tree_sitter_markdown()
        case "markdown_inline": return tree_sitter_markdown_inline()
        case "html": return tree_sitter_html()
        case "css": return tree_sitter_css()
        case "yaml": return tree_sitter_yaml()
        case "scala": return tree_sitter_scala()
        default: return nil
        }
    }

    /// 注入（如 Markdown 代码块的语言标记、HTML 的 script/style）用的名称 → 语法名
    public static func canonicalName(_ name: String) -> String? {
        let lower = name.lowercased().trimmingCharacters(in: .whitespaces)
        if names.contains(lower) { return lower }
        let aliases = [
            "js": "javascript", "jsx": "javascript", "mjs": "javascript", "cjs": "javascript", "node": "javascript",
            "ts": "typescript", "mts": "typescript", "cts": "typescript",
            "py": "python", "python3": "python", "rs": "rust", "golang": "go",
            "sh": "bash", "shell": "bash", "zsh": "bash", "console": "bash", "shellscript": "bash",
            "c++": "cpp", "cc": "cpp", "cxx": "cpp", "hpp": "cpp", "h": "c", "objc": "c",
            "yml": "yaml", "md": "markdown", "jsonc": "json", "json5": "json", "htm": "html", "xhtml": "html",
            "sc": "scala", "sbt": "scala",
        ]
        return aliases[lower]
    }

    private static let lock = NSLock()
    private static var cache: [String: LanguageConfiguration] = [:]
    private static var failures: [String: String] = [:]

    /// 语法和编译好的查询（线程安全，首次使用时编译并缓存）
    public static func configuration(named name: String) -> LanguageConfiguration? {
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[name] { return cached }
        guard failures[name] == nil, let pointer = language(name) else { return nil }
        let language = Language(language: pointer)
        var queries: [Query.Definition: Query] = [:]
        do {
            for (definition, file) in [(Query.Definition.highlights, "highlights"), (.injections, "injections")] {
                guard let url = Bundle.module.url(forResource: file, withExtension: "scm", subdirectory: "TreeSitter/\(name)") else {
                    continue
                }
                queries[definition] = try Query(language: language, data: Data(contentsOf: url))
            }
        } catch {
            failures[name] = "\(error)"
            return nil
        }
        let configuration = LanguageConfiguration(language, name: name, queries: queries)
        cache[name] = configuration
        return configuration
    }

    /// 查询编译失败的原因（调试和测试用）
    public static func failure(for name: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return failures[name]
    }

    /// 高亮 capture 名（如 function.method、punctuation.bracket）→ 主题里的记号种类。
    /// 先按完整名称找，找不到再去掉最后一段；nil 表示不上色（用正文颜色）。
    public static func kind(forCapture name: String) -> TokenKind? {
        var components = name.split(separator: ".").map(String.init)
        while !components.isEmpty {
            let key = components.joined(separator: ".")
            if let mapped = captureKinds[key] { return mapped.kind }
            components.removeLast()
        }
        return nil
    }

    private struct Mapping { let kind: TokenKind? }

    private static let captureKinds: [String: Mapping] = {
        let table: [String: TokenKind?] = [
            "comment": .comment,
            "string": .string, "character": .string, "text.literal": .string, "markup.raw": .string,
            "string.escape": .character, "escape": .character, "character.special": .character,
            "string.special": .character, "string.regexp": .character, "string.regex": .character,
            "string.special.regex": .character, "string.special.url": .character, "text.uri": .character,
            "markup.link.url": .character, "string.special.key": .property,
            "keyword": .keyword, "type.qualifier": .keyword, "storageclass": .keyword, "conditional": .keyword, "repeat": .keyword, "include": .keyword,
            "exception": .keyword, "import": .keyword, "charset": .keyword, "media": .keyword,
            "keyframes": .keyword, "supports": .keyword, "keyword.operator": .keyword,
            "text.title": .keyword, "markup.heading": .keyword,
            "operator": .operator,
            "punctuation": .punctuation, "delimiter": .punctuation,
            "function": .function, "method": .function,
            "constructor": .type, "type": .type, "namespace": .type, "module": .type, "text.reference": .type,
            "markup.link.label": .type, "markup.link": .type,
            "tag": .variable, "tag.error": nil, "text.emphasis": .variable, "markup.italic": .variable,
            "text.strong": .value, "markup.strong": .value,
            "attribute": .attribute, "label": .attribute, "tag.attribute": .attribute,
            "property": .property, "field": .property, "variable.member": .property,
            "constant": .constant, "constant.builtin": .value, "boolean": .value, "variable.builtin": .value,
            "number": .number, "float": .number,
            "variable": nil, "variable.parameter": nil, "embedded": nil, "none": nil, "spell": nil, "nospell": nil,
        ]
        return table.mapValues { Mapping(kind: $0) }
    }()
}

// MARK: - 编辑换算

/// NSTextStorage 的编辑（UTF-16）→ tree-sitter 的 InputEdit（UTF-16LE 字节 + 行列）。
///
/// SwiftTreeSitter 按 UTF-16LE 喂文本，所以字节偏移是 UTF-16 偏移的两倍；
/// Point 的 row 是行号（按 \n 计），column 是从行首算起的字节数。
public enum TreeSitterEdit {
    /// editedRange 是编辑后文本里的范围，changeInLength 是长度变化（同 NSTextStorage）
    public static func inputEdit(oldText: NSString, newText: NSString, editedRange: NSRange, changeInLength: Int) -> InputEdit {
        let start = editedRange.location
        let newEnd = NSMaxRange(editedRange)
        let oldEnd = newEnd - changeInLength
        let startPoint = point(at: start, in: newText)
        let oldEndPoint = point(at: oldEnd, in: oldText, from: start, startPoint: startPoint)
        let newEndPoint = point(at: newEnd, in: newText, from: start, startPoint: startPoint)
        return InputEdit(startByte: start * 2, oldEndByte: oldEnd * 2, newEndByte: newEnd * 2,
                         startPoint: startPoint, oldEndPoint: oldEndPoint, newEndPoint: newEndPoint)
    }

    /// location 处的行列
    public static func point(at location: Int, in text: NSString) -> Point {
        point(at: location, in: text, from: 0, startPoint: Point(row: 0, column: 0))
    }

    /// 从已知行列的 origin 往后数到 location
    static func point(at location: Int, in text: NSString, from origin: Int, startPoint: Point) -> Point {
        let location = min(location, text.length)
        var row = Int(startPoint.row)
        var lineStart = origin - Int(startPoint.column) / 2
        var buffer = [unichar](repeating: 0, count: 4096)
        var position = origin
        while position < location {
            let count = min(buffer.count, location - position)
            text.getCharacters(&buffer, range: NSRange(location: position, length: count))
            for index in 0..<count where buffer[index] == 0x0A {
                row += 1
                lineStart = position + index + 1
            }
            position += count
        }
        return Point(row: row, column: (location - lineStart) * 2)
    }
}

// MARK: - 高亮会话

/// 一个文档的 tree-sitter 解析状态：增量解析、按范围查询高亮。
///
/// 不是线程安全的，只在同一个串行队列里使用。
public final class TreeSitterHighlightSession {
    public let grammar: String
    private let layer: LanguageLayer
    /// 当前树对应的文本
    public private(set) var text: NSString = ""

    public init?(grammar: String) {
        guard let configuration = TreeSitterGrammars.configuration(named: grammar) else { return nil }
        let layerConfiguration = LanguageLayer.Configuration(
            maximumLanguageDepth: 4,
            languageProvider: { name in
                TreeSitterGrammars.canonicalName(name).flatMap(TreeSitterGrammars.configuration(named:))
            })
        guard let layer = try? LanguageLayer(languageConfig: configuration, configuration: layerConfiguration) else { return nil }
        self.grammar = grammar
        self.layer = layer
    }

    /// 整篇重新解析
    public func replace(with newText: NSString) {
        let oldText = text
        text = newText
        let edit = TreeSitterEdit.inputEdit(oldText: oldText, newText: newText,
                                            editedRange: NSRange(location: 0, length: newText.length),
                                            changeInLength: newText.length - oldText.length)
        _ = layer.didChangeContent(content(for: newText), using: edit, resolveSublayers: true)
    }

    /// 增量解析：editedRange、changeInLength 同 NSTextStorage（相对于上一次的文本）
    public func edit(newText: NSString, editedRange: NSRange, changeInLength: Int) {
        // 对不上（漏掉了某次编辑）时整篇重来
        guard text.length + changeInLength == newText.length, NSMaxRange(editedRange) <= newText.length else {
            return replace(with: newText)
        }
        let edit = TreeSitterEdit.inputEdit(oldText: text, newText: newText, editedRange: editedRange, changeInLength: changeInLength)
        text = newText
        _ = layer.didChangeContent(content(for: newText), using: edit, resolveSublayers: true)
    }

    private func content(for text: NSString) -> LanguageLayer.Content {
        // NSString 本身就是 UTF-16，按块取字符转成 UTF-16LE 字节
        let length = text.length
        let read: Parser.ReadBlock = { byteOffset, _ in
            let location = byteOffset / 2
            guard location < length else { return nil }
            let count = min(4096, length - location)
            var buffer = [unichar](repeating: 0, count: count)
            text.getCharacters(&buffer, range: NSRange(location: location, length: count))
            return buffer.withUnsafeBytes { Data($0) }
        }
        let provider: SwiftTreeSitter.Predicate.TextProvider = { range, _ in
            guard NSMaxRange(range) <= length else { return nil }
            return text.substring(with: range)
        }
        return LanguageLayer.Content(readHandler: read, textProvider: provider)
    }

    /// range 内的高亮记号（按位置排序、互不重叠）。
    ///
    /// 同一位置有多个 capture 时：范围小的（更内层的节点）优先；范围相同时查询文件里靠后的模式优先，
    /// 与 tree-sitter 官方高亮的约定一致。
    public func tokens(in range: NSRange) -> [SyntaxToken] {
        let range = NSIntersectionRange(range, NSRange(location: 0, length: text.length))
        guard range.length > 0 else { return [] }
        let text = text
        let provider: SwiftTreeSitter.Predicate.TextProvider = { range, _ in
            guard NSMaxRange(range) <= text.length else { return nil }
            return text.substring(with: range)
        }
        guard let cursor = try? layer.executeQuery(.highlights, in: IndexSet(integersIn: Range(range)!)) else { return [] }

        // kind 为 nil 的是 @none：清掉外层节点的颜色（如 Markdown 代码块里的代码）
        struct Paint { let range: NSRange; let kind: TokenKind?; let pattern: Int; let order: Int }
        var paints: [Paint] = []
        var order = 0
        for match in cursor.resolve(with: SwiftTreeSitter.Predicate.Context(textProvider: provider)) {
            for capture in match.captures {
                order += 1
                guard let name = capture.name else { continue }
                let kind = TreeSitterGrammars.kind(forCapture: name)
                guard kind != nil || name == "none" else { continue }
                let clipped = NSIntersectionRange(capture.range, range)
                guard clipped.length > 0 else { continue }
                paints.append(Paint(range: clipped, kind: kind, pattern: match.patternIndex, order: order))
            }
        }
        // 先画大范围、再画小范围；同样大小时按模式顺序，后画的覆盖先画的
        paints.sort {
            if $0.range.length != $1.range.length { return $0.range.length > $1.range.length }
            if $0.pattern != $1.pattern { return $0.pattern < $1.pattern }
            return $0.order < $1.order
        }
        let kinds = TokenKind.allCases
        var cells = [UInt8](repeating: 0, count: range.length)
        for paint in paints {
            let code = paint.kind.map { UInt8(kinds.firstIndex(of: $0)! + 1) } ?? 0
            let lower = paint.range.location - range.location
            for index in lower..<(lower + paint.range.length) { cells[index] = code }
        }
        var tokens: [SyntaxToken] = []
        var index = 0
        while index < cells.count {
            let code = cells[index]
            var end = index + 1
            while end < cells.count, cells[end] == code { end += 1 }
            if code != 0 {
                tokens.append(SyntaxToken(range: NSRange(location: range.location + index, length: end - index),
                                          kind: kinds[Int(code) - 1]))
            }
            index = end
        }
        return tokens
    }

    /// 语法树里包住 range 的各级节点范围（各语言层都算，如 Markdown 里的代码块语言）
    public func enclosingNodeRanges(of range: NSRange) -> [NSRange] {
        guard NSMaxRange(range) <= text.length, let snapshot = layer.snapshot() else { return [] }
        let lower = UInt32(range.location * 2), upper = UInt32(NSMaxRange(range) * 2)
        var results: [NSRange] = []
        snapshot.enumerateSnapshots(in: IndexSet()) { layerSnapshot in
            let tree = layerSnapshot.tree
            // 注入的语言只在它管的那几段里算
            if layerSnapshot.depth > 0,
               !tree.includedRanges.contains(where: { $0.bytes.lowerBound <= lower && upper <= $0.bytes.upperBound }) {
                return
            }
            var node = tree.rootNode?.descendant(in: lower..<upper)
            while let current = node {
                let nodeRange = current.range
                if nodeRange.location <= range.location, NSMaxRange(nodeRange) >= NSMaxRange(range) { results.append(nodeRange) }
                node = current.parent
            }
        }
        return results
    }

    /// 根语言层当前的语法树
    var rootTree: Tree? { layer.snapshot()?.rootSnapshot.tree }

    /// 根节点 S 表达式（调试用）
    public var debugTree: String? {
        layer.snapshot()?.rootSnapshot.tree.rootNode?.sExpressionString
    }
}
