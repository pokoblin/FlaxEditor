import Foundation

/// 一个选区：anchor 是不动的一端，head 是活动端（光标所在）。两端相等就是一个光标。
public struct TextSelection: Equatable, Hashable {
    public var anchor: Int
    public var head: Int
    /// 上下移动时想保持的显示列（经过短行后回到长行能回到原来的列）
    public var goalColumn: Int?

    public init(anchor: Int, head: Int, goalColumn: Int? = nil) {
        self.anchor = anchor
        self.head = head
        self.goalColumn = goalColumn
    }

    public init(caret: Int) {
        self.init(anchor: caret, head: caret)
    }

    public init(range: NSRange) {
        self.init(anchor: range.location, head: NSMaxRange(range))
    }

    public var range: NSRange {
        NSRange(location: min(anchor, head), length: abs(head - anchor))
    }

    public var isEmpty: Bool { anchor == head }
}

/// 多光标编辑：各光标同时插入、删除、移动的纯计算。
///
/// 所有位置都是 UTF-16 偏移；删除和左右移动按「组合字符」（emoji、带变音符的字母）为单位；
/// 上下移动和列选择按显示列计算（制表符按 tabWidth 对齐，中日韩全角字符和 emoji 占两列）。
public enum MultiCursor {
    /// 一次多处编辑：replacements 升序、互不重叠，坐标基于编辑前的文本；selections 基于编辑后的文本
    public struct Edit: Equatable {
        public var replacements: [Replacement]
        public var selections: [TextSelection]

        public init(replacements: [Replacement], selections: [TextSelection]) {
            self.replacements = replacements
            self.selections = selections
        }
    }

    public enum Movement: Equatable {
        case left, right, up, down
        case wordLeft, wordRight
        /// 按子词（camelCase、snake_case 的一段）移动
        case subwordLeft, subwordRight
        /// 行首：先到第一个非空白字符，已经在那里时到第 0 列
        case lineStart
        case lineEnd
    }

    // MARK: 整理

    /// 按位置排序，合并重叠的选区；同一位置的光标只留一个，贴着选区端点的光标并入选区
    public static func normalize(_ selections: [TextSelection]) -> [TextSelection] {
        let sorted = selections.sorted {
            let a = $0.range, b = $1.range
            return a.location != b.location ? a.location < b.location : a.length < b.length
        }
        var result: [TextSelection] = []
        for selection in sorted {
            guard let last = result.last else { result.append(selection); continue }
            let a = last.range, b = selection.range
            let overlaps = b.location < NSMaxRange(a)
                || b.location == a.location
                || (selection.isEmpty && b.location == NSMaxRange(a))
            guard overlaps else { result.append(selection); continue }
            let end = max(NSMaxRange(a), NSMaxRange(b))
            if last.isEmpty, !selection.isEmpty {
                result[result.count - 1] = selection.anchor < selection.head
                    ? TextSelection(anchor: a.location, head: end)
                    : TextSelection(anchor: end, head: a.location)
            } else if last.anchor <= last.head {
                result[result.count - 1] = TextSelection(anchor: a.location, head: end)
            } else {
                result[result.count - 1] = TextSelection(anchor: end, head: a.location)
            }
        }
        return result
    }

    // MARK: 编辑

    /// 在每个选区处插入同一段文本（替换选中内容），光标落在插入文本之后
    public static func insert(_ text: String, at selections: [TextSelection]) -> Edit {
        insert(Array(repeating: text, count: selections.count), at: selections)
    }

    /// 每个选区插入各自的文本（如多行粘贴按行分给各光标）；texts 与 selections 一一对应
    public static func insert(_ texts: [String], at selections: [TextSelection]) -> Edit {
        let ranges = selections.map(\.range)
        return makeEdit(ranges: ranges, strings: texts)
    }

    /// 回车：每个光标处换行，并沿用该行的缩进
    public static func insertNewline(_ string: NSString, at selections: [TextSelection]) -> Edit {
        let texts = selections.map { selection -> String in
            let location = selection.range.location
            let lineStart = string.lineRange(for: NSRange(location: location, length: 0)).location
            var end = lineStart
            while end < location, isHorizontalSpace(string.character(at: end)) { end += 1 }
            return "\n" + string.substring(with: NSRange(location: lineStart, length: end - lineStart))
        }
        return insert(texts, at: selections)
    }

    /// 退格：空光标删前一个字符，选区删选中内容；全都无事可做时返回 nil
    public static func deleteBackward(_ string: NSString, at selections: [TextSelection]) -> Edit? {
        deleteEdit(selections) { selection in
            guard selection.head > 0 else { return nil }
            return string.rangeOfComposedCharacterSequence(at: selection.head - 1)
        }
    }

    /// 向后删除（fn+⌫）
    public static func deleteForward(_ string: NSString, at selections: [TextSelection]) -> Edit? {
        deleteEdit(selections) { selection in
            guard selection.head < string.length else { return nil }
            return string.rangeOfComposedCharacterSequence(at: selection.head)
        }
    }

    /// ⌥⌫：删到前一个词首
    public static func deleteWordBackward(_ string: NSString, at selections: [TextSelection]) -> Edit? {
        deleteEdit(selections) { selection in
            let start = wordBoundary(string, from: selection.head, forward: false)
            return start < selection.head ? NSRange(location: start, length: selection.head - start) : nil
        }
    }

    /// ⌘⌫：删到行首；已在行首时删掉前面的换行
    public static func deleteToLineStart(_ string: NSString, at selections: [TextSelection]) -> Edit? {
        deleteEdit(selections) { selection in
            let head = selection.head
            let lineStart = string.lineRange(for: NSRange(location: head, length: 0)).location
            if lineStart < head { return NSRange(location: lineStart, length: head - lineStart) }
            return head > 0 ? string.rangeOfComposedCharacterSequence(at: head - 1) : nil
        }
    }

    private static func deleteEdit(_ selections: [TextSelection], range: (TextSelection) -> NSRange?) -> Edit? {
        var ranges: [NSRange] = []
        for selection in selections {
            let target = selection.isEmpty ? range(selection) : selection.range
            // 无事可做的光标原地不动：用空替换占位，保证每个光标都有对应结果
            ranges.append(target ?? NSRange(location: selection.head, length: 0))
        }
        guard ranges.contains(where: { $0.length > 0 }) else { return nil }
        return makeEdit(ranges: ranges, strings: Array(repeating: "", count: ranges.count))
    }

    /// 按编辑前的区间和替换文本算出编辑；光标落在各自替换文本之后。
    /// 区间先排序，重叠的合并（多个光标删同一个字符时只删一次）。
    static func makeEdit(ranges: [NSRange], strings: [String]) -> Edit {
        let pairs = zip(ranges, strings).sorted { $0.0.location < $1.0.location }
        var merged: [Replacement] = []
        for (range, string) in pairs {
            if let last = merged.last, range.location < NSMaxRange(last.range)
                || (range.location == last.range.location && range.length == 0 && last.range.length == 0) {
                let end = max(NSMaxRange(last.range), NSMaxRange(range))
                let replacement = range.location == last.range.location && range.length == 0 && last.range.length == 0
                    ? last.string
                    : last.string + string
                merged[merged.count - 1] = Replacement(range: NSRange(location: last.range.location, length: end - last.range.location), string: replacement)
            } else {
                merged.append(Replacement(range: range, string: string))
            }
        }
        var delta = 0
        var selections: [TextSelection] = []
        for replacement in merged {
            let length = (replacement.string as NSString).length
            selections.append(TextSelection(caret: replacement.range.location + delta + length))
            delta += length - replacement.range.length
        }
        let effective = merged.filter { $0.range.length > 0 || !$0.string.isEmpty }
        return Edit(replacements: effective, selections: normalize(selections))
    }

    // MARK: 移动

    /// 移动所有光标；extending 为 true 时扩展选区（⇧）
    public static func move(_ selections: [TextSelection], _ movement: Movement, in string: NSString,
                            extending: Bool, tabWidth: Int = 4) -> [TextSelection] {
        let moved = selections.map { selection -> TextSelection in
            var origin = selection.head
            if !extending, !selection.isEmpty {
                switch movement {
                case .left: return TextSelection(caret: selection.range.location)
                case .right: return TextSelection(caret: NSMaxRange(selection.range))
                case .up, .wordLeft, .subwordLeft, .lineStart: origin = selection.range.location
                case .down, .wordRight, .subwordRight, .lineEnd: origin = NSMaxRange(selection.range)
                }
            }
            var goal: Int?
            let target: Int
            switch movement {
            case .left:
                target = origin > 0 ? string.rangeOfComposedCharacterSequence(at: origin - 1).location : 0
            case .right:
                target = origin < string.length ? NSMaxRange(string.rangeOfComposedCharacterSequence(at: origin)) : origin
            case .up, .down:
                let column = selection.goalColumn ?? displayColumn(of: origin, in: string, tabWidth: tabWidth)
                goal = column
                target = verticalTarget(from: origin, column: column, up: movement == .up, in: string, tabWidth: tabWidth)
            case .wordLeft:
                target = wordBoundary(string, from: origin, forward: false)
            case .wordRight:
                target = wordBoundary(string, from: origin, forward: true)
            case .subwordLeft:
                target = subwordBoundary(string, from: origin, forward: false)
            case .subwordRight:
                target = subwordBoundary(string, from: origin, forward: true)
            case .lineStart:
                let line = string.lineRange(for: NSRange(location: origin, length: 0))
                var firstText = line.location
                while firstText < NSMaxRange(line), isHorizontalSpace(string.character(at: firstText)) { firstText += 1 }
                target = origin == firstText ? line.location : firstText
            case .lineEnd:
                target = lineContentEnd(string, containing: origin)
            }
            return extending
                ? TextSelection(anchor: selection.anchor, head: target, goalColumn: goal)
                : TextSelection(anchor: target, head: target, goalColumn: goal)
        }
        return normalize(moved)
    }

    /// 子词边界（Xcode 的 ⌃← / ⌃→）：空白跳过；标点连成一段；下划线、小写→大写、
    /// 连续大写后接小写（HTMLParser 的 P 前）、字母与数字之间都算边界
    public static func subwordBoundary(_ string: NSString, from location: Int, forward: Bool) -> Int {
        enum Kind { case space, lower, upper, digit, underscore, other }
        // 按字素簇（emoji、国旗、ZWJ 序列、字母 + 组合符号）移动和分类，免得停在簇中间
        func kind(_ index: Int) -> Kind {
            guard let scalar = firstScalar(string, at: index) else { return .other }
            if scalar == "_" { return .underscore }
            let properties = scalar.properties
            if properties.isWhitespace { return .space }
            if properties.isUppercase { return .upper }
            if properties.isLowercase || properties.isAlphabetic { return .lower }
            if properties.numericType != nil { return .digit }
            return .other
        }
        let length = string.length
        func next(_ index: Int) -> Int { NSMaxRange(string.rangeOfComposedCharacterSequence(at: index)) }
        func previous(_ index: Int) -> Int { string.rangeOfComposedCharacterSequence(at: index - 1).location }
        var i = max(0, min(location, length))
        if forward {
            while i < length, kind(i) == .space { i = next(i) }
            guard i < length else { return i }
            let first = kind(i)
            if first == .other {
                while i < length, kind(i) == .other { i = next(i) }
                return i
            }
            while i < length, kind(i) == .underscore { i = next(i) }
            guard i < length else { return i }
            switch kind(i) {
            case .upper:
                i = next(i)
                if i < length, kind(i) == .upper {
                    // 连续大写：停在最后一个后面跟着小写的大写字母之前
                    while i < length, kind(i) == .upper, !(next(i) < length && kind(next(i)) == .lower) { i = next(i) }
                } else {
                    while i < length, kind(i) == .lower { i = next(i) }
                }
            case .lower:
                while i < length, kind(i) == .lower { i = next(i) }
            case .digit:
                while i < length, kind(i) == .digit { i = next(i) }
            default:
                break
            }
            return i
        } else {
            while i > 0, kind(previous(i)) == .space { i = previous(i) }
            guard i > 0 else { return i }
            if kind(previous(i)) == .other {
                while i > 0, kind(previous(i)) == .other { i = previous(i) }
                return i
            }
            while i > 0, kind(previous(i)) == .underscore { i = previous(i) }
            guard i > 0 else { return i }
            switch kind(previous(i)) {
            case .lower:
                while i > 0, kind(previous(i)) == .lower { i = previous(i) }
                if i > 0, kind(previous(i)) == .upper { i = previous(i) }
            case .upper:
                while i > 0, kind(previous(i)) == .upper { i = previous(i) }
            case .digit:
                while i > 0, kind(previous(i)) == .digit { i = previous(i) }
            default:
                break
            }
            return i
        }
    }

    /// index 处的完整 Unicode 标量（代理对合在一起）
    private static func firstScalar(_ string: NSString, at index: Int) -> Unicode.Scalar? {
        let char = string.character(at: index)
        if UTF16.isLeadSurrogate(char), index + 1 < string.length {
            let trail = string.character(at: index + 1)
            if UTF16.isTrailSurrogate(trail) { return Unicode.Scalar(UTF16.decode(UTF16.EncodedScalar([char, trail]))) }
        }
        return Unicode.Scalar(char)
    }

    /// 上一行 / 下一行同列的位置；已在首行 / 末行时到文首 / 文末
    private static func verticalTarget(from location: Int, column: Int, up: Bool, in string: NSString, tabWidth: Int) -> Int {
        let line = string.lineRange(for: NSRange(location: location, length: 0))
        if up {
            guard line.location > 0 else { return 0 }
            let previous = string.lineRange(for: NSRange(location: line.location - 1, length: 0))
            return index(atColumn: column, inLineStartingAt: previous.location, in: string, tabWidth: tabWidth)
        } else {
            let lineEnd = lineContentEnd(string, containing: location)
            guard lineEnd < string.length else { return string.length }
            let nextStart = NSMaxRange(line)
            return index(atColumn: column, inLineStartingAt: nextStart, in: string, tabWidth: tabWidth)
        }
    }

    // MARK: 添加光标

    /// ⌃⇧↑ / ⌃⇧↓：在最上 / 最下一个光标的上一行 / 下一行同列加一个光标
    public static func addCursor(_ selections: [TextSelection], below: Bool, in string: NSString, tabWidth: Int = 4) -> [TextSelection] {
        let sorted = normalize(selections)
        guard let edge = below ? sorted.last : sorted.first else { return selections }
        let column = edge.goalColumn ?? displayColumn(of: edge.head, in: string, tabWidth: tabWidth)
        let line = string.lineRange(for: NSRange(location: edge.head, length: 0))
        let target: Int
        if below {
            guard lineContentEnd(string, containing: edge.head) < string.length else { return sorted }
            target = index(atColumn: column, inLineStartingAt: NSMaxRange(line), in: string, tabWidth: tabWidth)
        } else {
            guard line.location > 0 else { return sorted }
            let previous = string.lineRange(for: NSRange(location: line.location - 1, length: 0))
            target = index(atColumn: column, inLineStartingAt: previous.location, in: string, tabWidth: tabWidth)
        }
        return normalize(sorted + [TextSelection(anchor: target, head: target, goalColumn: column)])
    }

    /// ⇧⌘L：把跨行的选区拆成每行一个选区（不含换行符）；光标保持不变
    public static func splitIntoLines(_ selections: [TextSelection], in string: NSString) -> [TextSelection] {
        var result: [TextSelection] = []
        for selection in selections {
            let range = selection.range
            guard range.length > 0 else { result.append(selection); continue }
            var location = range.location
            let end = NSMaxRange(range)
            repeat {
                let contentEnd = lineContentEnd(string, containing: location)
                let lineEnd = min(contentEnd, end)
                result.append(TextSelection(anchor: location, head: lineEnd))
                let next = NSMaxRange(string.lineRange(for: NSRange(location: location, length: 0)))
                if next <= location { break }
                location = next
            } while location < end
        }
        return normalize(result)
    }

    /// 矩形（列）选择：anchorLine 所在行到 headLine 所在行（两者都是行内任一位置），
    /// 每行一个从 anchorColumn 列到 headColumn 列的选区；行比列短时那一行只放一个光标在行尾。列是显示列。
    public static func columnSelection(in string: NSString, anchorLine: Int, anchorColumn: Int,
                                       headLine: Int, headColumn: Int, tabWidth: Int = 4) -> [TextSelection] {
        let first = string.lineRange(for: NSRange(location: min(anchorLine, headLine), length: 0)).location
        let last = string.lineRange(for: NSRange(location: max(anchorLine, headLine), length: 0)).location
        var result: [TextSelection] = []
        var start = first
        while true {
            let anchor = index(atColumn: anchorColumn, inLineStartingAt: start, in: string, tabWidth: tabWidth)
            let head = index(atColumn: headColumn, inLineStartingAt: start, in: string, tabWidth: tabWidth)
            result.append(TextSelection(anchor: anchor, head: head))
            let next = NSMaxRange(string.lineRange(for: NSRange(location: start, length: 0)))
            if start >= last || next <= start || next > string.length { break }
            if next == string.length, lineContentEnd(string, containing: start) == string.length { break }
            start = next
        }
        return result
    }

    // MARK: 查找下一个（⌘D）

    /// location 处的词的范围（字母、数字、下划线、中日韩文字连成一个词）；不在词上时返回 nil
    public static func wordRange(at location: Int, in string: NSString) -> NSRange? {
        let length = string.length
        func isWord(_ index: Int) -> Bool { index >= 0 && index < length && characterClass(string, at: index) == .word }
        var start = location, end = location
        if !isWord(location) {
            guard isWord(location - 1) else { return nil }
            start = location - 1
            end = location - 1
        }
        while isWord(start - 1) { start -= 1 }
        while isWord(end) { end += 1 }
        return NSRange(location: start, length: end - start)
    }

    /// 从 location 往后找 needle 的下一处（到文末后从头绕回），跳过已选中的位置。
    /// wholeWord 为 true 时只匹配完整的词。
    public static func nextOccurrence(of needle: String, in string: NSString, after location: Int,
                                      excluding: [NSRange], wholeWord: Bool) -> NSRange? {
        let length = string.length
        guard !needle.isEmpty, (needle as NSString).length <= length else { return nil }
        let excluded = Set(excluding.map { NSRange(location: $0.location, length: $0.length) }.map { "\($0.location):\($0.length)" })
        func search(_ range: NSRange) -> NSRange? {
            var searchRange = range
            while searchRange.length > 0 {
                let found = string.range(of: needle, options: [.literal], range: searchRange)
                guard found.location != NSNotFound else { return nil }
                let isExcluded = excluded.contains("\(found.location):\(found.length)")
                let isWhole = !wholeWord || (
                    (found.location == 0 || characterClass(string, at: found.location - 1) != .word)
                        && (NSMaxRange(found) >= length || characterClass(string, at: NSMaxRange(found)) != .word))
                if !isExcluded, isWhole { return found }
                let next = found.location + 1
                searchRange = NSRange(location: next, length: NSMaxRange(range) - next)
            }
            return nil
        }
        let start = min(max(0, location), length)
        return search(NSRange(location: start, length: length - start))
            ?? search(NSRange(location: 0, length: length))
    }

    // MARK: 显示列

    /// 一个字符占的显示列数：中日韩全角字符和 emoji 占两列，其余占一列（制表符另算）
    public static func displayWidth(of character: String) -> Int {
        guard let scalar = character.unicodeScalars.first else { return 0 }
        let value = scalar.value
        if scalar.properties.isEmojiPresentation { return 2 }
        if character.unicodeScalars.contains(where: { $0.value == 0xFE0F }) { return 2 }
        switch value {
        case 0x1100...0x115F, 0x2E80...0x303E, 0x3041...0x33FF, 0x3400...0x4DBF, 0x4E00...0x9FFF,
             0xA000...0xA4CF, 0xAC00...0xD7A3, 0xF900...0xFAFF, 0xFE30...0xFE4F, 0xFF00...0xFF60,
             0xFFE0...0xFFE6, 0x1F300...0x1F64F, 0x1F900...0x1F9FF, 0x20000...0x3FFFD:
            return 2
        default:
            return 1
        }
    }

    /// location 在所在行的显示列（从 0 开始）
    public static func displayColumn(of location: Int, in string: NSString, tabWidth: Int = 4) -> Int {
        let lineStart = string.lineRange(for: NSRange(location: location, length: 0)).location
        var column = 0
        var index = lineStart
        while index < location {
            let range = string.rangeOfComposedCharacterSequence(at: index)
            column += width(string, range: range, column: column, tabWidth: tabWidth)
            index = NSMaxRange(range)
        }
        return column
    }

    /// 从 lineStart 开始的那一行里，显示列 column 处的位置；落在宽字符中间时取它前面，超过行尾取行尾
    public static func index(atColumn column: Int, inLineStartingAt lineStart: Int, in string: NSString, tabWidth: Int = 4) -> Int {
        let end = lineContentEnd(string, containing: lineStart)
        var current = 0
        var index = lineStart
        while index < end {
            let range = string.rangeOfComposedCharacterSequence(at: index)
            let next = current + width(string, range: range, column: current, tabWidth: tabWidth)
            if next > column { break }
            current = next
            index = NSMaxRange(range)
        }
        return index
    }

    private static func width(_ string: NSString, range: NSRange, column: Int, tabWidth: Int) -> Int {
        if range.length == 1, string.character(at: range.location) == 0x09 {
            let tab = max(1, tabWidth)
            return tab - column % tab
        }
        return displayWidth(of: string.substring(with: range))
    }

    // MARK: 辅助

    /// 所在行内容的结尾（换行符之前）
    public static func lineContentEnd(_ string: NSString, containing location: Int) -> Int {
        var start = 0, end = 0, contentsEnd = 0
        string.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: min(location, string.length), length: 0))
        return contentsEnd
    }

    private static func isHorizontalSpace(_ char: unichar) -> Bool { char == 0x20 || char == 0x09 }

    enum CharacterClass { case space, newline, word, symbol }

    static func characterClass(_ string: NSString, at index: Int) -> CharacterClass {
        let char = string.character(at: index)
        if char == 0x0A || char == 0x0D { return .newline }
        if char == 0x20 || char == 0x09 || char == 0x3000 { return .space }
        if char == 0x5F { return .word }
        if UTF16.isLeadSurrogate(char) || UTF16.isTrailSurrogate(char) {
            let range = string.rangeOfComposedCharacterSequence(at: index)
            let scalar = string.substring(with: range).unicodeScalars.first
            return scalar.map { CharacterSet.alphanumerics.contains($0) } == true ? .word : .symbol
        }
        guard let scalar = Unicode.Scalar(char) else { return .symbol }
        return CharacterSet.alphanumerics.contains(scalar) ? .word : .symbol
    }

    /// 按词移动的落点：先跳过空白（不跨过换行之外的行），再跳过一串同类字符。
    /// 按字素簇移动，类别取簇的第一个字符，不会停在 emoji、国旗、ZWJ 序列或组合符号中间
    static func wordBoundary(_ string: NSString, from location: Int, forward: Bool) -> Int {
        let length = string.length
        func next(_ index: Int) -> Int { NSMaxRange(string.rangeOfComposedCharacterSequence(at: index)) }
        func previous(_ index: Int) -> Int { string.rangeOfComposedCharacterSequence(at: index - 1).location }
        var index = location
        if forward {
            guard index < length else { return length }
            if characterClass(string, at: index) == .newline { return next(index) }
            while index < length, characterClass(string, at: index) == .space { index = next(index) }
            guard index < length else { return length }
            let kind = characterClass(string, at: index)
            if kind == .newline { return index }
            while index < length, characterClass(string, at: index) == kind { index = next(index) }
        } else {
            guard index > 0 else { return 0 }
            if characterClass(string, at: previous(index)) == .newline { return previous(index) }
            while index > 0, characterClass(string, at: previous(index)) == .space { index = previous(index) }
            guard index > 0 else { return 0 }
            let kind = characterClass(string, at: previous(index))
            if kind == .newline { return index }
            while index > 0, characterClass(string, at: previous(index)) == kind { index = previous(index) }
        }
        return index
    }
}

// MARK: - 区间跟踪

/// 文本被编辑后，把记下的区间（片段占位符、多光标）映射到新位置
public enum RangeTracking {
    /// 一处编辑：range 是编辑前被替换的区间，newLength 是替换文本的 UTF-16 长度
    public struct Change: Equatable {
        public var range: NSRange
        public var newLength: Int

        public init(range: NSRange, newLength: Int) {
            self.range = range
            self.newLength = newLength
        }

        public var delta: Int { newLength - range.length }
    }

    /// changes 为同一次编辑里的各处修改（升序、互不重叠、坐标基于编辑前）。
    /// growsAtEdges 为 true 时，紧贴区间两端的插入算进区间（正在编辑的占位符）；否则把区间往后推或不动。
    public static func adjust(_ range: NSRange, for changes: [Change], growsAtEdges: Bool) -> NSRange {
        var result = range
        for change in changes.sorted(by: { $0.range.location > $1.range.location }) {
            result = adjust(result, for: change, growsAtEdges: growsAtEdges)
        }
        return result
    }

    static func adjust(_ range: NSRange, for change: Change, growsAtEdges: Bool) -> NSRange {
        let start = range.location, end = NSMaxRange(range)
        let editStart = change.range.location, editEnd = NSMaxRange(change.range)
        let shifted = NSRange(location: start + change.delta, length: range.length)
        let grown = NSRange(location: start, length: range.length + change.delta)

        if change.range.length == 0 {
            if editStart < start { return shifted }
            if editStart > end { return range }
            if editStart == start { return growsAtEdges ? grown : shifted }
            if editStart == end { return growsAtEdges ? grown : range }
            return grown
        }
        if editStart >= end { return range }
        if editEnd <= start { return shifted }
        if editStart >= start, editEnd <= end { return grown }
        if editStart <= start, editEnd >= end { return NSRange(location: editStart, length: change.newLength) }
        if editStart < start {
            // 编辑盖住区间开头
            return NSRange(location: editStart + change.newLength, length: end - editEnd)
        }
        // 编辑盖住区间结尾
        return NSRange(location: start, length: editStart - start)
    }
}
