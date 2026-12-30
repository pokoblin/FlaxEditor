import Foundation
import SwiftTreeSitter

/// tree-sitter 算出的大纲和折叠块。
///
/// 查询文件 TreeSitter/<语法名>/outline.scm 的约定：
/// - `@item.<kind>` 包住整个定义（kind 为 function、type、heading、key、mark，决定图标），按语法树嵌套算层级；
/// - `@name` 是显示的名字，`@context` 是名字前后另外显示的部分（如 Rust 的 `impl Trait for`、Go 方法的接收者），
///   同一项的各段按位置用空格连起来，跳转时选中 `@name`；
/// - `@fold` 是可折叠的节点（跨多行才算）。
///
/// 层级：Markdown 标题按级别；其余按包住它的大纲项个数。key（JSON、YAML 的键）只收前两层。
public struct TreeSitterStructure: Sendable {
    public var outline: [OutlineItem]
    public var folds: [FoldRegion]
    /// 各大纲项整个定义的范围（和 outline 一一对应），补 MARK 注释时用来算层级
    var spans: [NSRange]

    /// 把正则找到的 `// MARK:` 一类注释标记补进大纲（层级按包住它的定义算），和已有项同一位置的不要
    public func outline(addingMarks marks: [OutlineItem]) -> [OutlineItem] {
        guard !marks.isEmpty else { return outline }
        let taken = Set(outline.map(\.range.location))
        var combined = outline
        for mark in marks where !taken.contains(mark.range.location) {
            let level = spans.filter { $0.location < mark.range.location && mark.range.location < NSMaxRange($0) }.count
            combined.append(OutlineItem(title: mark.title, kind: mark.kind, level: level, range: mark.range))
        }
        return combined.sorted { $0.range.location < $1.range.location }
    }
}

extension TreeSitterGrammars {
    private static let outlineLock = NSLock()
    private static var outlineQueries: [String: Query?] = [:]

    /// 语法的大纲查询（没有 outline.scm 或编译失败时为 nil）
    static func outlineQuery(named name: String) -> Query? {
        outlineLock.lock()
        defer { outlineLock.unlock() }
        if let cached = outlineQueries[name] { return cached }
        var query: Query?
        if let pointer = languages?(name),
           let url = Bundle.module.url(forResource: "outline", withExtension: "scm", subdirectory: "TreeSitter/\(name)") {
            do {
                query = try Query(language: Language(language: pointer), data: Data(contentsOf: url))
            } catch {
                outlineFailures[name] = "\(error)"
            }
        }
        outlineQueries[name] = query
        return query
    }

    private static var outlineFailures: [String: String] = [:]

    /// 大纲查询编译失败的原因（测试用）
    public static func outlineFailure(for name: String) -> String? {
        _ = outlineQuery(named: name)
        outlineLock.lock()
        defer { outlineLock.unlock() }
        return outlineFailures[name]
    }

    /// 有大纲查询的语法
    public static func hasOutline(_ name: String) -> Bool { outlineQuery(named: name) != nil }
}

extension TreeSitterHighlightSession {
    /// 按当前语法树算大纲和折叠块（只看根语言层，注入的语言不算）。语法没有大纲查询时为 nil。
    public func structure(isCancelled: () -> Bool = { false }) -> TreeSitterStructure? {
        guard let query = TreeSitterGrammars.outlineQuery(named: grammar), let tree = rootTree else { return nil }
        return TreeSitterStructureBuilder(text: text, query: query, tree: tree).build(isCancelled: isCancelled)
    }
}

/// 跑大纲查询、整理结果
struct TreeSitterStructureBuilder {
    let text: NSString
    let query: Query
    let tree: Tree

    private struct Item {
        var span: NSRange
        var kind: String
        var title: String
        var nameRange: NSRange
        var headingLevel: Int?
    }

    func build(isCancelled: () -> Bool) -> TreeSitterStructure? {
        let text = text
        let provider: SwiftTreeSitter.Predicate.TextProvider = { range, _ in
            guard NSMaxRange(range) <= text.length else { return nil }
            return text.substring(with: range)
        }
        var items: [Item] = []
        var foldNodes: [NSRange] = []
        var count = 0
        for match in query.execute(in: tree).resolve(with: SwiftTreeSitter.Predicate.Context(textProvider: provider)) {
            count += 1
            if count % 256 == 0, isCancelled() { return nil }
            var item: (span: NSRange, kind: String, node: Node)?
            var parts: [(range: NSRange, isName: Bool)] = []
            for capture in match.captures {
                guard let name = capture.name else { continue }
                switch name {
                case "fold": foldNodes.append(capture.range)
                case "name": parts.append((capture.range, true))
                case "context": parts.append((capture.range, false))
                default:
                    if name.hasPrefix("item.") { item = (capture.range, String(name.dropFirst(5)), capture.node) }
                }
            }
            guard let item else { continue }
            parts.sort { $0.range.location < $1.range.location }
            let names = parts.filter(\.isName).map(\.range)
            var title = Self.clean(parts.map { text.substring(with: $0.range) }.joined(separator: " "))
            // ATX 标题末尾可选的 #
            if item.kind == "heading" { title = Self.trimmingClosingHashes(title) }
            guard !title.isEmpty, let first = names.first ?? parts.first?.range else { continue }
            let nameRange = NSUnionRange(first, names.last ?? first)
            let level = item.kind == "heading" ? Self.headingLevel(item.node) : nil
            items.append(Item(span: item.span, kind: item.kind, title: title, nameRange: nameRange, headingLevel: level))
        }

        // 外层在前：起点升序，起点相同时范围大的在前；同一个名字只留一项
        items.sort {
            if $0.span.location != $1.span.location { return $0.span.location < $1.span.location }
            return $0.span.length > $1.span.length
        }
        var seen = Set<Int>()
        items = items.filter { seen.insert($0.nameRange.location).inserted }

        var outline: [OutlineItem] = []
        var spans: [NSRange] = []
        var stack: [Int] = []  // 外层各项的结束位置
        for item in items {
            while let end = stack.last, end <= item.span.location { stack.removeLast() }
            let depth = stack.count
            stack.append(NSMaxRange(item.span))
            if item.kind == "key", depth > 1 { continue }
            let level = item.headingLevel.map { max(0, $0 - 1) } ?? depth
            outline.append(OutlineItem(title: item.title, kind: item.kind, level: level, range: item.nameRange))
            spans.append(item.span)
        }
        // 大纲按名字的位置排序（和正则版一致）
        let order = outline.indices.sorted { outline[$0].range.location < outline[$1].range.location }
        return TreeSitterStructure(outline: order.map { outline[$0] }, folds: folds(foldNodes), spans: order.map { spans[$0] })
    }

    /// 折叠：首行为节点起始行；节点以右括号结尾且括号不在首行时隐藏到括号之前，否则到最后一行内容末尾。
    /// 同一首行有多个节点时取范围最大的。
    private func folds(_ nodes: [NSRange]) -> [FoldRegion] {
        let length = text.length
        var byHeader: [Int: FoldRegion] = [:]
        for node in nodes where node.length > 0 && NSMaxRange(node) <= length {
            var headerStart = 0, contentsEnd = 0
            text.getLineStart(&headerStart, end: nil, contentsEnd: &contentsEnd, for: NSRange(location: node.location, length: 0))
            var end = NSMaxRange(node)
            while end > contentsEnd, Self.isWhitespace(text.character(at: end - 1)) { end -= 1 }
            guard end > contentsEnd else { continue }
            let last = text.character(at: end - 1)
            if last == 0x7D || last == 0x5D || last == 0x29 {  // } ] )
                end -= 1
            }
            guard end > contentsEnd else { continue }
            let region = FoldRegion(headerStart: headerStart, range: NSRange(location: contentsEnd, length: end - contentsEnd))
            if let existing = byHeader[headerStart], existing.range.length >= region.range.length { continue }
            byHeader[headerStart] = region
        }
        return byHeader.values.sorted { $0.range.location < $1.range.location }
    }

    private static func isWhitespace(_ character: unichar) -> Bool {
        character == 0x20 || character == 0x09 || character == 0x0A || character == 0x0D
    }

    /// Markdown 标题级别：ATX 看 # 的个数，Setext 看下划线是 = 还是 -
    private static func headingLevel(_ node: Node) -> Int? {
        for index in 0..<node.childCount {
            guard let type = node.child(at: index)?.nodeType else { continue }
            if type.hasPrefix("atx_h"), let digit = type.dropFirst(5).first?.wholeNumberValue { return digit }
            if type == "setext_h1_underline" { return 1 }
            if type == "setext_h2_underline" { return 2 }
        }
        return nil
    }

    private static func trimmingClosingHashes(_ title: String) -> String {
        var trimmed = Substring(title)
        while trimmed.last == "#" { trimmed = trimmed.dropLast() }
        guard trimmed.count < title.count else { return title }
        // 「C#」这样紧跟在文字后的 # 不是结尾标记
        guard trimmed.isEmpty || trimmed.last == " " else { return title }
        return trimmed.trimmingCharacters(in: .whitespaces)
    }

    private static func clean(_ raw: String) -> String {
        let collapsed = raw.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" || $0 == "\r" }).joined(separator: " ")
        return collapsed.count > 120 ? String(collapsed.prefix(120)) + "…" : collapsed
    }
}
