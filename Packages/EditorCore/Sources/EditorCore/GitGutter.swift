import Foundation

/// 行号栏的 Git 改动标记：当前文本和 HEAD 里的版本逐行比较的结果
public struct GitGutterMarks: Equatable, Sendable {
    public enum Kind: UInt8, Sendable {
        case added, modified, deleted

        /// 折叠首行汇总里面各行时谁优先
        var weight: Int {
            switch self {
            case .modified: return 2
            case .added: return 1
            case .deleted: return 0
            }
        }
    }

    /// 当前文本里新增、修改的行（0 起的行号）
    public var lines: [Int: Kind]
    /// 删除发生在这些行之前（行号等于当前文本的行数时表示删在末尾）
    public var deletions: Set<Int>

    public init(lines: [Int: Kind] = [:], deletions: Set<Int> = []) {
        self.lines = lines
        self.deletions = deletions
    }

    public var isEmpty: Bool { lines.isEmpty && deletions.isEmpty }

    /// 第 line 行本身的标记（新增 / 修改）
    public func kind(ofLine line: Int) -> Kind? { lines[line] }

    /// lines 区间里（含两端；删除算到区间结束之后那一行之前为止）最显眼的一种，用于折叠起来的块
    public func strongestKind(in lines: ClosedRange<Int>) -> Kind? {
        var best: Kind?
        func consider(_ kind: Kind) {
            if best == nil || kind.weight > best!.weight { best = kind }
        }
        if lines.count < self.lines.count {
            for line in lines { if let kind = self.lines[line] { consider(kind) } }
        } else {
            for (line, kind) in self.lines where lines.contains(line) { consider(kind) }
        }
        if best != .modified, deletions.contains(where: { $0 > lines.lowerBound && $0 <= lines.upperBound + 1 }) {
            consider(.deleted)
        }
        return best
    }
}

public enum GitGutter {
    /// 比较 HEAD 里的文本 base 和编辑器里的当前文本。行尾统一成 LF 再比，只改行尾不算改动。
    public static func marks(base: String, current: String, isCancelled: () -> Bool = { false }) -> GitGutterMarks {
        let old = LineDiff.lines(normalized(base))
        let new = LineDiff.lines(normalized(current))
        if isCancelled() { return GitGutterMarks() }
        let rows = LineDiff.rows(old: old, new: new)
        var marks = GitGutterMarks()
        // 已经走过的当前文本行数：删除标在下一行之前
        var nextLine = 0
        for row in rows {
            switch row.kind {
            case .same:
                nextLine = (row.right ?? nextLine) + 1
            case .changed:
                if let right = row.right { marks.lines[right] = .modified; nextLine = right + 1 }
            case .inserted:
                if let right = row.right { marks.lines[right] = .added; nextLine = right + 1 }
            case .deleted:
                marks.deletions.insert(nextLine)
            }
        }
        // 删除紧挨着修改的行时，修改的标记已经说明了，不再另画
        marks.deletions = marks.deletions.filter { marks.lines[$0] != .modified && marks.lines[$0 - 1] != .modified }
        return marks
    }

    private static func normalized(_ text: String) -> String {
        // "\r\n" 是一个字素，按 UTF-16 判断
        guard text.utf16.contains(0x0D) else { return text }
        return text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }
}
