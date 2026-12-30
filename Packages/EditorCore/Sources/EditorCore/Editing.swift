import Foundation

/// 一对自动补全的括号或引号（单个字符）
public struct BracketPair: Equatable, Sendable {
    public let open: Character
    public let close: Character

    public init(open: Character, close: Character) {
        self.open = open
        self.close = close
    }

    public var isQuote: Bool { open == close }
}

/// 按语言的编辑规则：自动补全的配对、回车 / 输入时的缩进规则
public struct EditingRules: @unchecked Sendable {
    public var pairs: [BracketPair]
    /// 选中文字后输入时只用来包住选区的符号（如 Markdown 的 * _ ~），自动补全不用
    public var surroundOnly: [BracketPair] = []
    /// 光标前的文本匹配时，回车后多缩进一级
    public var increaseIndent: NSRegularExpression?
    /// 输入后当前行变得匹配时，这一行少缩进一级
    public var decreaseIndent: NSRegularExpression?

    public init(pairs: [BracketPair], increaseIndent: NSRegularExpression? = nil, decreaseIndent: NSRegularExpression? = nil) {
        self.pairs = pairs
        self.increaseIndent = increaseIndent
        self.decreaseIndent = decreaseIndent
    }

    public static func pairs(_ list: [String]) -> [BracketPair] {
        list.compactMap { entry in
            let characters = Array(entry)
            return characters.count == 2 ? BracketPair(open: characters[0], close: characters[1]) : nil
        }
    }

    public static let defaultPairs = pairs(["()", "[]", "{}", "\"\"", "''"])
    public static let defaultIncrease = try! NSRegularExpression(pattern: "[{(\\[]\\s*$")
    public static let defaultDecrease = try! NSRegularExpression(pattern: "^\\s*[}\\])]")

    /// 没写 pairs / indent 的语言：括号缩进
    public static let standard = EditingRules(pairs: defaultPairs, increaseIndent: defaultIncrease, decreaseIndent: defaultDecrease)
    /// 纯文本：只补括号和双引号，不加缩进
    public static let plainText = EditingRules(pairs: pairs(["()", "[]", "{}", "\"\""]))

    func pair(opening character: Character) -> BracketPair? { pairs.first { $0.open == character } }
    /// 选中文字后输入的符号能包住选区时的配对：语言的配对、通用的括号引号，加上 surroundOnly
    func surroundPair(opening character: Character) -> BracketPair? {
        pair(opening: character) ?? surroundOnly.first { $0.open == character }
            ?? Self.surroundDefaults.first { $0.open == character }
    }
    static let surroundDefaults = pairs(["()", "[]", "{}", "\"\"", "''", "``"])
    func pair(closing character: Character) -> BracketPair? { pairs.first { $0.close == character } }
}

// MARK: - 输入

/// 输入一个字符时的自动补全括号 / 引号、跳过右括号、减少缩进
public enum TypingAssist {
    /// 输入 text（一个字符）。没有任何特殊处理时返回 nil（交给普通输入）。
    /// - autoPair：是否自动补全括号
    /// - surround：有选区时输入引号、括号等是否包住选区
    /// - indentUnit：缩进单位；tabWidth 用于把空格缩进按级减少
    public static func insert(_ text: String, in string: NSString, at selections: [TextSelection], rules: EditingRules,
                              autoPair: Bool, surround: Bool = true, indentUnit: String, tabWidth: Int = 4) -> MultiCursor.Edit? {
        guard text.count == 1, let character = text.first else { return nil }
        var pieces: [MultiCursor.Piece] = []
        var special = false
        for selection in selections {
            var piece = MultiCursor.Piece(range: selection.range, string: text, selection: NSRange(location: (text as NSString).length, length: 0))
            if selection.range.length > 0 {
                if surround, let wrapped = surroundPiece(character, in: string, selection: selection, rules: rules) {
                    piece = wrapped
                    special = true
                }
            } else if autoPair, let paired = pairPiece(character, in: string, selection: selection, rules: rules) {
                piece = paired
                special = true
            } else if let outdented = outdentPiece(text, in: string, selection: selection, rules: rules, indentUnit: indentUnit, tabWidth: tabWidth) {
                piece = outdented
                special = true
            }
            pieces.append(piece)
        }
        guard special else { return nil }
        return MultiCursor.makeEdit(pieces: pieces)
    }

    /// 有选区：用括号 / 引号包住，包好后仍选中原来的文字（再输入一次可以再包一层，如 **粗体**）
    private static func surroundPiece(_ character: Character, in string: NSString, selection: TextSelection, rules: EditingRules) -> MultiCursor.Piece? {
        let range = selection.range
        guard let pair = rules.surroundPair(opening: character) else { return nil }
        let inner = string.substring(with: range)
        let open = String(pair.open) as NSString
        return MultiCursor.Piece(range: range, string: String(pair.open) + inner + String(pair.close),
                                 selection: NSRange(location: open.length, length: (inner as NSString).length))
    }

    private static func pairPiece(_ character: Character, in string: NSString, selection: TextSelection, rules: EditingRules) -> MultiCursor.Piece? {
        let range = selection.range
        let text = String(character)
        let location = range.location
        let next = Self.character(in: string, at: location)
        let previous = location > 0 ? Self.character(in: string, before: location) : nil

        // 右侧正好是同一个右括号 / 引号：跳过
        if rules.pair(closing: character) != nil, next == character {
            // 空替换 + 选区落在其后 = 只把光标右移
            return MultiCursor.Piece(range: NSRange(location: location, length: 0), string: "",
                                     selection: NSRange(location: (text as NSString).length, length: 0))
        }
        guard let pair = rules.pair(opening: character), previous != "\\" else { return nil }
        if pair.isQuote {
            // 词中间、紧跟在字母数字后面不补（如 don't）
            if let previous, isWordCharacter(previous) || previous == character { return nil }
            if let next, isWordCharacter(next) { return nil }
        } else if let next, !(next.isWhitespace || rules.pairs.contains(where: { $0.close == next && !$0.isQuote }) || ",;:".contains(next)) {
            return nil
        }
        let open = (String(pair.open) as NSString).length
        return MultiCursor.Piece(range: range, string: String(pair.open) + String(pair.close), selection: NSRange(location: open, length: 0))
    }

    /// 输入后这一行变得匹配 decreaseIndent（如行首输入 }、Python 的 else:）时少缩进一级
    private static func outdentPiece(_ text: String, in string: NSString, selection: TextSelection, rules: EditingRules,
                                     indentUnit: String, tabWidth: Int) -> MultiCursor.Piece? {
        guard let decrease = rules.decreaseIndent else { return nil }
        let range = selection.range
        let line = string.lineRange(for: NSRange(location: range.location, length: 0))
        let contentEnd = MultiCursor.lineContentEnd(string, containing: range.location)
        guard NSMaxRange(range) <= contentEnd else { return nil }
        let before = string.substring(with: NSRange(location: line.location, length: range.location - line.location))
        let after = string.substring(with: NSRange(location: NSMaxRange(range), length: contentEnd - NSMaxRange(range)))
        let oldLine = string.substring(with: NSRange(location: line.location, length: contentEnd - line.location))
        let newLine = before + text + after
        guard matches(decrease, newLine), !matches(decrease, oldLine) else { return nil }

        let indent = String(before.prefix { $0 == " " || $0 == "\t" })
        guard !indent.isEmpty else { return nil }
        let reduced = removeOneLevel(from: indent, indentUnit: indentUnit, tabWidth: tabWidth)
        let rest = String(before.dropFirst(indent.count))
        let replacement = reduced + rest + text
        return MultiCursor.Piece(range: NSRange(location: line.location, length: NSMaxRange(range) - line.location),
                                 string: replacement, selection: NSRange(location: (replacement as NSString).length, length: 0))
    }

    /// 去掉一级缩进：末尾是制表符时去掉一个，否则去掉最多一个缩进单位宽的空格
    static func removeOneLevel(from indent: String, indentUnit: String, tabWidth: Int) -> String {
        if indent.hasSuffix("\t") { return String(indent.dropLast()) }
        let width = indentUnit == "\t" ? max(1, tabWidth) : max(1, indentUnit.count)
        var result = indent
        var removed = 0
        while removed < width, result.hasSuffix(" ") {
            result.removeLast()
            removed += 1
        }
        return result
    }

    // MARK: 退格

    /// 在空的一对括号 / 引号中间退格时两边一起删；没有这种光标时返回 nil
    public static func deleteBackward(in string: NSString, at selections: [TextSelection], rules: EditingRules) -> MultiCursor.Edit? {
        var any = false
        var pieces: [MultiCursor.Piece] = []
        for selection in selections {
            let location = selection.head
            if selection.isEmpty, location > 0,
               let previous = character(in: string, before: location), let next = character(in: string, at: location),
               let pair = rules.pair(opening: previous), pair.close == next {
                let start = string.rangeOfComposedCharacterSequence(at: location - 1).location
                let end = NSMaxRange(string.rangeOfComposedCharacterSequence(at: location))
                pieces.append(MultiCursor.Piece(range: NSRange(location: start, length: end - start), string: "", selection: NSRange(location: 0, length: 0)))
                any = true
            } else if !selection.isEmpty {
                pieces.append(MultiCursor.Piece(range: selection.range, string: "", selection: NSRange(location: 0, length: 0)))
            } else if location > 0 {
                pieces.append(MultiCursor.Piece(range: string.rangeOfComposedCharacterSequence(at: location - 1), string: "", selection: NSRange(location: 0, length: 0)))
            } else {
                pieces.append(MultiCursor.Piece(range: NSRange(location: 0, length: 0), string: "", selection: NSRange(location: 0, length: 0)))
            }
        }
        return any ? MultiCursor.makeEdit(pieces: pieces) : nil
    }

    // MARK: 工具

    static func character(in string: NSString, at location: Int) -> Character? {
        guard location < string.length else { return nil }
        return string.substring(with: string.rangeOfComposedCharacterSequence(at: location)).first
    }

    static func character(in string: NSString, before location: Int) -> Character? {
        guard location > 0 else { return nil }
        return string.substring(with: string.rangeOfComposedCharacterSequence(at: location - 1)).first
    }

    static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
    }

    static func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil
    }
}

// MARK: - 回车

public enum SmartIndent {
    /// 回车：沿用当前行缩进；光标前匹配 increaseIndent（如以 { 或 : 结尾）时多缩进一级；
    /// 光标在一对空括号中间时展开成三行，光标落在中间缩进好的那一行。
    /// continuesLists：Markdown 列表项里回车续上下一项（见 MarkdownList）；breaksTableCells：表格单元格里回车插入 <br>
    public static func newline(in string: NSString, at selections: [TextSelection], rules: EditingRules?, indentUnit: String,
                               continuesLists: Bool = false, breaksTableCells: Bool = false) -> MultiCursor.Edit {
        var following: [Replacement] = []
        let pieces = selections.map { selection -> MultiCursor.Piece in
            var range = selection.range
            if breaksTableCells, MarkdownTable.isInsideCell(string, at: range.location),
               NSMaxRange(range) <= MultiCursor.lineContentEnd(string, containing: range.location) {
                let text = MarkdownTable.cellLineBreak
                return MultiCursor.Piece(range: range, string: text, selection: NSRange(location: (text as NSString).length, length: 0))
            }
            if continuesLists, let list = MarkdownList.newline(in: string, at: range) {
                // 后面的序号只在单光标时跟着改，多光标时各处的改动会互相重叠
                if selections.count == 1 { following = list.following }
                return list.piece
            }
            let lineStart = string.lineRange(for: NSRange(location: range.location, length: 0)).location
            let contentEnd = MultiCursor.lineContentEnd(string, containing: range.location)
            let before = string.substring(with: NSRange(location: lineStart, length: range.location - lineStart))
            let indent = String(before.prefix { $0 == " " || $0 == "\t" })

            guard let rules else {
                let text = "\n" + indent
                return MultiCursor.Piece(range: range, string: text, selection: NSRange(location: (text as NSString).length, length: 0))
            }
            // 光标后面的空白一起换掉，免得新行开头留着空格
            var afterStart = NSMaxRange(range)
            while afterStart < contentEnd, [0x20, 0x09].contains(string.character(at: afterStart)) { afterStart += 1 }
            let after = string.substring(with: NSRange(location: afterStart, length: max(0, contentEnd - afterStart)))

            let trimmedBefore = before.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
            let opener = trimmedBefore.last.flatMap { rules.pair(opening: $0) }.flatMap { $0.isQuote ? nil : $0 }
            if let opener, after.first == opener.close {
                range = NSRange(location: range.location, length: afterStart - range.location)
                let first = "\n" + indent + indentUnit
                let text = first + "\n" + indent
                return MultiCursor.Piece(range: range, string: text, selection: NSRange(location: (first as NSString).length, length: 0))
            }
            let increase = rules.increaseIndent.map { TypingAssist.matches($0, trimmedBefore) } ?? false
            let text = "\n" + indent + (increase ? indentUnit : "")
            return MultiCursor.Piece(range: range, string: text, selection: NSRange(location: (text as NSString).length, length: 0))
        }
        guard var edit = MultiCursor.makeEdit(pieces: pieces) else { return MultiCursor.insertNewline(string, at: selections) }
        edit.replacements += following
        return edit
    }
}

extension MultiCursor {
    /// 一处替换：range 基于编辑前；selection 是替换后选区在 string 里的位置
    public struct Piece: Equatable {
        public var range: NSRange
        public var string: String
        public var selection: NSRange

        public init(range: NSRange, string: String, selection: NSRange) {
            self.range = range
            self.string = string
            self.selection = selection
        }
    }

    /// 由各处替换算出编辑；区间重叠时返回 nil
    public static func makeEdit(pieces: [Piece]) -> Edit? {
        let sorted = pieces.sorted { $0.range.location < $1.range.location }
        for (a, b) in zip(sorted, sorted.dropFirst()) where NSMaxRange(a.range) > b.range.location {
            return nil
        }
        var delta = 0
        var replacements: [Replacement] = []
        var selections: [TextSelection] = []
        for piece in sorted {
            let start = piece.range.location + delta
            selections.append(TextSelection(anchor: start + piece.selection.location, head: start + NSMaxRange(piece.selection)))
            let length = (piece.string as NSString).length
            if piece.range.length > 0 || length > 0 { replacements.append(Replacement(range: piece.range, string: piece.string)) }
            delta += length - piece.range.length
        }
        return Edit(replacements: replacements, selections: normalize(selections))
    }
}
