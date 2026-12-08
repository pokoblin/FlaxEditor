import Foundation

/// 按行比较两段文本，生成可并排显示的对齐行
public enum LineDiff {
    public enum Kind: Equatable {
        case same, changed, deleted, inserted
    }

    /// 并排视图中的一行：left / right 为两侧的行号（0 起），nil 表示该侧此处是空白占位
    public struct Row: Equatable {
        public var kind: Kind
        public var left: Int?
        public var right: Int?
        public init(kind: Kind, left: Int?, right: Int?) {
            self.kind = kind
            self.left = left
            self.right = right
        }
    }

    /// 文本拆成行（只认 LF；末尾换行不产生额外的空行）
    public static func lines(_ text: String) -> [Substring] {
        if text.isEmpty { return [] }
        var result = text.split(separator: "\n", omittingEmptySubsequences: false)
        if text.hasSuffix("\n") { result.removeLast() }
        return result
    }

    public static func rows(old: [Substring], new: [Substring]) -> [Row] {
        // 去掉共同的首尾，CollectionDifference 只处理中间部分，大文件小改动时快很多
        var prefix = 0
        while prefix < old.count, prefix < new.count, old[prefix] == new[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < old.count - prefix, suffix < new.count - prefix,
              old[old.count - 1 - suffix] == new[new.count - 1 - suffix] { suffix += 1 }

        let oldMiddle = old[prefix..<(old.count - suffix)]
        let newMiddle = new[prefix..<(new.count - suffix)]
        var removed = Set<Int>(), inserted = Set<Int>()
        for change in newMiddle.difference(from: oldMiddle) {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }

        var rows: [Row] = (0..<prefix).map { Row(kind: .same, left: $0, right: $0) }
        var i = prefix, j = prefix
        let oldEnd = old.count - suffix, newEnd = new.count - suffix
        while i < oldEnd || j < newEnd {
            // 一段连续的删除 + 连续的插入：两两配对为“修改”，多出的单独成行
            var deletions: [Int] = []
            while i < oldEnd, removed.contains(i - prefix) { deletions.append(i); i += 1 }
            var insertions: [Int] = []
            while j < newEnd, inserted.contains(j - prefix) { insertions.append(j); j += 1 }
            if deletions.isEmpty, insertions.isEmpty {
                rows.append(Row(kind: .same, left: i, right: j))
                i += 1; j += 1
                continue
            }
            let paired = min(deletions.count, insertions.count)
            for k in 0..<paired { rows.append(Row(kind: .changed, left: deletions[k], right: insertions[k])) }
            for k in paired..<deletions.count { rows.append(Row(kind: .deleted, left: deletions[k], right: nil)) }
            for k in paired..<insertions.count { rows.append(Row(kind: .inserted, left: nil, right: insertions[k])) }
        }
        for k in 0..<suffix { rows.append(Row(kind: .same, left: oldEnd + k, right: newEnd + k)) }
        return rows
    }

    /// 连续的非 same 行合并为一块，返回每块的行区间（用于“下一处差异”和统计）
    public static func hunks(_ rows: [Row]) -> [Range<Int>] {
        var result: [Range<Int>] = []
        var start: Int?
        for (index, row) in rows.enumerated() {
            if row.kind == .same {
                if let s = start { result.append(s..<index); start = nil }
            } else if start == nil {
                start = index
            }
        }
        if let s = start { result.append(s..<rows.count) }
        return result
    }

    /// 修改行内的差异区间：去掉共同前后缀后剩下的部分（UTF-16 偏移）
    public static func inlineChange(old: Substring, new: Substring) -> (old: NSRange, new: NSRange) {
        let a = Array(old.utf16), b = Array(new.utf16)
        var p = 0
        while p < a.count, p < b.count, a[p] == b[p] { p += 1 }
        var s = 0
        while s < a.count - p, s < b.count - p, a[a.count - 1 - s] == b[b.count - 1 - s] { s += 1 }
        return (NSRange(location: p, length: a.count - p - s), NSRange(location: p, length: b.count - p - s))
    }
}
