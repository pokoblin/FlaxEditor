import Foundation
import Markdown

/// 预览里的一个顶层块
public struct MarkdownPreviewBlock: Equatable, Sendable {
    /// 块的 HTML。块内元素带 data-l / data-le（起止源码行，0 起），相对于块的起始行；flat 时为绝对行号
    public let html: String
    /// 源码起始行（0 起）
    public let startLine: Int
    /// 源码结束行（含）
    public let endLine: Int

    public init(html: String, startLine: Int, endLine: Int) {
        self.html = html
        self.startLine = startLine
        self.endLine = endLine
    }
}

/// 一次渲染的结果
public struct MarkdownPreviewContent: Equatable, Sendable {
    public var blocks: [MarkdownPreviewBlock]
    /// 含 HTML 块：标签可能跨块（如 <details> 包着 Markdown），只能整页替换；块内行号为绝对值
    public var isFlat: Bool

    public init(blocks: [MarkdownPreviewBlock], isFlat: Bool) {
        self.blocks = blocks
        self.isFlat = isFlat
    }

    /// 整页 HTML（flat 时直接拼接；否则每块包一层带起始行的 div）
    public var bodyHTML: String {
        if isFlat { return blocks.map(\.html).joined(separator: "\n") }
        return blocks.map { "<div class=\"fx-b\" data-s=\"\($0.startLine)\">\($0.html)</div>" }.joined(separator: "\n")
    }
}

/// Markdown → HTML（swift-markdown 解析，GFM 表格、删除线、任务列表，GitHub 式提示块和裸链接）。
///
/// 块级元素带源码行号，供预览与编辑器同步滚动；代码块交给 highlighter 上色。
/// 不是线程安全的（代码块高亮有缓存），在同一个串行队列里使用。
public final class MarkdownHTMLRenderer {
    /// 代码块上色：返回 nil 表示不认识这种语言
    public typealias CodeHighlighter = (_ code: String, _ language: String) -> [SyntaxToken]?

    private let highlighter: CodeHighlighter?
    /// 代码块 HTML 缓存（语言 + 代码），每次渲染后只留用到的
    private var codeCache: [String: String] = [:]

    public init(highlighter: CodeHighlighter? = nil) {
        self.highlighter = highlighter
    }

    public func render(_ source: String) -> MarkdownPreviewContent {
        let (prepared, formulas) = MarkdownMath.extract(source)
        let document = Markdown.Document(parsing: prepared, options: [.disableSmartOpts])
        let flat = Self.containsHTMLBlock(document)
        var writer = HTMLWriter(highlight: { [weak self] code, language in self?.highlightedCode(code, language: language) })
        var blocks: [MarkdownPreviewBlock] = []
        for child in document.children {
            let (start, end) = HTMLWriter.lines(of: child) ?? (blocks.last.map { $0.endLine + 1 } ?? 0, blocks.last.map { $0.endLine + 1 } ?? 0)
            writer.base = flat ? 0 : start
            writer.out = ""
            writer.block(child, tight: false)
            blocks.append(MarkdownPreviewBlock(html: MarkdownMath.restore(writer.out, formulas: formulas), startLine: start, endLine: end))
        }
        codeCache = codeCache.filter { writer.usedCodeKeys.contains($0.key) }
        return MarkdownPreviewContent(blocks: blocks, isFlat: flat)
    }

    private static func containsHTMLBlock(_ markup: Markup) -> Bool {
        if markup is HTMLBlock { return true }
        return markup.children.contains { $0 is BlockMarkup && containsHTMLBlock($0) }
    }

    /// 代码块里的内容（已转义、已上色）
    private func highlightedCode(_ code: String, language: String) -> (html: String, key: String) {
        let key = language + "\u{0}" + code
        if let cached = codeCache[key] { return (cached, key) }
        let html: String
        if !language.isEmpty, let tokens = highlighter?(code, language), !tokens.isEmpty {
            html = Self.spans(code, tokens: tokens)
        } else {
            html = HTMLEscaping.text(code)
        }
        codeCache[key] = html
        return (html, key)
    }

    /// 按记号包 <span class="tk-种类">
    static func spans(_ code: String, tokens: [SyntaxToken]) -> String {
        let text = code as NSString
        var out = ""
        var position = 0
        for token in tokens.sorted(by: { $0.range.location < $1.range.location }) {
            let range = NSIntersectionRange(token.range, NSRange(location: 0, length: text.length))
            guard range.length > 0, range.location >= position else { continue }
            if range.location > position {
                out += HTMLEscaping.text(text.substring(with: NSRange(location: position, length: range.location - position)))
            }
            out += "<span class=\"tk-\(token.kind.rawValue)\">" + HTMLEscaping.text(text.substring(with: range)) + "</span>"
            position = NSMaxRange(range)
        }
        if position < text.length { out += HTMLEscaping.text(text.substring(from: position)) }
        return out
    }
}

// MARK: - 转义

public enum HTMLEscaping {
    public static func text(_ string: String) -> String {
        guard string.contains(where: { $0 == "&" || $0 == "<" || $0 == ">" }) else { return string }
        var out = ""
        out.reserveCapacity(string.utf8.count + 16)
        for character in string {
            switch character {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            default: out.append(character)
            }
        }
        return out
    }

    public static func attribute(_ string: String) -> String {
        text(string).replacingOccurrences(of: "\"", with: "&quot;")
    }
}

// MARK: - 标题锚点

/// GitHub 式标题锚点：小写，去掉标点（保留字母、数字、空格、- 和 _），空格换成 -；重名的依次加 -1、-2
public struct HeadingSlugger {
    private var used: [String: Int] = [:]

    public init() {}

    public mutating func slug(_ title: String) -> String {
        var base = ""
        for scalar in title.lowercased().unicodeScalars {
            if scalar == " " { base += "-" } else if scalar == "-" || scalar == "_" || CharacterSet.alphanumerics.contains(scalar) {
                base.unicodeScalars.append(scalar)
            }
        }
        if let count = used[base] {
            used[base] = count + 1
            var candidate = "\(base)-\(count)"
            while used[candidate] != nil { candidate += "-1" }
            used[candidate] = 1
            return candidate
        }
        used[base] = 1
        return base
    }
}

// MARK: - 生成 HTML

private struct HTMLWriter {
    var out = ""
    /// 行号的基准（相对块起始行；flat 时为 0）
    var base = 0
    var slugger = HeadingSlugger()
    var usedCodeKeys: Set<String> = []
    let highlight: (String, String) -> (html: String, key: String)?
    private var linkDepth = 0

    init(highlight: @escaping (String, String) -> (html: String, key: String)?) {
        self.highlight = highlight
    }

    /// 源码起止行（0 起，含）
    static func lines(of markup: Markup) -> (Int, Int)? {
        guard let range = markup.range else { return nil }
        let start = max(0, range.lowerBound.line - 1)
        return (start, max(start, range.upperBound.line - 1))
    }

    private func lineAttributes(_ markup: Markup) -> String {
        guard let (start, end) = Self.lines(of: markup) else { return "" }
        return " data-l=\"\(start - base)\" data-le=\"\(end - base)\""
    }

    // MARK: 块

    mutating func block(_ markup: Markup, tight: Bool) {
        switch markup {
        case let paragraph as Paragraph:
            if tight {
                inlines(paragraph)
            } else {
                out += "<p\(lineAttributes(paragraph))>"
                inlines(paragraph)
                out += "</p>\n"
            }
        case let heading as Heading:
            let level = min(max(heading.level, 1), 6)
            let id = slugger.slug(heading.plainText)
            out += "<h\(level) id=\"\(HTMLEscaping.attribute(id))\"\(lineAttributes(heading))>"
            inlines(heading)
            out += "</h\(level)>\n"
        case let quote as BlockQuote:
            blockQuote(quote)
        case let code as CodeBlock:
            codeBlock(code)
        case let html as HTMLBlock:
            out += html.rawHTML
            if !html.rawHTML.hasSuffix("\n") { out += "\n" }
        case let rule as ThematicBreak:
            out += "<hr\(lineAttributes(rule))>\n"
        case let list as OrderedList:
            let start = list.startIndex == 1 ? "" : " start=\"\(list.startIndex)\""
            out += "<ol\(start)\(taskListClass(list))\(lineAttributes(list))>\n"
            listItems(list)
            out += "</ol>\n"
        case let list as UnorderedList:
            out += "<ul\(taskListClass(list))\(lineAttributes(list))>\n"
            listItems(list)
            out += "</ul>\n"
        case let table as Markdown.Table:
            self.table(table)
        default:
            for child in markup.children { block(child, tight: tight) }
        }
    }

    private func taskListClass(_ list: Markup) -> String {
        list.children.contains { ($0 as? ListItem)?.checkbox != nil } ? " class=\"contains-task-list\"" : ""
    }

    /// 紧凑列表（项之间、项内各块之间都没有空行）的段落不包 <p>
    private static func isTight(_ list: Markup) -> Bool {
        var previousEnd: Int?
        for item in list.children {
            guard let (start, _) = lines(of: item) else { continue }
            if let previousEnd, start > previousEnd + 1 { return false }
            previousEnd = contentEnd(item)
            var childEnd: Int?
            for child in item.children {
                guard let (childStart, _) = lines(of: child) else { continue }
                if let childEnd, childStart > childEnd + 1 { return false }
                childEnd = contentEnd(child)
            }
        }
        return true
    }

    /// 最后一行内容所在行（列表项、列表的范围会带上后面的空行，要往里找）
    private static func contentEnd(_ markup: Markup) -> Int? {
        if markup is ListItem || markup is ListItemContainer || markup is BlockQuote,
           let last = markup.children.reversed().first(where: { $0.range != nil }) {
            return contentEnd(last)
        }
        return lines(of: markup)?.1
    }

    private mutating func listItems(_ list: Markup) {
        let tight = Self.isTight(list)
        for case let item as ListItem in list.children {
            if let checkbox = item.checkbox {
                out += "<li class=\"task-list-item\"\(lineAttributes(item))><input type=\"checkbox\" disabled\(checkbox == .checked ? " checked" : "")> "
            } else {
                out += "<li\(lineAttributes(item))>"
            }
            var first = true
            for child in item.children {
                if tight, child is Paragraph, !first { out += "\n" }
                block(child, tight: tight)
                first = false
            }
            out += "</li>\n"
        }
    }

    private static let alertKinds = ["NOTE": "Note", "TIP": "Tip", "IMPORTANT": "Important", "WARNING": "Warning", "CAUTION": "Caution"]

    /// GitHub 提示块：> [!NOTE] …
    private mutating func blockQuote(_ quote: BlockQuote) {
        if let paragraph = quote.child(at: 0) as? Paragraph, let text = paragraph.child(at: 0) as? Markdown.Text {
            let marker = text.string.trimmingCharacters(in: .whitespaces)
            if marker.hasPrefix("[!"), marker.hasSuffix("]"),
               let title = Self.alertKinds[String(marker.dropFirst(2).dropLast()).uppercased()],
               paragraph.childCount == 1 || paragraph.child(at: 1) is SoftBreak || paragraph.child(at: 1) is LineBreak {
                let kind = title.lowercased()
                out += "<div class=\"markdown-alert markdown-alert-\(kind)\"\(lineAttributes(quote))>"
                out += "<p class=\"markdown-alert-title\">\(HTMLEscaping.text(L(title)))</p>\n"
                if paragraph.childCount > 2 {
                    out += "<p\(lineAttributes(paragraph))>"
                    for child in paragraph.children.dropFirst(2) { inline(child) }
                    out += "</p>\n"
                }
                for child in quote.children.dropFirst() { block(child, tight: false) }
                out += "</div>\n"
                return
            }
        }
        out += "<blockquote\(lineAttributes(quote))>\n"
        for child in quote.children { block(child, tight: false) }
        out += "</blockquote>\n"
    }

    private mutating func codeBlock(_ code: CodeBlock) {
        // 信息串只取第一个词：```swift title="x" → swift
        let language = (code.language ?? "").split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "{" }).first.map(String.init) ?? ""
        var source = code.code
        if source.hasSuffix("\n") { source.removeLast() }
        // Mermaid 图和 ```math 公式交给页面里的渲染脚本；渲染前（或失败时）显示原文
        switch language.lowercased() {
        case "mermaid":
            out += "<pre class=\"mermaid\"\(lineAttributes(code))>\(HTMLEscaping.text(source))</pre>\n"
            return
        case "math", "latex", "tex", "katex":
            out += "<div class=\"math-block\"\(lineAttributes(code))><span class=\"math-display\">\(HTMLEscaping.text(source))</span></div>\n"
            return
        default:
            break
        }
        let classAttribute = language.isEmpty ? "" : " class=\"language-\(HTMLEscaping.attribute(language))\""
        out += "<pre\(lineAttributes(code))><code\(classAttribute)>"
        if let result = highlight(source, language) {
            usedCodeKeys.insert(result.key)
            out += result.html
        } else {
            out += HTMLEscaping.text(source)
        }
        out += "</code></pre>\n"
    }

    private mutating func table(_ table: Markdown.Table) {
        let alignments = table.columnAlignments
        func cells(_ row: Markup, tag: String) {
            for (column, cell) in row.children.compactMap({ $0 as? Markdown.Table.Cell }).enumerated() {
                guard cell.colspan > 0, cell.rowspan > 0 else { continue }
                var attributes = ""
                if column < alignments.count, let alignment = alignments[column] {
                    switch alignment {
                    case .left: attributes += " style=\"text-align: left\""
                    case .center: attributes += " style=\"text-align: center\""
                    case .right: attributes += " style=\"text-align: right\""
                    }
                }
                if cell.colspan > 1 { attributes += " colspan=\"\(cell.colspan)\"" }
                if cell.rowspan > 1 { attributes += " rowspan=\"\(cell.rowspan)\"" }
                out += "<\(tag)\(attributes)>"
                inlines(cell)
                out += "</\(tag)>"
            }
        }
        out += "<table\(lineAttributes(table))>\n<thead>\n<tr\(lineAttributes(table.head))>"
        cells(table.head, tag: "th")
        out += "</tr>\n</thead>\n"
        let rows = Array(table.body.children)
        if !rows.isEmpty {
            out += "<tbody>\n"
            for row in rows {
                out += "<tr\(lineAttributes(row))>"
                cells(row, tag: "td")
                out += "</tr>\n"
            }
            out += "</tbody>\n"
        }
        out += "</table>\n"
    }

    // MARK: 行内

    private mutating func inlines(_ markup: Markup) {
        for child in markup.children { inline(child) }
    }

    private mutating func inline(_ markup: Markup) {
        switch markup {
        case let text as Markdown.Text:
            out += linkDepth > 0 ? HTMLEscaping.text(text.string) : Self.linked(text.string)
        case let emphasis as Emphasis:
            out += "<em>"; inlines(emphasis); out += "</em>"
        case let strong as Strong:
            out += "<strong>"; inlines(strong); out += "</strong>"
        case let strike as Strikethrough:
            out += "<del>"; inlines(strike); out += "</del>"
        case let code as InlineCode:
            out += "<code>" + HTMLEscaping.text(code.code) + "</code>"
        case let html as InlineHTML:
            out += html.rawHTML
        case is LineBreak:
            out += "<br>\n"
        case is SoftBreak:
            out += "\n"
        case let link as Markdown.Link:
            var attributes = " href=\"\(HTMLEscaping.attribute(link.destination ?? ""))\""
            if let title = link.title, !title.isEmpty { attributes += " title=\"\(HTMLEscaping.attribute(title))\"" }
            out += "<a\(attributes)>"
            linkDepth += 1
            inlines(link)
            linkDepth -= 1
            out += "</a>"
        case let image as Markdown.Image:
            var attributes = " src=\"\(HTMLEscaping.attribute(image.source ?? ""))\" alt=\"\(HTMLEscaping.attribute(image.plainText))\""
            if let title = image.title, !title.isEmpty { attributes += " title=\"\(HTMLEscaping.attribute(title))\"" }
            out += "<img\(attributes)>"
        case let symbol as SymbolLink:
            out += "<code>" + HTMLEscaping.text(symbol.destination ?? "") + "</code>"
        case let plain as PlainTextConvertibleMarkup where markup.childCount == 0:
            out += HTMLEscaping.text(plain.plainText)
        default:
            inlines(markup)
        }
    }

    /// [[文件名]] 链接，其余部分识别裸链接
    static func linked(_ string: String) -> String {
        guard string.contains("[[") else { return autolinked(string) }
        let text = string as NSString
        var out = "", position = 0
        for match in WikiLink.pattern.matches(in: string, range: NSRange(location: 0, length: text.length)) {
            guard let link = WikiLink(match, in: text) else { continue }
            out += autolinked(text.substring(with: NSRange(location: position, length: match.range.location - position)))
            out += "<a href=\"\(HTMLEscaping.attribute(link.url))\">\(HTMLEscaping.text(link.title))</a>"
            position = NSMaxRange(match.range)
        }
        return out + autolinked(text.substring(from: position))
    }

    private static let autolinkPattern = try! NSRegularExpression(
        pattern: #"\b(?:https?://|www\.)[^\s<]*[^\s<.,:;"'!?\]}*_~]"#, options: [.caseInsensitive])

    /// GitHub 式裸链接（https://… 和 www.…）
    static func autolinked(_ string: String) -> String {
        guard string.contains("://") || string.contains("www.") else { return HTMLEscaping.text(string) }
        let text = string as NSString
        var out = ""
        var position = 0
        for match in autolinkPattern.matches(in: string, range: NSRange(location: 0, length: text.length)) {
            var range = match.range
            // 末尾多出的右括号（URL 本身没有配对的左括号）不算
            var url = text.substring(with: range)
            while url.hasSuffix(")"), url.filter({ $0 == ")" }).count > url.filter({ $0 == "(" }).count {
                url.removeLast()
                range.length -= 1
            }
            out += HTMLEscaping.text(text.substring(with: NSRange(location: position, length: range.location - position)))
            let href = url.lowercased().hasPrefix("www.") ? "http://" + url : url
            out += "<a href=\"\(HTMLEscaping.attribute(href))\">\(HTMLEscaping.text(url))</a>"
            position = NSMaxRange(range)
        }
        out += HTMLEscaping.text(text.substring(from: position))
        return out
    }
}

// MARK: - 代码块上色

/// Markdown 代码块按语言标记上色：有 tree-sitter 语法的用它，否则用正则语法定义
public enum CodeBlockHighlighting {
    public static func tokens(code: String, language: String, usesTreeSitter: Bool) -> [SyntaxToken]? {
        let name = language.trimmingCharacters(in: .whitespaces).lowercased()
        guard !name.isEmpty else { return nil }
        let definition = self.definition(for: name)
        if usesTreeSitter {
            let grammar = definition?.treeSitter.map { $0.grammar(forExtension: name) } ?? TreeSitterGrammars.canonicalName(name)
            if let grammar, let session = TreeSitterHighlightSession(grammar: grammar) {
                let text = code as NSString
                session.replace(with: text)
                return session.tokens(in: NSRange(location: 0, length: text.length))
            }
        }
        return definition?.tokenize(code)
    }

    /// 只用正则语法定义上色（快速查看扩展用，它不带 tree-sitter 语法）
    public static func regexTokens(code: String, language: String) -> [SyntaxToken]? {
        let name = language.trimmingCharacters(in: .whitespaces).lowercased()
        return name.isEmpty ? nil : definition(for: name)?.tokenize(code)
    }

    /// 语言标记 → 语法定义：名称 → 扩展名 → tree-sitter 别名（js → JavaScript）
    static func definition(for name: String) -> SyntaxDefinition? {
        let all = SyntaxDefinitions.all
        if let match = all.first(where: { $0.name.lowercased() == name }) { return match }
        if let match = all.first(where: { $0.extensions.contains(name) }) { return match }
        if let grammar = TreeSitterGrammars.canonicalName(name) {
            return all.first { $0.treeSitter?.grammar == grammar }
        }
        return nil
    }
}
