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

// MARK: - 保存前处理

public enum SaveCleanup {
    /// 保存前的替换：删除每行行尾的空格 / 制表符，确保文末有换行（空文本不加）
    public static func replacements(in text: NSString, trimTrailingWhitespace: Bool, ensureFinalNewline: Bool) -> [TextReplacement] {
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
                if trimmed < end {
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
    /// 按行首判断文件用制表符还是空格缩进（最多看 maxLines 个缩进行）；没有缩进行时返回 nil
    public static func detect(_ text: NSString, maxLines: Int = 500) -> IndentStyle? {
        var tabs = 0, spaces = 0
        text.enumerateLines { line, stop in
            if line.hasPrefix("\t") {
                tabs += 1
            } else if line.hasPrefix("  ") {
                // 只有一个空格开头的多半是块注释续行（ * ），不算
                spaces += 1
            }
            if tabs + spaces >= maxLines { stop.pointee = true }
        }
        if tabs == 0 && spaces == 0 { return nil }
        return tabs > spaces ? .tabs : .spaces
    }
}
