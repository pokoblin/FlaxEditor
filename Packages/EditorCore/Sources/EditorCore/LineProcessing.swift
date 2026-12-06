import Foundation

/// 一处文本替换（range 基于替换前的文本，UTF-16 偏移）
public struct Replacement: Equatable {
    public var range: NSRange
    public var string: String

    public init(range: NSRange, string: String) {
        self.range = range
        self.string = string
    }
}

/// 编辑结果：一组升序、互不重叠的替换，以及替换后的选区
public struct EditingResult: Equatable {
    public var replacements: [Replacement]
    public var selectedRanges: [NSRange]

    public init(replacements: [Replacement], selectedRanges: [NSRange]) {
        self.replacements = replacements
        self.selectedRanges = selectedRanges
    }

    /// 把结果应用到字符串上（测试与预览用）
    public func applied(to string: String) -> String {
        let result = NSMutableString(string: string)
        for replacement in replacements.reversed() {
            result.replaceCharacters(in: replacement.range, with: replacement.string)
        }
        return result as String
    }
}

/// 排序选项
public struct LineSortOptions: Equatable {
    public var descending = false
    public var ignoresCase = false
    /// 数字按数值比较（file2 < file10）
    public var numeric = true

    public init(descending: Bool = false, ignoresCase: Bool = false, numeric: Bool = true) {
        self.descending = descending
        self.ignoresCase = ignoresCase
        self.numeric = numeric
    }
}

/// 按模式排序：取每行的某一列或正则捕获组作为排序键
public struct LinePatternSort {
    public enum Key {
        /// 按分隔符切分后的第 column 列（从 1 开始）
        case column(separator: String, column: Int)
        /// 正则第一次匹配的第 group 个捕获组（0 为整个匹配）
        case regex(NSRegularExpression, group: Int)
    }

    public var key: Key
    public var descending = false
    public var ignoresCase = false
    /// 键按数值比较；无法解析为数字的键排在数字之后
    public var numeric = false

    public init(key: Key, descending: Bool = false, ignoresCase: Bool = false, numeric: Bool = false) {
        self.key = key
        self.descending = descending
        self.ignoresCase = ignoresCase
        self.numeric = numeric
    }

    /// 行的排序键；取不到时为 nil（排在最后）
    public func sortKey(for line: String) -> String? {
        switch key {
        case let .column(separator, column):
            guard !separator.isEmpty, column >= 1 else { return nil }
            let fields = line.components(separatedBy: separator)
            return column <= fields.count ? fields[column - 1].trimmingCharacters(in: .whitespaces) : nil
        case let .regex(regex, group):
            let ns = line as NSString
            guard let match = regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
                  group <= match.numberOfRanges - 1 else { return nil }
            let range = match.range(at: group)
            return range.location == NSNotFound ? nil : ns.substring(with: range)
        }
    }

    public func sorted(_ lines: [String]) -> [String] {
        let keyed = lines.enumerated().map { (offset: $0.offset, line: $0.element, key: sortKey(for: $0.element)) }
        let sorted = keyed.sorted { lhs, rhs in
            // 取不到键的行固定排在最后，并保持原有顺序
            switch (lhs.key, rhs.key) {
            case (nil, nil): return lhs.offset < rhs.offset
            case (nil, _): return false
            case (_, nil): return true
            case let (l?, r?):
                let order = compare(l, r)
                if order == .orderedSame { return lhs.offset < rhs.offset }
                return descending ? order == .orderedDescending : order == .orderedAscending
            }
        }
        return sorted.map(\.line)
    }

    private func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        if numeric {
            let l = Double(lhs.trimmingCharacters(in: .whitespaces))
            let r = Double(rhs.trimmingCharacters(in: .whitespaces))
            switch (l, r) {
            case let (l?, r?): return l < r ? .orderedAscending : (l > r ? .orderedDescending : .orderedSame)
            case (_?, nil): return .orderedAscending
            case (nil, _?): return .orderedDescending
            case (nil, nil): break
            }
        }
        return lhs.compare(rhs, options: ignoresCase ? [.caseInsensitive] : [])
    }
}

/// 大小写 / 命名风格转换
public enum TextCase: CaseIterable {
    case upper, lower, capitalized, camel, snake, kebab
}

/// 行操作纯函数层。
///
/// 文本内部换行统一为 LF。规则：
/// - 有选区时作用于选区覆盖的整行（多个选区分别处理，相邻或重叠的会合并）；
/// - 无选区（所有选区长度为 0）时：排序、去重、反转、打乱、删空行、删行尾空白、过滤、大小写作用于全文，
///   移动、复制、删除、合并作用于光标所在行。
/// 返回 nil 表示文本没有变化。
public enum LineProcessing {

    // MARK: 整行变换

    public static func sortLines(_ string: String, selectedRanges: [NSRange], options: LineSortOptions = .init()) -> EditingResult? {
        transformLines(string, selectedRanges: selectedRanges) { sorted($0, options: options) }
    }

    public static func sortLines(_ string: String, selectedRanges: [NSRange], pattern: LinePatternSort) -> EditingResult? {
        transformLines(string, selectedRanges: selectedRanges) { pattern.sorted($0) }
    }

    /// 删除重复行，保留首次出现；adjacentOnly 时只删除相邻的重复行
    public static func removeDuplicateLines(_ string: String, selectedRanges: [NSRange], adjacentOnly: Bool = false) -> EditingResult? {
        transformLines(string, selectedRanges: selectedRanges) { lines in
            if adjacentOnly {
                return lines.enumerated().filter { $0.offset == 0 || lines[$0.offset - 1] != $0.element }.map(\.element)
            }
            var seen = Set<String>()
            return lines.filter { seen.insert($0).inserted }
        }
    }

    public static func reverseLines(_ string: String, selectedRanges: [NSRange]) -> EditingResult? {
        transformLines(string, selectedRanges: selectedRanges) { $0.reversed() }
    }

    public static func shuffleLines<G: RandomNumberGenerator>(_ string: String, selectedRanges: [NSRange], using generator: inout G) -> EditingResult? {
        transformLines(string, selectedRanges: selectedRanges) { $0.shuffled(using: &generator) }
    }

    public static func shuffleLines(_ string: String, selectedRanges: [NSRange]) -> EditingResult? {
        var generator = SystemRandomNumberGenerator()
        return shuffleLines(string, selectedRanges: selectedRanges, using: &generator)
    }

    /// 删除空行（只含空白的行也算）
    public static func removeBlankLines(_ string: String, selectedRanges: [NSRange]) -> EditingResult? {
        transformLines(string, selectedRanges: selectedRanges) { lines in
            lines.filter { !$0.allSatisfy(\.isWhitespace) }
        }
    }

    public static func trimTrailingWhitespace(_ string: String, selectedRanges: [NSRange]) -> EditingResult? {
        transformLines(string, selectedRanges: selectedRanges) { lines in
            lines.map(trimmingTrailingWhitespace)
        }
    }

    /// 保留（keepMatches）或删除匹配正则的行
    public static func filterLines(_ string: String, selectedRanges: [NSRange], regex: NSRegularExpression, keepMatches: Bool) -> EditingResult? {
        transformLines(string, selectedRanges: selectedRanges) { lines in
            lines.filter { matches(regex, $0) == keepMatches }
        }
    }

    /// 过滤预览：目标范围内的总行数与匹配行数
    public static func filterPreview(_ string: String, selectedRanges: [NSRange], regex: NSRegularExpression) -> (total: Int, matched: Int) {
        let lines = targetLines(string, selectedRanges: selectedRanges)
        return (lines.count, lines.filter { matches(regex, $0) }.count)
    }

    /// 目标范围内的行（按模式排序的预览用）
    public static func targetLines(_ string: String, selectedRanges: [NSRange]) -> [String] {
        let text = string as NSString
        return blocks(in: text, for: selectedRanges, wholeTextIfEmpty: true)
            .flatMap { lines(of: text.substring(with: $0)) }
    }

    // MARK: 大小写

    /// 有选区时转换选中文本本身，无选区时转换全文
    public static func changeCase(_ string: String, selectedRanges: [NSRange], to textCase: TextCase) -> EditingResult? {
        let text = string as NSString
        let targets: [NSRange]
        if hasSelection(selectedRanges) {
            targets = merged(selectedRanges.filter { $0.length > 0 })
        } else {
            targets = [NSRange(location: 0, length: text.length)]
        }

        var replacements: [Replacement] = []
        var selections: [NSRange] = []
        var delta = 0
        for range in targets {
            let original = text.substring(with: range)
            let converted = convert(original, to: textCase)
            let newLength = (converted as NSString).length
            selections.append(NSRange(location: range.location + delta, length: newLength))
            if converted != original { replacements.append(Replacement(range: range, string: converted)) }
            delta += newLength - range.length
        }
        guard !replacements.isEmpty else { return nil }
        if !hasSelection(selectedRanges) {
            let length = (string as NSString).length + delta
            selections = selectedRanges.map { NSRange(location: min($0.location, length), length: 0) }
        }
        return EditingResult(replacements: replacements, selectedRanges: selections)
    }

    public static func convert(_ string: String, to textCase: TextCase) -> String {
        switch textCase {
        case .upper: return string.uppercased()
        case .lower: return string.lowercased()
        case .capitalized: return string.capitalized
        case .camel, .snake, .kebab:
            // 只转换「标识符」片段（字母、数字、_、-），保留空白和标点
            let regex = try! NSRegularExpression(pattern: "[\\p{L}\\p{N}_-]+")
            let ns = string as NSString
            let result = NSMutableString(string: string)
            for match in regex.matches(in: string, range: NSRange(location: 0, length: ns.length)).reversed() {
                let words = identifierWords(ns.substring(with: match.range))
                guard !words.isEmpty else { continue }
                let joined: String
                switch textCase {
                case .camel:
                    joined = words.enumerated().map { index, word in
                        index == 0 ? word.lowercased() : word.prefix(1).uppercased() + word.dropFirst().lowercased()
                    }.joined()
                case .snake: joined = words.map { $0.lowercased() }.joined(separator: "_")
                default: joined = words.map { $0.lowercased() }.joined(separator: "-")
                }
                result.replaceCharacters(in: match.range, with: joined)
            }
            return result as String
        }
    }

    /// 把标识符拆成单词：按 _ - 分隔，再按驼峰边界（aB、ABc）切分
    static func identifierWords(_ identifier: String) -> [String] {
        var words: [String] = []
        for part in identifier.split(whereSeparator: { $0 == "_" || $0 == "-" }) {
            let chars = Array(part)
            var current = ""
            for (i, char) in chars.enumerated() {
                if !current.isEmpty, char.isUppercase {
                    let previous = chars[i - 1]
                    let nextIsLower = i + 1 < chars.count && chars[i + 1].isLowercase
                    if previous.isLowercase || previous.isNumber || (previous.isUppercase && nextIsLower) {
                        words.append(current)
                        current = ""
                    }
                }
                current.append(char)
            }
            if !current.isEmpty { words.append(current) }
        }
        return words
    }

    // MARK: 按行编辑（光标所在行）

    public static func moveLinesUp(_ string: String, selectedRanges: [NSRange]) -> EditingResult? {
        let text = string as NSString
        let blocks = lineBlocks(in: text, for: selectedRanges)
        guard let first = blocks.first, first.location > 0 else { return nil }

        var replacements: [Replacement] = []
        var shifts: [(block: NSRange, offset: Int)] = []
        for block in blocks {
            let previousStart = text.lineRange(for: NSRange(location: block.location - 1, length: 0)).location
            let previous = text.substring(with: NSRange(location: previousStart, length: block.location - 1 - previousStart))
            let range = NSRange(location: previousStart, length: NSMaxRange(block) - previousStart)
            replacements.append(Replacement(range: range, string: text.substring(with: block) + "\n" + previous))
            shifts.append((block, -((previous as NSString).length + 1)))
        }
        return EditingResult(replacements: replacements, selectedRanges: shift(selectedRanges, by: shifts))
    }

    public static func moveLinesDown(_ string: String, selectedRanges: [NSRange]) -> EditingResult? {
        let text = string as NSString
        let blocks = lineBlocks(in: text, for: selectedRanges)
        // 下面没有行（或只剩文末换行后的空行）时不移动
        guard let last = blocks.last, NSMaxRange(last) + 1 < text.length else { return nil }

        var replacements: [Replacement] = []
        var shifts: [(block: NSRange, offset: Int)] = []
        for block in blocks {
            let nextStart = NSMaxRange(block) + 1
            let nextEnd = contentsEnd(of: text, at: nextStart)
            let next = text.substring(with: NSRange(location: nextStart, length: nextEnd - nextStart))
            let range = NSRange(location: block.location, length: nextEnd - block.location)
            replacements.append(Replacement(range: range, string: next + "\n" + text.substring(with: block)))
            shifts.append((block, (next as NSString).length + 1))
        }
        return EditingResult(replacements: replacements, selectedRanges: shift(selectedRanges, by: shifts))
    }

    /// 在下方复制一份所在行，选区移到副本上
    public static func duplicateLines(_ string: String, selectedRanges: [NSRange]) -> EditingResult? {
        let text = string as NSString
        let blocks = lineBlocks(in: text, for: selectedRanges)
        guard !blocks.isEmpty else { return nil }

        var replacements: [Replacement] = []
        var shifts: [(block: NSRange, offset: Int)] = []
        var delta = 0
        for block in blocks {
            let copy = "\n" + text.substring(with: block)
            replacements.append(Replacement(range: NSRange(location: NSMaxRange(block), length: 0), string: copy))
            delta += (copy as NSString).length
            shifts.append((block, delta))
        }
        return EditingResult(replacements: replacements, selectedRanges: shift(selectedRanges, by: shifts))
    }

    /// 删除所在行（连同换行符），光标停在原位置的行首
    public static func deleteLines(_ string: String, selectedRanges: [NSRange]) -> EditingResult? {
        let text = string as NSString
        let blocks = lineBlocks(in: text, for: selectedRanges)
        guard !blocks.isEmpty, text.length > 0 else { return nil }

        var replacements: [Replacement] = []
        var carets: [Int] = []
        var delta = 0
        for block in blocks {
            var range = block
            if NSMaxRange(range) < text.length {
                range.length += 1                       // 连同行尾换行
            } else if range.location > 0 {
                range.location -= 1; range.length += 1   // 末行：删掉前面的换行
            }
            replacements.append(Replacement(range: range, string: ""))
            // 删的是末行时光标回到上一行行首，否则停在原位置（即下一行行首）
            carets.append((range.location == block.location ? range.location : lineStart(in: text, before: block.location)) + delta)
            delta -= range.length
        }
        let finalLength = text.length + delta
        return EditingResult(replacements: replacements,
                             selectedRanges: carets.map { NSRange(location: min($0, finalLength), length: 0) })
    }

    /// 合并行：用一个空格连接并去掉各行首尾空白（保留首行缩进）。
    /// 只涉及一行时与下一行合并。
    public static func joinLines(_ string: String, selectedRanges: [NSRange]) -> EditingResult? {
        let text = string as NSString
        var blocks = lineBlocks(in: text, for: selectedRanges)
        blocks = blocks.compactMap { block in
            let isSingleLine = !text.substring(with: block).contains("\n")
            guard isSingleLine else { return block }
            guard NSMaxRange(block) < text.length else { return nil }
            let nextEnd = contentsEnd(of: text, at: NSMaxRange(block) + 1)
            return NSRange(location: block.location, length: nextEnd - block.location)
        }
        blocks = merged(blocks)

        var replacements: [Replacement] = []
        var selections: [NSRange] = []
        var delta = 0
        for block in blocks {
            let parts = lines(of: text.substring(with: block))
            let first = parts[0]
            let indent = String(first.prefix { $0 == " " || $0 == "\t" })
            let pieces = parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let joined = indent + pieces.joined(separator: " ")
            let original = text.substring(with: block)
            let newLength = (joined as NSString).length
            if joined != original { replacements.append(Replacement(range: block, string: joined)) }
            // 只合并两行时光标停在连接处，否则选中合并结果
            if hasSelection(selectedRanges) {
                selections.append(NSRange(location: block.location + delta, length: newLength))
            } else {
                let joinPoint = (indent + (pieces.first ?? "")) as NSString
                selections.append(NSRange(location: block.location + delta + joinPoint.length, length: 0))
            }
            delta += newLength - block.length
        }
        guard !replacements.isEmpty else { return nil }
        return EditingResult(replacements: replacements, selectedRanges: selections)
    }

    // MARK: 内部工具

    /// 对目标范围内的整行做变换；变换前后相同的块跳过
    static func transformLines(_ string: String, selectedRanges: [NSRange], _ transform: ([String]) -> [String]) -> EditingResult? {
        let text = string as NSString
        let selected = hasSelection(selectedRanges)
        let blocks = blocks(in: text, for: selectedRanges, wholeTextIfEmpty: true)

        var replacements: [Replacement] = []
        var selections: [NSRange] = []
        var delta = 0
        for block in blocks {
            let original = text.substring(with: block)
            let result = transform(lines(of: original)).joined(separator: "\n")
            let newLength = (result as NSString).length
            selections.append(NSRange(location: block.location + delta, length: newLength))
            if result != original { replacements.append(Replacement(range: block, string: result)) }
            delta += newLength - block.length
        }
        guard !replacements.isEmpty else { return nil }
        if !selected {
            // 作用于全文时不选中全文，光标保持原位置
            let length = text.length + delta
            selections = selectedRanges.isEmpty
                ? [NSRange(location: 0, length: 0)]
                : selectedRanges.map { NSRange(location: min($0.location, length), length: 0) }
        }
        return EditingResult(replacements: replacements, selectedRanges: selections)
    }

    static func hasSelection(_ ranges: [NSRange]) -> Bool {
        ranges.contains { $0.length > 0 }
    }

    /// 目标块：有选区时为各选区覆盖的整行，否则为全文（wholeTextIfEmpty）或光标所在行
    static func blocks(in text: NSString, for ranges: [NSRange], wholeTextIfEmpty: Bool) -> [NSRange] {
        if wholeTextIfEmpty, !hasSelection(ranges) {
            var length = text.length
            if length > 0, text.character(at: length - 1) == 0x0A { length -= 1 }  // 文末换行后的空行不算
            return [NSRange(location: 0, length: length)]
        }
        let ranges = hasSelection(ranges) ? ranges.filter { $0.length > 0 } : ranges
        return lineBlocks(in: text, for: ranges)
    }

    /// 各范围覆盖的整行（不含最后一行的换行符），升序合并
    static func lineBlocks(in text: NSString, for ranges: [NSRange]) -> [NSRange] {
        let ranges = ranges.isEmpty ? [NSRange(location: 0, length: 0)] : ranges
        let blocks = ranges.map { range -> NSRange in
            let location = min(range.location, text.length)
            let start = text.lineRange(for: NSRange(location: location, length: 0)).location
            var end = min(NSMaxRange(range), text.length)
            // 选区止于下一行行首时不包含那一行
            if range.length > 0, end > start, text.character(at: end - 1) == 0x0A { end -= 1 }
            return NSRange(location: start, length: contentsEnd(of: text, at: end) - start)
        }
        return merged(blocks)
    }

    /// 合并重叠或首尾相接（只隔一个换行）的范围
    static func merged(_ ranges: [NSRange]) -> [NSRange] {
        var result: [NSRange] = []
        for range in ranges.sorted(by: { $0.location < $1.location }) {
            if let last = result.last, range.location <= NSMaxRange(last) + 1 {
                result[result.count - 1] = NSUnionRange(last, range)
            } else {
                result.append(range)
            }
        }
        return result
    }

    /// location 所在行内容的结束位置（不含换行）
    static func contentsEnd(of text: NSString, at location: Int) -> Int {
        guard location < text.length else { return text.length }
        var start = 0, end = 0, contentsEnd = 0
        text.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: location, length: 0))
        return contentsEnd
    }

    private static func lineStart(in text: NSString, before location: Int) -> Int {
        guard location > 0 else { return 0 }
        return text.lineRange(for: NSRange(location: location - 1, length: 0)).location
    }

    static func lines(of block: String) -> [String] {
        block.components(separatedBy: "\n")
    }

    /// 把落在某个块内的选区整体平移
    private static func shift(_ selections: [NSRange], by shifts: [(block: NSRange, offset: Int)]) -> [NSRange] {
        selections.map { selection in
            guard let match = shifts.first(where: {
                selection.location >= $0.block.location && selection.location <= NSMaxRange($0.block)
            }) else { return selection }
            return NSRange(location: selection.location + match.offset, length: selection.length)
        }
    }

    private static func sorted(_ lines: [String], options: LineSortOptions) -> [String] {
        var compareOptions: String.CompareOptions = []
        if options.ignoresCase { compareOptions.insert(.caseInsensitive) }
        if options.numeric { compareOptions.insert(.numeric) }
        return lines.enumerated().sorted { lhs, rhs in
            let order = lhs.element.compare(rhs.element, options: compareOptions, range: nil, locale: .current)
            if order == .orderedSame { return lhs.offset < rhs.offset }
            return options.descending ? order == .orderedDescending : order == .orderedAscending
        }.map(\.element)
    }

    private static func trimmingTrailingWhitespace(_ line: String) -> String {
        var line = line
        while let last = line.last, last == " " || last == "\t" { line.removeLast() }
        return line
    }

    private static func matches(_ regex: NSRegularExpression, _ line: String) -> Bool {
        regex.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)) != nil
    }
}
