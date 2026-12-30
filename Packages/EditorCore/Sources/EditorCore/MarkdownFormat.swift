import Foundation

/// Markdown 格式命令：行内样式（再执行一次就去掉）、整行样式、链接
public enum MarkdownFormat {
    public enum InlineStyle: CaseIterable, Sendable {
        case bold, italic, strikethrough, code

        public var marker: String {
            switch self {
            case .bold: return "**"
            case .italic: return "*"
            case .strikethrough: return "~~"
            case .code: return "`"
            }
        }
    }

    public enum BlockStyle: Equatable, Sendable {
        /// 0 为正文
        case heading(Int)
        case bulletedList, numberedList, taskList, quote
    }

    // MARK: 行内

    /// 给选中的文字加上或去掉样式；没有选区时作用于光标所在的词，不在词上时插入一对符号
    public static func toggle(_ style: InlineStyle, in string: NSString, at selections: [TextSelection]) -> MultiCursor.Edit? {
        let marker = style.marker, width = (marker as NSString).length
        var targets: [(selection: TextSelection, ranges: [NSRange])] = []
        for selection in selections {
            if selection.isEmpty {
                targets.append((selection, MultiCursor.wordRange(at: selection.head, in: string).map { [$0] } ?? []))
            } else {
                targets.append((selection, segments(of: selection.range, in: string).map { balanced($0, marker, in: string) }))
            }
        }
        let ranges = targets.flatMap(\.ranges)
        let removes = !ranges.isEmpty && ranges.allSatisfy { isWrapped($0, style, in: string) != nil }

        var replacements: [Replacement] = []
        var carets: [Int] = []
        for target in targets {
            if target.ranges.isEmpty {
                guard target.selection.isEmpty else { continue }
                replacements.append(Replacement(range: target.selection.range, string: marker + marker))
                carets.append(target.selection.head)
                continue
            }
            for range in target.ranges {
                let wrapped = isWrapped(range, style, in: string)
                if removes {
                    // 符号在选区里面还是外面
                    let inner = wrapped == .inside ? NSRange(location: range.location + width, length: range.length - 2 * width) : range
                    replacements.append(Replacement(range: NSRange(location: inner.location - width, length: width), string: ""))
                    replacements.append(Replacement(range: NSRange(location: NSMaxRange(inner), length: width), string: ""))
                } else if wrapped == nil {
                    replacements.append(Replacement(range: NSRange(location: range.location, length: 0), string: marker))
                    replacements.append(Replacement(range: NSRange(location: NSMaxRange(range), length: 0), string: marker))
                }
            }
        }
        guard !replacements.isEmpty else { return nil }
        replacements.sort { $0.range.location < $1.range.location }
        // 两个光标在同一个词里会算出重复的替换
        for (a, b) in zip(replacements, replacements.dropFirst()) where a.range == b.range || NSMaxRange(a.range) > b.range.location { return nil }

        let newSelections = targets.map { target -> TextSelection in
            if carets.contains(target.selection.head), target.ranges.isEmpty {
                return TextSelection(caret: shift(target.selection.head, by: replacements, afterInsertions: false) + width)
            }
            guard !target.selection.isEmpty else {
                return TextSelection(caret: shift(target.selection.head, by: replacements, afterInsertions: target.selection.head == target.ranges[0].location))
            }
            // 选区收在符号里面，再执行一次正好去掉
            let range = target.ranges.isEmpty ? target.selection.range
                : NSUnionRange(target.ranges[0], target.ranges[target.ranges.count - 1])
            let start = shift(range.location, by: replacements, afterInsertions: true)
            let end = shift(NSMaxRange(range), by: replacements, afterInsertions: false)
            return TextSelection(anchor: start, head: max(start, end))
        }
        return MultiCursor.Edit(replacements: replacements, selections: newSelections)
    }

    /// 选区只含一头的符号、另一头的符号紧挨在外面（跨行选区再执行一次时）：把里面的那头也让出去
    private static func balanced(_ range: NSRange, _ marker: String, in string: NSString) -> NSRange {
        let width = (marker as NSString).length, end = NSMaxRange(range)
        func has(_ location: Int) -> Bool {
            location >= 0 && location + width <= string.length && string.substring(with: NSRange(location: location, length: width)) == marker
        }
        guard range.length > width else { return range }
        let opens = has(range.location), closes = has(end - width)
        if opens, !closes, has(end) { return NSRange(location: range.location + width, length: range.length - width) }
        if closes, !opens, has(range.location - width) { return NSRange(location: range.location, length: range.length - width) }
        return range
    }

    private enum Wrapping { case inside, outside }

    private static func isWrapped(_ range: NSRange, _ style: InlineStyle, in string: NSString) -> Wrapping? {
        let character = (style.marker as NSString).character(at: 0), width = (style.marker as NSString).length
        func run(from start: Int, step: Int, limit: Int) -> Int {
            var count = 0, index = start
            while index != limit, index >= 0, index < string.length, string.character(at: index) == character { count += 1; index += step }
            return count
        }
        // * 和 ** 共用一个字符：斜体要奇数个，粗体要两个以上
        func matches(_ left: Int, _ right: Int) -> Bool {
            let count = min(left, right)
            switch style {
            case .bold, .strikethrough: return count >= 2
            case .italic, .code: return count % 2 == 1
            }
        }
        let end = NSMaxRange(range)
        if matches(run(from: range.location - 1, step: -1, limit: -1), run(from: end, step: 1, limit: string.length)) { return .outside }
        if range.length > 2 * width,
           matches(run(from: range.location, step: 1, limit: end), run(from: end - 1, step: -1, limit: range.location - 1)) { return .inside }
        return nil
    }

    /// 选区按行拆开，去掉行首的列表、标题、引用符号和两端空白
    private static func segments(of range: NSRange, in string: NSString) -> [NSRange] {
        var result: [NSRange] = []
        var location = range.location
        while location < NSMaxRange(range) {
            let line = string.lineRange(for: NSRange(location: location, length: 0))
            var start = location, end = min(MultiCursor.lineContentEnd(string, containing: location), NSMaxRange(range))
            if end > line.location {
                let prefix = blockPrefix(string.substring(with: NSRange(location: line.location, length: max(end, start) - line.location)))
                start = max(start, line.location + prefix)
            }
            while start < end, isBlank(string.character(at: start)) { start += 1 }
            while end > start, isBlank(string.character(at: end - 1)) { end -= 1 }
            if end > start { result.append(NSRange(location: start, length: end - start)) }
            guard NSMaxRange(line) > location else { break }
            location = NSMaxRange(line)
        }
        return result
    }

    private static func isBlank(_ character: UInt16) -> Bool { character == 0x20 || character == 0x09 || character == 0x3000 }

    /// 替换后的位置；正好在插入处时，afterInsertions 决定算在插入内容的后面还是前面
    private static func shift(_ location: Int, by replacements: [Replacement], afterInsertions: Bool) -> Int {
        var delta = 0
        for replacement in replacements {
            let range = replacement.range, length = (replacement.string as NSString).length
            if range.location > location || (range.location == location && (range.length > 0 || !afterInsertions)) { break }
            if NSMaxRange(range) <= location { delta += length - range.length } else { delta += range.location + length - location }
        }
        return location + delta
    }

    // MARK: 链接

    /// 选中的文字变成 [文字]()，光标放进括号；选中的是网址时变成 [](网址)，光标放在方括号里
    public static func link(in string: NSString, at selections: [TextSelection]) -> MultiCursor.Edit? {
        MultiCursor.makeEdit(pieces: selections.map { selection in
            let range = selection.isEmpty ? (MultiCursor.wordRange(at: selection.head, in: string) ?? selection.range) : selection.range
            let text = string.substring(with: range)
            let isURL = text.range(of: "^(https?://|mailto:)\\S+$", options: [.regularExpression, .caseInsensitive]) != nil
            let caret = isURL || text.isEmpty ? 1 : (text as NSString).length + 3
            return MultiCursor.Piece(range: range, string: isURL ? "[](\(text))" : "[\(text)]()", selection: NSRange(location: caret, length: 0))
        })
    }

    // MARK: 整行

    private static let headingPattern = try! NSRegularExpression(pattern: "^#{1,6}(?:[ \\t]+|$)")
    private static let quotePattern = try! NSRegularExpression(pattern: "^>[ \\t]?")

    /// 行首的缩进和块级符号的总长度
    private static func blockPrefix(_ line: String) -> Int {
        let parts = split(line)
        return parts.indent + parts.marker
    }

    private static func split(_ line: String) -> (indent: Int, marker: Int, style: BlockStyle?) {
        let indent = (String(line.prefix { $0 == " " || $0 == "\t" }) as NSString).length
        let rest = (line as NSString).substring(from: indent)
        let full = NSRange(location: 0, length: (rest as NSString).length)
        if let match = headingPattern.firstMatch(in: rest, range: full) {
            return (indent, match.range.length, .heading(rest.prefix { $0 == "#" }.count))
        }
        if let match = quotePattern.firstMatch(in: rest, range: full) { return (indent, match.range.length, .quote) }
        if let item = MarkdownList.item(in: line) {
            return (indent, item.length - indent, item.isTask ? .taskList : item.number != nil ? .numberedList : .bulletedList)
        }
        return (indent, 0, nil)
    }

    /// 选区涉及的各行换成 style；都已经是这种样式时去掉。空行跳过（只有一行时照样加）
    public static func apply(_ style: BlockStyle, in string: NSString, at selections: [TextSelection]) -> MultiCursor.Edit? {
        var lines: [NSRange] = []
        for selection in selections {
            var location = selection.range.location
            repeat {
                let line = string.lineRange(for: NSRange(location: location, length: 0))
                if lines.last?.location != line.location { lines.append(NSRange(location: line.location, length: MultiCursor.lineContentEnd(string, containing: line.location) - line.location)) }
                guard NSMaxRange(line) > location else { break }
                location = NSMaxRange(line)
            } while location < NSMaxRange(selection.range)
        }
        if lines.count > 1 { lines.removeAll { string.substring(with: $0).allSatisfy(\.isWhitespace) } }
        guard !lines.isEmpty else { return nil }
        let parts = lines.map { split(string.substring(with: $0)) }
        let removes = style == .heading(0) || parts.allSatisfy { $0.style == style }

        var replacements: [Replacement] = []
        for (index, line) in lines.enumerated() {
            let part = parts[index]
            var marker = ""
            // 引用套在外面，原来的列表、标题符号留着
            var length = part.marker
            if !removes {
                switch style {
                case .heading(let level): marker = String(repeating: "#", count: level) + " "
                case .bulletedList: marker = "- "
                case .numberedList: marker = "\(index + 1). "
                case .taskList: marker = "- [ ] "
                case .quote:
                    marker = "> "
                    length = 0
                }
            } else if style == .heading(0) {
                // 正文：只去掉标题符号
                guard case .heading? = part.style else { continue }
            }
            let isHeading: Bool = { if case .heading = style { return true }; return false }()
            // 标题不能缩进
            let start = isHeading && !removes ? line.location : line.location + part.indent
            let range = NSRange(location: start, length: line.location + part.indent + length - start)
            if string.substring(with: range) != marker { replacements.append(Replacement(range: range, string: marker)) }
        }
        guard !replacements.isEmpty else { return nil }
        let newSelections = selections.map { selection in
            TextSelection(anchor: shift(selection.anchor, by: replacements, afterInsertions: true),
                          head: shift(selection.head, by: replacements, afterInsertions: true))
        }
        return MultiCursor.Edit(replacements: replacements, selections: newSelections)
    }
}
