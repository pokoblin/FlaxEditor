import Foundation

/// 大纲中的一项（函数、类型、标题等）
public struct OutlineItem: Equatable, Sendable {
    public let title: String
    /// function / type / heading / mark / key 等，由定义文件指定
    public let kind: String
    /// 缩进层级：Markdown 为标题级别减一，其余按行首缩进相对前面各项的嵌套关系
    public let level: Int
    /// 名称在文中的范围（跳转时选中）
    public let range: NSRange

    public init(title: String, kind: String, level: Int, range: NSRange) {
        self.title = title
        self.kind = kind
        self.level = level
        self.range = range
    }
}

/// 一条大纲规则：按行匹配的正则 + 名称所在的捕获组
public struct OutlineRule: @unchecked Sendable {
    public let regex: NSRegularExpression
    public let nameGroup: Int
    public let kind: String
    /// 用这个捕获组的长度作为层级（Markdown 的 #）
    public let levelGroup: Int?
    /// 允许出现在注释里（如 // MARK:）
    public let matchesInComments: Bool

    public init(regex: NSRegularExpression, nameGroup: Int = 1, kind: String, levelGroup: Int? = nil, matchesInComments: Bool = false) {
        self.regex = regex
        self.nameGroup = nameGroup
        self.kind = kind
        self.levelGroup = levelGroup
        self.matchesInComments = matchesInComments
    }
}

extension SyntaxDefinition {
    /// 提取大纲。tokens 是同一文本的分词结果，用来排除落在注释、字符串里的匹配。
    public func outline(_ text: String, tokens: [SyntaxToken], tabWidth: Int = 4, isCancelled: () -> Bool = { false }) -> [OutlineItem] {
        guard !outlineRules.isEmpty else { return [] }
        let string = text as NSString
        let fullRange = NSRange(location: 0, length: string.length)
        // indent 为 nil 时 item.level 已确定（按捕获组），否则按缩进列数推算
        var found: [(line: Int, indent: Int?, item: OutlineItem)] = []
        for rule in outlineRules {
            if isCancelled() { return [] }
            rule.regex.enumerateMatches(in: text, options: [], range: fullRange) { match, _, _ in
                guard let match, rule.nameGroup < match.numberOfRanges else { return }
                let nameRange = match.range(at: rule.nameGroup)
                guard nameRange.location != NSNotFound, nameRange.length > 0 else { return }
                if let kind = Self.token(at: nameRange.location, in: tokens)?.kind,
                   kind == .string || kind == .character || (kind == .comment && !rule.matchesInComments) {
                    return
                }
                if rule.matchesInComments, Self.token(at: nameRange.location, in: tokens)?.kind != .comment { return }
                let title = Self.cleanTitle(string.substring(with: nameRange))
                guard !title.isEmpty else { return }
                let lineStart = string.lineRange(for: NSRange(location: nameRange.location, length: 0)).location
                var level = 0
                var indent: Int?
                if let group = rule.levelGroup, group < match.numberOfRanges, match.range(at: group).location != NSNotFound {
                    level = max(0, match.range(at: group).length - 1)
                } else {
                    indent = Self.indentColumns(in: string, from: lineStart, tabWidth: tabWidth)
                }
                found.append((lineStart, indent, OutlineItem(title: title, kind: rule.kind, level: level, range: nameRange)))
            }
        }
        // 按位置排序，同一行只保留先写的规则
        var seen = Set<Int>()
        var stack: [Int] = []  // 外层各项的缩进
        return found.sorted { $0.item.range.location < $1.item.range.location }
            .filter { seen.insert($0.line).inserted }
            .map { entry in
                guard let indent = entry.indent else { return entry.item }
                while let last = stack.last, last >= indent { stack.removeLast() }
                let level = stack.count
                stack.append(indent)
                return OutlineItem(title: entry.item.title, kind: entry.item.kind, level: level, range: entry.item.range)
            }
    }

    /// location 所在的记号
    static func token(at location: Int, in tokens: [SyntaxToken]) -> SyntaxToken? {
        var low = 0, high = tokens.count
        while low < high {
            let mid = (low + high) / 2
            if NSMaxRange(tokens[mid].range) <= location { low = mid + 1 } else { high = mid }
        }
        guard low < tokens.count, tokens[low].range.location <= location else { return nil }
        return tokens[low]
    }

    private static func indentColumns(in string: NSString, from lineStart: Int, tabWidth: Int) -> Int {
        var columns = 0, index = lineStart
        while index < string.length {
            let character = string.character(at: index)
            if character == 0x20 { columns += 1 } else if character == 0x09 { columns += tabWidth } else { break }
            index += 1
        }
        return columns
    }

    private static func cleanTitle(_ raw: String) -> String {
        let collapsed = raw.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" }).joined(separator: " ")
        return collapsed.count > 120 ? String(collapsed.prefix(120)) + "…" : collapsed
    }
}

/// 当前位置所在的大纲项：起点不晚于 location 的最后一项
public func outlineIndex(at location: Int, in items: [OutlineItem]) -> Int? {
    var low = 0, high = items.count
    while low < high {
        let mid = (low + high) / 2
        if items[mid].range.location <= location { low = mid + 1 } else { high = mid }
    }
    return low > 0 ? low - 1 : nil
}
