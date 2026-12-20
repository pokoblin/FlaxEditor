import Foundation
import Markdown

/// Markdown 里的 TeX 公式（$…$、$$…$$）。
///
/// swift-markdown 不认识公式，里面的 _、* 会被当成强调。解析前先把公式换成占位符，
/// 行数保持不变（预览按源码行号同步滚动），生成 HTML 后再换回带原文的元素，由 KaTeX 在页面里渲染。
public enum MarkdownMath {
    public struct Formula: Equatable {
        public let tex: String
        public let display: Bool
    }

    static let open: Character = "\u{E000}"
    static let close: Character = "\u{E001}"
    /// 多行块公式的后续行
    static let continuation: Character = "\u{E002}"

    /// 换出公式。没有 $ 时原样返回
    public static func extract(_ source: String) -> (text: String, formulas: [Formula]) {
        guard source.contains("$") else { return (source, []) }
        var formulas: [Formula] = []
        var lines = source.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var fence: (character: Character, count: Int)?
        let codeLines = indentedCodeLines(source, lines: lines)
        var index = 0
        while index < lines.count {
            let line = lines[index]
            // 缩进代码块内不处理
            if codeLines.contains(index) { index += 1; continue }
            let indent = line.prefix { $0 == " " || $0 == "\t" }
            let trimmed = line.dropFirst(indent.count)

            // 围栏代码块内不处理
            if let marker = fenceMarker(trimmed) {
                if let current = fence {
                    if marker.character == current.character, marker.count >= current.count,
                       trimmed.dropFirst(marker.count).allSatisfy({ $0 == " " || $0 == "\t" }) {
                        fence = nil
                    }
                } else {
                    fence = marker
                }
                index += 1
                continue
            }
            if fence != nil { index += 1; continue }

            // 块公式：以 $$ 开头的行
            if trimmed.hasPrefix("$$") {
                let rest = trimmed.dropFirst(2)
                let body = rest.trimmingCharacters(in: .whitespaces)
                if body.count >= 2, body.hasSuffix("$$") {
                    formulas.append(Formula(tex: String(body.dropLast(2)).trimmingCharacters(in: .whitespaces), display: true))
                    lines[index] = indent + placeholder(formulas.count - 1)
                    index += 1
                    continue
                }
                if let end = (index + 1 ..< lines.count).first(where: {
                    lines[$0].trimmingCharacters(in: .whitespaces).hasSuffix("$$")
                }) {
                    var parts = [String(rest)]
                    parts += lines[(index + 1)..<end]
                    let last = lines[end].trimmingCharacters(in: .whitespaces)
                    parts.append(String(last.dropLast(2)))
                    let tex = parts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                    formulas.append(Formula(tex: tex, display: true))
                    lines[index] = indent + placeholder(formulas.count - 1)
                    for k in (index + 1)...end {
                        let lineIndent = lines[k].prefix { $0 == " " || $0 == "\t" }
                        lines[k] = lineIndent + String(continuation)
                    }
                    index = end + 1
                    continue
                }
            }

            lines[index] = replaceInline(line, formulas: &formulas)
            index += 1
        }
        return (lines.joined(separator: "\n"), formulas)
    }

    /// 缩进代码块（4 个空格或制表符）所在的行（从 0 开始）。列表项里的缩进不算代码，所以交给 swift-markdown 判断；
    /// 只在有带 $ 的缩进行时才多解析一次
    private static func indentedCodeLines(_ source: String, lines: [String]) -> Set<Int> {
        let candidate = lines.contains { line in
            (line.hasPrefix("    ") || line.hasPrefix("\t") || line.hasPrefix(" \t") || line.hasPrefix("  \t") || line.hasPrefix("   \t"))
                && line.contains("$")
        }
        guard candidate else { return [] }
        var collector = CodeBlockLines()
        collector.visit(Markdown.Document(parsing: source, options: [.disableSmartOpts]))
        return collector.lines
    }

    private struct CodeBlockLines: MarkupWalker {
        var lines = Set<Int>()

        mutating func visitCodeBlock(_ codeBlock: CodeBlock) {
            guard let range = codeBlock.range else { return }
            lines.formUnion((range.lowerBound.line - 1)...(range.upperBound.line - 1))
        }
    }

    private static func fenceMarker(_ trimmed: Substring) -> (character: Character, count: Int)? {
        guard let first = trimmed.first, first == "`" || first == "~" else { return nil }
        let count = trimmed.prefix { $0 == first }.count
        return count >= 3 ? (first, count) : nil
    }

    private static func placeholder(_ index: Int) -> String {
        String(open) + String(index) + String(close)
    }

    /// 行内公式：$x$（开头 $ 后不是空白，结尾 $ 前不是空白、后面不是数字）和 $$x$$；跳过 `代码` 和 \$
    private static func replaceInline(_ line: String, formulas: inout [Formula]) -> String {
        guard line.contains("$") else { return line }
        let chars = Array(line)
        var out = ""
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\\", i + 1 < chars.count {
                out.append(c); out.append(chars[i + 1]); i += 2; continue
            }
            if c == "`" {
                // 行内代码：找同样长度的反引号串
                var run = 0
                while i + run < chars.count, chars[i + run] == "`" { run += 1 }
                var j = i + run
                var closing: Int?
                while j < chars.count {
                    if chars[j] == "`" {
                        var r = 0
                        while j + r < chars.count, chars[j + r] == "`" { r += 1 }
                        if r == run { closing = j + r; break }
                        j += r
                    } else {
                        j += 1
                    }
                }
                let end = closing ?? (i + run)
                out += String(chars[i..<end])
                i = end
                continue
            }
            if c == "$" {
                let isDouble = i + 1 < chars.count && chars[i + 1] == "$"
                let width = isDouble ? 2 : 1
                let start = i + width
                if start < chars.count, !chars[start].isWhitespace, chars[start] != "$",
                   let end = closingDollar(chars, from: start, width: width) {
                    let tex = String(chars[start..<end])
                    formulas.append(Formula(tex: tex, display: isDouble))
                    out += placeholder(formulas.count - 1)
                    i = end + width
                    continue
                }
                out += String(chars[i..<min(chars.count, i + width)])
                i += width
                continue
            }
            out.append(c)
            i += 1
        }
        return out
    }

    private static func closingDollar(_ chars: [Character], from start: Int, width: Int) -> Int? {
        var j = start
        while j < chars.count {
            if chars[j] == "\\" { j += 2; continue }
            // 公式不跨行内代码
            if chars[j] == "`" { return nil }
            if chars[j] == "$" {
                if width == 2 {
                    if j + 1 < chars.count, chars[j + 1] == "$", !chars[j - 1].isWhitespace { return j }
                } else if !chars[j - 1].isWhitespace, !(j + 1 < chars.count && (chars[j + 1].isNumber || chars[j + 1] == "$")) {
                    return j
                }
            }
            j += 1
        }
        return nil
    }

    /// 把 HTML 里的占位符换回公式元素；落在标签里（如图片的 alt、链接的 title）的换回原文
    public static func restore(_ html: String, formulas: [Formula]) -> String {
        guard !formulas.isEmpty, html.contains(open) || html.contains(continuation) else { return html }
        var out = ""
        out.reserveCapacity(html.utf8.count)
        var iterator = html.makeIterator()
        var pendingNewline = false
        // 文本里的 < 都已转义，未转义的 < 只会是标签的开头
        var inTag = false
        var quote: Character?
        while let c = iterator.next() {
            if pendingNewline {
                pendingNewline = false
                if c == continuation { continue }
                out.append("\n")
            }
            switch c {
            case "\n":
                pendingNewline = true
            case continuation:
                continue
            case open:
                var digits = ""
                while let d = iterator.next(), d != close { digits.append(d) }
                if let index = Int(digits), formulas.indices.contains(index) {
                    let formula = formulas[index]
                    if inTag {
                        let dollars = formula.display ? "$$" : "$"
                        out += HTMLEscaping.attribute(dollars + formula.tex + dollars)
                    } else {
                        let kind = formula.display ? "math-display" : "math-inline"
                        out += "<span class=\"\(kind)\">\(HTMLEscaping.text(formula.tex))</span>"
                    }
                }
            default:
                if inTag {
                    if let current = quote {
                        if c == current { quote = nil }
                    } else if c == "\"" || c == "'" {
                        quote = c
                    } else if c == ">" {
                        inTag = false
                    }
                } else if c == "<" {
                    inTag = true
                }
                out.append(c)
            }
        }
        if pendingNewline { out.append("\n") }
        return out
    }
}
