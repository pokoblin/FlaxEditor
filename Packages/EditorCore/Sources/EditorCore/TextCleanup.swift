import Foundation

/// 一处文本替换（区间基于替换前的文本）
public struct TextReplacement: Equatable, Sendable {
    public var range: NSRange
    public var string: String

    public init(range: NSRange, string: String) {
        self.range = range
        self.string = string
    }
}

// MARK: - 不可见字符

/// 需要画成淡色符号的不可见字符
public enum Invisible: Equatable, Sendable {
    case space
    case tab
    case newline
    case noBreakSpace
    case ideographicSpace

    /// 显示用的符号
    public var symbol: String {
        switch self {
        case .space: return "·"
        case .tab: return "→"
        case .newline: return "¬"
        case .noBreakSpace: return "°"
        case .ideographicSpace: return "□"
        }
    }

    public static func kind(of character: unichar) -> Invisible? {
        switch character {
        case 0x20: return .space
        case 0x09: return .tab
        case 0x0A: return .newline
        case 0xA0: return .noBreakSpace
        case 0x3000: return .ideographicSpace
        default: return nil
        }
    }

    /// range 内的不可见字符（位置升序）
    public static func scan(_ text: NSString, in range: NSRange) -> [(location: Int, kind: Invisible)] {
        let end = min(NSMaxRange(range), text.length)
        guard range.location < end else { return [] }
        var result: [(Int, Invisible)] = []
        var buffer = [unichar](repeating: 0, count: end - range.location)
        text.getCharacters(&buffer, range: NSRange(location: range.location, length: end - range.location))
        for (offset, character) in buffer.enumerated() {
            if let kind = kind(of: character) { result.append((range.location + offset, kind)) }
        }
        return result
    }
}

// MARK: - 隐藏字符

/// 看不见、却会混进文本的字符（多半从网页复制带来）：零宽字符、方向控制符、软连字符、
/// 不换行空格、控制字符等。编辑器给它们画醒目的标记。
/// 不含零宽连接符 U+200C / U+200D（emoji 组合和一些文字要用）和换行类字符。
public enum HiddenCharacter {
    public static func isHidden(_ character: unichar) -> Bool {
        switch character {
        case 0x09, 0x0A, 0x0D, 0x85: return false
        case 0x00...0x1F, 0x7F...0x9F: return true
        case 0xA0, 0xAD, 0x34F, 0x61C, 0x115F, 0x1160, 0x17B4, 0x17B5, 0x180E,
             0x200B, 0x200E, 0x200F, 0x202A...0x202F, 0x2060...0x2064, 0x2066...0x206F,
             0x3164, 0xFEFF, 0xFFA0, 0xFFF9...0xFFFB:
            return true
        default: return false
        }
    }

    /// range 内隐藏字符的位置（升序）
    public static func scan(_ text: NSString, in range: NSRange) -> [Int] {
        let end = min(NSMaxRange(range), text.length)
        guard range.location < end else { return [] }
        var buffer = [unichar](repeating: 0, count: end - range.location)
        text.getCharacters(&buffer, range: NSRange(location: range.location, length: end - range.location))
        return buffer.indices.filter { isHidden(buffer[$0]) }.map { range.location + $0 }
    }
}

// MARK: - 保存前处理

public enum SaveCleanup {
    /// 保存前的替换：删除每行行尾的空格 / 制表符，确保文末有换行（空文本不加）。
    /// preserveMarkdownHardBreaks：非空行末尾以两个以上空格结尾时（Markdown 的硬换行）不删
    public static func replacements(in text: NSString, trimTrailingWhitespace: Bool, ensureFinalNewline: Bool,
                                    preserveMarkdownHardBreaks: Bool = false) -> [TextReplacement] {
        var result: [TextReplacement] = []
        let length = text.length
        var lastLineIsEmpty = length == 0 || text.character(at: length - 1) == 0x0A
        if trimTrailingWhitespace {
            var lineEnd = 0
            while lineEnd <= length {
                // 找到本行末尾（换行符位置或文本末尾）
                let lineStart = lineEnd
                var end = lineStart
                while end < length, text.character(at: end) != 0x0A { end += 1 }
                var trimmed = end
                while trimmed > lineStart, [0x20, 0x09].contains(text.character(at: trimmed - 1)) { trimmed -= 1 }
                let isHardBreak = preserveMarkdownHardBreaks && trimmed > lineStart && end - trimmed >= 2
                    && text.character(at: end - 1) == 0x20 && text.character(at: end - 2) == 0x20
                if trimmed < end, !isHardBreak {
                    result.append(TextReplacement(range: NSRange(location: trimmed, length: end - trimmed), string: ""))
                    if end == length, trimmed == lineStart { lastLineIsEmpty = true }
                }
                lineEnd = end + 1
            }
        }
        if ensureFinalNewline, !lastLineIsEmpty {
            result.append(TextReplacement(range: NSRange(location: length, length: 0), string: "\n"))
        }
        return result
    }

    /// 把替换应用到字符串（测试和无编辑器时用）
    public static func apply(_ replacements: [TextReplacement], to text: String) -> String {
        let result = NSMutableString(string: text)
        for replacement in replacements.reversed() {
            result.replaceCharacters(in: replacement.range, with: replacement.string)
        }
        return result as String
    }
}

// MARK: - 缩进识别

public enum IndentStyle: Equatable, Sendable {
    case tabs
    case spaces
}

public enum Indentation {
    /// 按行首判断文件用制表符还是空格缩进（最多看 maxLines 个缩进行，只看开头 maxLength 个 UTF-16 单元，
    /// 大文件里没有缩进行时不必扫完全文）；没有缩进行时返回 nil
    public static func detect(_ text: NSString, maxLines: Int = 500, maxLength: Int = 1_000_000) -> IndentStyle? {
        var tabs = 0, spaces = 0
        let length = min(text.length, maxLength)
        let chunkSize = 16_384
        var buffer = [unichar](repeating: 0, count: chunkSize + 1)
        var atLineStart = true
        var location = 0
        scan: while location < length {
            // 多读一个字符，判断行首两个空格时不会被分块截断
            let count = min(chunkSize + 1, length - location)
            buffer.withUnsafeMutableBufferPointer { text.getCharacters($0.baseAddress!, range: NSRange(location: location, length: count)) }
            let end = min(chunkSize, count)
            for index in 0..<end {
                let unit = buffer[index]
                if atLineStart {
                    if unit == 0x09 {
                        tabs += 1
                    } else if unit == 0x20, index + 1 < count, buffer[index + 1] == 0x20 {
                        // 只有一个空格开头的多半是块注释续行（ * ），不算
                        spaces += 1
                    }
                    if tabs + spaces >= maxLines { break scan }
                }
                atLineStart = unit == 0x0A || unit == 0x0D || unit == 0x2028 || unit == 0x2029
            }
            location += end
        }
        if tabs == 0 && spaces == 0 { return nil }
        return tabs > spaces ? .tabs : .spaces
    }
}
