import Foundation

/// 段落重排：把段落按指定显示宽度重新折行。
///
/// - 每行开头的缩进、注释符（// # -- 等，块注释中间行的 *）和 Markdown 引用符 > 原样保留在每一行；
/// - 列表项（- * + 1. 1)，可带 [ ] [x]）首行保留标记，后续行用同宽的空格对齐；
/// - 空行、只有注释符的行、前缀不同的行分隔段落；Markdown 的标题、代码块、表格、分隔线不动；
/// - 中日韩文字之间不加空格，可以在任意两个字之间断行（行首不放句读等收尾标点）。
public enum Reflow {
    public struct Options: Equatable {
        /// 每行最多的显示列数（中日韩全角字符算两列，制表符按 tabWidth）
        public var width: Int
        public var tabWidth: Int
        /// 语言的行注释符，如 // #
        public var lineComment: String?
        /// 有块注释时，中间行开头的 * 也当前缀
        public var hasBlockComment: Bool
        /// Markdown：认得引用、列表，跳过标题、代码块、表格
        public var markdown: Bool
        /// 代码文件：只排注释行（正文是代码，不能动）
        public var commentsOnly: Bool

        public init(width: Int = 80, tabWidth: Int = 4, lineComment: String? = nil, hasBlockComment: Bool = false,
                    markdown: Bool = false, commentsOnly: Bool = false) {
            self.width = width
            self.tabWidth = tabWidth
            self.lineComment = lineComment
            self.hasBlockComment = hasBlockComment
            self.markdown = markdown
            self.commentsOnly = commentsOnly
        }
    }

    /// 重排选区所在的段落：空光标排光标所在的段落，有选区时排选区覆盖的各行里的每个段落。
    /// 没有可排的段落或结果不变时返回 nil。
    public static func reflow(_ string: String, selectedRanges: [NSRange], options: Options) -> EditingResult? {
        let text = string as NSString
        let lines = parseLines(text, options: options)
        guard !lines.isEmpty else { return nil }

        // 要排的段落（行号区间），去重；多个选区碰到同一段落时区间会重叠，合并成一个
        var paragraphs: [ClosedRange<Int>] = []
        for selection in selectedRanges {
            let first = lineNumber(at: selection.location, in: lines)
            let lastLocation = selection.length > 0 ? NSMaxRange(selection) - 1 : selection.location
            let last = lineNumber(at: lastLocation, in: lines)
            if selection.length == 0 {
                if let paragraph = paragraph(around: first, in: lines) { paragraphs.append(paragraph) }
            } else {
                paragraphs += split(first...last, in: lines)
            }
        }
        paragraphs = paragraphs.sorted { $0.lowerBound < $1.lowerBound }.reduce(into: []) { merged, range in
            if let last = merged.last, range.lowerBound <= last.upperBound {
                merged[merged.count - 1] = last.lowerBound...max(last.upperBound, range.upperBound)
            } else {
                merged.append(range)
            }
        }
        guard !paragraphs.isEmpty else { return nil }

        var replacements: [Replacement] = []
        var selections: [NSRange] = []
        var delta = 0
        let keepsSelection = selectedRanges.contains { $0.length > 0 }
        for paragraph in paragraphs {
            let start = lines[paragraph.lowerBound].range.location
            let end = lines[paragraph.upperBound].contentEnd
            let range = NSRange(location: start, length: end - start)
            let original = text.substring(with: range)
            let reflowed = fill(Array(lines[paragraph]), options: options)
            let newLength = (reflowed as NSString).length
            if reflowed != original { replacements.append(Replacement(range: range, string: reflowed)) }
            selections.append(keepsSelection ? NSRange(location: start + delta, length: newLength)
                                             : NSRange(location: start + delta + newLength, length: 0))
            delta += newLength - range.length
        }
        guard !replacements.isEmpty else { return nil }
        return EditingResult(replacements: replacements, selectedRanges: selections)
    }

    // MARK: 逐行解析

    struct Line {
        var range: NSRange
        var contentEnd: Int
        /// 缩进 + 注释符 / 引用符 + 其后的空白
        var prefix: String
        /// 用来比较是否同一段的前缀（去掉末尾空白）
        var base: String
        /// 列表标记（含其后的空白），如 "- "、"1. "、"- [ ] "
        var listMarker: String?
        var body: String
        /// 不参与重排（空行、标题、代码块等）
        var isBreak: Bool
        var hasComment: Bool
    }

    static func parseLines(_ text: NSString, options: Options) -> [Line] {
        var markers: [String] = []
        if let comment = options.lineComment, !comment.isEmpty {
            // 文档注释 ///、//!，以及 ## 这样的重复写法
            markers += [comment + String(comment.last!), comment + "!", comment]
        }
        if options.hasBlockComment, !options.markdown { markers.append("*") }
        let quote = options.markdown

        var lines: [Line] = []
        var inFence = false
        var location = 0
        repeat {
            var lineEnd = 0, contentEnd = 0
            text.getLineStart(nil, end: &lineEnd, contentsEnd: &contentEnd, for: NSRange(location: location, length: 0))
            let raw = text.substring(with: NSRange(location: location, length: contentEnd - location))
            var rest = Substring(raw)
            var prefix = String(rest.prefix { $0 == " " || $0 == "\t" })
            rest = rest.dropFirst(prefix.count)
            var hasComment = false
            // 块注释中间行的 * 后面要有空白（免得把 *ptr 这样的代码当成注释）
            if let marker = markers.first(where: { rest.hasPrefix($0) }),
               marker != "*" || rest == "*" || rest.hasPrefix("* ") || rest.hasPrefix("*\t") {
                hasComment = true
                prefix += marker
                rest = rest.dropFirst(marker.count)
            } else if quote {
                while rest.hasPrefix(">") {
                    prefix += ">"
                    rest = rest.dropFirst()
                    let spaces = rest.prefix { $0 == " " }
                    if !rest.hasPrefix(">") { break }
                    prefix += spaces
                    rest = rest.dropFirst(spaces.count)
                }
            }
            // 没有注释符、引用符时只看正文（续行可以多缩进，如列表项的续行）
            let base = prefix.allSatisfy({ $0 == " " || $0 == "\t" }) ? "" : prefix
            let gap = rest.prefix { $0 == " " || $0 == "\t" }
            prefix += gap
            rest = rest.dropFirst(gap.count)
            let body = String(rest)

            var isBreak = body.trimmingCharacters(in: .whitespaces).isEmpty
            if options.markdown {
                let trimmed = body.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                    inFence.toggle()
                    isBreak = true
                } else if inFence || isStructural(trimmed) {
                    isBreak = true
                }
            }
            // 块注释的首尾行（/* 、*/）不排
            if options.hasBlockComment, !options.markdown, body.hasPrefix("/*") || body.hasSuffix("*/") && body.count <= 2 { isBreak = true }
            if options.commentsOnly, !hasComment { isBreak = true }

            lines.append(Line(range: NSRange(location: location, length: lineEnd - location), contentEnd: contentEnd,
                              prefix: prefix, base: base, listMarker: listMarker(in: body), body: body,
                              isBreak: isBreak, hasComment: hasComment))
            location = lineEnd
        } while location < text.length
        return lines
    }

    /// Markdown 里不能重排的行：标题、表格、分隔线、HTML、链接定义
    static func isStructural(_ trimmed: String) -> Bool {
        if trimmed.hasPrefix("#") || trimmed.hasPrefix("|") || trimmed.hasPrefix("<") { return true }
        let compact = trimmed.replacingOccurrences(of: " ", with: "")
        if compact.count >= 3, let first = compact.first, "-*_=".contains(first), compact.allSatisfy({ $0 == first }) { return true }
        if trimmed.hasPrefix("["), trimmed.contains("]:") { return true }
        return false
    }

    private static let listPattern = try! NSRegularExpression(pattern: "^(?:[-*+]|\\d{1,9}[.)])[ \\t]+(?:\\[[ xX]\\][ \\t]+)?")

    static func listMarker(in body: String) -> String? {
        let range = NSRange(location: 0, length: (body as NSString).length)
        guard let match = listPattern.firstMatch(in: body, range: range) else { return nil }
        // 「- 」后面没有内容的不算
        guard match.range.length < range.length else { return nil }
        return (body as NSString).substring(with: match.range)
    }

    static func lineNumber(at location: Int, in lines: [Line]) -> Int {
        var low = 0, high = lines.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if lines[mid].range.location <= location { low = mid } else { high = mid - 1 }
        }
        return low
    }

    // MARK: 分段

    /// 第 index 行能不能接在 previous 后面（同一段）
    static func continues(_ line: Line, after previous: Line) -> Bool {
        !line.isBreak && !previous.isBreak && line.listMarker == nil && line.base == previous.base
    }

    static func paragraph(around index: Int, in lines: [Line]) -> ClosedRange<Int>? {
        guard !lines[index].isBreak else { return nil }
        var first = index
        while first > 0, lines[first].listMarker == nil, continues(lines[first], after: lines[first - 1]) { first -= 1 }
        var last = index
        while last + 1 < lines.count, continues(lines[last + 1], after: lines[last]) { last += 1 }
        return first...last
    }

    static func split(_ range: ClosedRange<Int>, in lines: [Line]) -> [ClosedRange<Int>] {
        var result: [ClosedRange<Int>] = []
        var start: Int?
        for index in range {
            if lines[index].isBreak {
                if let begin = start { result.append(begin...(index - 1)) }
                start = nil
            } else if let begin = start, !continues(lines[index], after: lines[index - 1]) {
                result.append(begin...(index - 1))
                start = index
            } else if start == nil {
                start = index
            }
        }
        if let begin = start { result.append(begin...range.upperBound) }
        return result
    }

    // MARK: 折行

    /// 一个不可再分的片段，及它前面原来有没有空白
    struct Atom { var text: String; var spaceBefore: Bool; var isCJK: Bool }

    static func fill(_ paragraph: [Line], options: Options) -> String {
        let first = paragraph[0]
        let marker = first.listMarker ?? ""
        let firstPrefix = first.prefix + marker
        // 续行：前缀里的空白照抄，列表标记换成等宽空格
        let continuationPrefix = first.prefix + String(repeating: " ", count: displayWidth(marker, tabWidth: options.tabWidth))

        var atoms: [Atom] = []
        for (index, line) in paragraph.enumerated() {
            var body = Substring(line.body)
            if index == 0 { body = body.dropFirst(marker.count) }
            let lineAtoms = self.atoms(String(body))
            for (offset, var atom) in lineAtoms.enumerated() {
                if offset == 0, let previous = atoms.last {
                    // 换行处：两边都是中日韩文字时不加空格
                    atom.spaceBefore = !(previous.isCJK && atom.isCJK)
                }
                atoms.append(atom)
            }
        }

        var output: [String] = []
        var current = firstPrefix
        var currentWidth = displayWidth(firstPrefix, tabWidth: options.tabWidth)
        var hasContent = false
        for atom in atoms {
            let space = hasContent && atom.spaceBefore ? 1 : 0
            let width = displayWidth(atom.text, tabWidth: options.tabWidth)
            if hasContent, currentWidth + space + width > options.width {
                output.append(current)
                current = continuationPrefix
                currentWidth = displayWidth(continuationPrefix, tabWidth: options.tabWidth)
                hasContent = false
            }
            if hasContent, atom.spaceBefore { current += " "; currentWidth += 1 }
            current += atom.text
            currentWidth += width
            hasContent = true
        }
        output.append(current)
        return output.map { $0.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression) }.joined(separator: "\n")
    }

    /// 行首不放的收尾标点（，。、；：？！）」』】》〉”’・…ー 和西文的）、行尾不放的开括号（（「『【《〈“‘ 等），附在前后的字上
    private static let noLineStart: Set<Character> = Set("\u{FF0C}\u{3002}\u{3001}\u{FF1B}\u{FF1A}\u{FF1F}\u{FF01}\u{FF09}\u{300D}\u{300F}\u{3011}\u{300B}\u{3009}\u{201D}\u{2019}\u{30FB}\u{2026}\u{30FC},.;:?!)]}%")
    private static let noLineEnd: Set<Character> = Set("\u{FF08}\u{300C}\u{300E}\u{3010}\u{300A}\u{3008}\u{201C}\u{2018}([{")

    /// 拆成片段：西文按空白分词，中日韩文字逐字成段；标点按避头尾规则附在旁边
    static func atoms(_ body: String) -> [Atom] {
        var atoms: [Atom] = []
        var word = ""
        var space = false
        var pendingOpen = ""
        func flushWord() {
            guard !word.isEmpty else { return }
            atoms.append(Atom(text: pendingOpen + word, spaceBefore: space, isCJK: false))
            pendingOpen = ""
            word = ""
            space = false
        }
        for character in body {
            if character == " " || character == "\t" {
                flushWord()
                space = true
                continue
            }
            let cjk = MultiCursor.displayWidth(of: String(character)) == 2
            if cjk || (noLineStart.contains(character) && word.isEmpty) {
                flushWord()
                if noLineStart.contains(character), !space, var last = atoms.popLast() {
                    // 收尾标点粘在前一个片段上
                    last.text += String(character)
                    atoms.append(last)
                } else if noLineEnd.contains(character) {
                    pendingOpen += String(character)
                } else {
                    atoms.append(Atom(text: pendingOpen + String(character), spaceBefore: space, isCJK: cjk))
                    pendingOpen = ""
                }
                space = false
            } else {
                word.append(character)
            }
        }
        flushWord()
        if !pendingOpen.isEmpty { atoms.append(Atom(text: pendingOpen, spaceBefore: space, isCJK: true)) }
        return atoms
    }

    static func displayWidth(_ string: String, tabWidth: Int) -> Int {
        var width = 0
        for character in string {
            if character == "\t" {
                width += max(1, tabWidth) - width % max(1, tabWidth)
            } else {
                width += MultiCursor.displayWidth(of: String(character))
            }
        }
        return width
    }
}
