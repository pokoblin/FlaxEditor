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

    // MARK: 最小替换

    /// 把 old 变成 new 的替换（升序、互不重叠），只碰有变化的行，行内也只换中间不同的部分。
    /// 按 UTF-16 逐字比较（不把 é 的两种写法当成相同），大改动也不会太慢，适合放在后台算
    public static func replacements(from old: String, to new: String) -> [TextReplacement] {
        let a = Array(old.utf16), b = Array(new.utf16)
        if a == b { return [] }
        let oldLines = lineRanges(a), newLines = lineRanges(b)
        // 每种行内容编个号，之后只比较整数
        var ids: [ArraySlice<UInt16>: Int] = [:]
        func number(_ units: [UInt16], _ lines: [Range<Int>]) -> [Int] {
            lines.map { line in
                let key = units[line]
                if let id = ids[key] { return id }
                ids[key] = ids.count
                return ids.count - 1
            }
        }
        let oldIDs = number(a, oldLines), newIDs = number(b, newLines)

        var result: [TextReplacement] = []
        func replace(_ from: Range<Int>, _ to: Range<Int>) {
            var from = from, to = to
            while !from.isEmpty, !to.isEmpty, a[from.lowerBound] == b[to.lowerBound] {
                from = (from.lowerBound + 1)..<from.upperBound
                to = (to.lowerBound + 1)..<to.upperBound
            }
            while !from.isEmpty, !to.isEmpty, a[from.upperBound - 1] == b[to.upperBound - 1] {
                from = from.lowerBound..<(from.upperBound - 1)
                to = to.lowerBound..<(to.upperBound - 1)
            }
            if from.isEmpty, to.isEmpty { return }
            // 不从代理对中间切开：前后各让出半个
            func splits(_ units: [UInt16], _ index: Int) -> Bool {
                index > 0 && index < units.count && UTF16.isLeadSurrogate(units[index - 1]) && UTF16.isTrailSurrogate(units[index])
            }
            if splits(a, from.lowerBound) || splits(b, to.lowerBound) {
                from = (from.lowerBound - 1)..<from.upperBound
                to = (to.lowerBound - 1)..<to.upperBound
            }
            if splits(a, from.upperBound) || splits(b, to.upperBound) {
                from = from.lowerBound..<(from.upperBound + 1)
                to = to.lowerBound..<(to.upperBound + 1)
            }
            result.append(TextReplacement(range: NSRange(location: from.lowerBound, length: from.count),
                                          string: String(decoding: b[to], as: UTF16.self)))
        }
        func units(_ lines: [Range<Int>], _ range: Range<Int>, count: Int) -> Range<Int> {
            let start = range.lowerBound < lines.count ? lines[range.lowerBound].lowerBound : count
            return range.isEmpty ? start..<start : start..<lines[range.upperBound - 1].upperBound
        }
        for hunk in changedLines(oldIDs, newIDs) {
            if hunk.old.count == hunk.new.count {
                // 行数没变：逐行换，光标落在行里也能留在原处
                for (i, j) in zip(hunk.old, hunk.new) where oldIDs[i] != newIDs[j] { replace(oldLines[i], newLines[j]) }
            } else {
                replace(units(oldLines, hunk.old, count: a.count), units(newLines, hunk.new, count: b.count))
            }
        }
        return result
    }

    /// 每行的范围，含行末换行符
    private static func lineRanges(_ units: [UInt16]) -> [Range<Int>] {
        var result: [Range<Int>] = []
        var start = 0
        for (index, unit) in units.enumerated() where unit == 0x0A {
            result.append(start..<(index + 1))
            start = index + 1
        }
        if start < units.count { result.append(start..<units.count) }
        return result
    }

    /// 有变化的行块（升序）。先用两边都只出现一次的行对齐，剩下的小块再逐行比较，避免整篇大改时慢到平方级
    private static func changedLines(_ old: [Int], _ new: [Int]) -> [(old: Range<Int>, new: Range<Int>)] {
        var result: [(old: Range<Int>, new: Range<Int>)] = []
        var work = [(old: old.indices, new: new.indices)]
        while var (a, b) = work.popLast() {
            while !a.isEmpty, !b.isEmpty, old[a.lowerBound] == new[b.lowerBound] {
                a = (a.lowerBound + 1)..<a.upperBound
                b = (b.lowerBound + 1)..<b.upperBound
            }
            while !a.isEmpty, !b.isEmpty, old[a.upperBound - 1] == new[b.upperBound - 1] {
                a = a.lowerBound..<(a.upperBound - 1)
                b = b.lowerBound..<(b.upperBound - 1)
            }
            if a.isEmpty, b.isEmpty { continue }
            if a.isEmpty || b.isEmpty {
                result.append((a, b))
                continue
            }
            let anchors = uniqueCommonLines(old, a, new, b)
            if !anchors.isEmpty {
                var i = a.lowerBound, j = b.lowerBound
                for anchor in anchors {
                    work.append((i..<anchor.old, j..<anchor.new))
                    (i, j) = (anchor.old + 1, anchor.new + 1)
                }
                work.append((i..<a.upperBound, j..<b.upperBound))
            } else if a.count * b.count <= 250_000 {
                result += smallDifference(old, a, new, b)
            } else {
                result.append((a, b))
            }
        }
        return result.sorted { ($0.old.lowerBound, $0.new.lowerBound) < ($1.old.lowerBound, $1.new.lowerBound) }
    }

    private static func smallDifference(_ old: [Int], _ a: Range<Int>, _ new: [Int], _ b: Range<Int>) -> [(old: Range<Int>, new: Range<Int>)] {
        var removed = Set<Int>(), inserted = Set<Int>()
        for change in new[b].difference(from: old[a]) {
            switch change {
            case .remove(let offset, _, _): removed.insert(a.lowerBound + offset)
            case .insert(let offset, _, _): inserted.insert(b.lowerBound + offset)
            }
        }
        var result: [(old: Range<Int>, new: Range<Int>)] = []
        var i = a.lowerBound, j = b.lowerBound
        while i < a.upperBound || j < b.upperBound {
            let (startI, startJ) = (i, j)
            while removed.contains(i) { i += 1 }
            while inserted.contains(j) { j += 1 }
            if i > startI || j > startJ {
                result.append((startI..<i, startJ..<j))
            } else {
                i += 1
                j += 1
            }
        }
        return result
    }

    /// 两边都恰好出现一次的行里，顺序一致的最长一串
    private static func uniqueCommonLines(_ old: [Int], _ a: Range<Int>, _ new: [Int], _ b: Range<Int>) -> [(old: Int, new: Int)] {
        func unique(_ ids: [Int], _ range: Range<Int>) -> [Int: Int] {
            var positions: [Int: Int] = [:]
            for index in range { positions[ids[index]] = positions[ids[index]] == nil ? index : -1 }
            return positions.filter { $0.value >= 0 }
        }
        let inNew = unique(new, b)
        let pairs = unique(old, a).compactMap { id, i in inNew[id].map { (old: i, new: $0) } }.sorted { $0.old < $1.old }
        // 最长递增子序列
        var tails: [Int] = []
        var previous = [Int](repeating: -1, count: pairs.count)
        for (index, pair) in pairs.enumerated() {
            var low = 0, high = tails.count
            while low < high {
                let middle = (low + high) / 2
                if pairs[tails[middle]].new < pair.new { low = middle + 1 } else { high = middle }
            }
            if low > 0 { previous[index] = tails[low - 1] }
            if low == tails.count { tails.append(index) } else { tails[low] = index }
        }
        var result: [(old: Int, new: Int)] = []
        var index = tails.last ?? -1
        while index >= 0 {
            result.append(pairs[index])
            index = previous[index]
        }
        return result.reversed()
    }
}

/// 格式化后光标该去哪儿：没改到的地方跟着平移；落在改动里时，格式化多半只增减空白，
/// 停在同一个非空白字符旁边
public struct ReplacementMapping {
    private let text: NSString
    private let replacements: [TextReplacement]

    /// text 是替换前的文本，replacements 升序、互不重叠
    public init(text: NSString, replacements: [TextReplacement]) {
        self.text = text
        self.replacements = replacements
    }

    public func map(_ location: Int) -> Int {
        // 光标紧挨在一个字符前面时跟着这个字符走（行首新加的缩进留在光标左边）
        let sticksToNext = location < text.length && !Self.isBlank(text.character(at: location))
        var delta = 0
        for replacement in replacements {
            let range = replacement.range
            if location < range.location { break }
            let new = replacement.string as NSString
            if location > NSMaxRange(range) || (location == NSMaxRange(range) && (range.length > 0 || sticksToNext)) {
                delta += new.length - range.length
                continue
            }
            let old = text.substring(with: range) as NSString
            if sticksToNext, let target = offsetFromEnd(location - range.location, in: old, new) { return range.location + delta + target }
            var target = offset(location - range.location, in: old, new)
            if sticksToNext {
                while target < new.length, Self.isBlank(new.character(at: target)) { target += 1 }
            }
            return range.location + delta + target
        }
        return location + delta
    }

    /// 折叠的块在替换后的位置（new 是替换后的全文）；首行或块里的内容没了时为 nil
    public func map(_ fold: FoldRegion, in new: NSString) -> FoldRegion? {
        guard NSMaxRange(fold.range) <= text.length, fold.headerStart <= fold.range.location else { return nil }
        // 换行、空白会被格式化改掉，都用旁边的字来定位
        var header = fold.headerStart
        while header < fold.range.location, Self.isBlank(text.character(at: header)) { header += 1 }
        var last = NSMaxRange(fold.range) - 1
        while last > fold.range.location, Self.isBlank(text.character(at: last)) { last -= 1 }
        guard header < fold.range.location, last > fold.range.location else { return nil }

        var start = 0, contentsEnd = 0
        new.getLineStart(&start, end: nil, contentsEnd: &contentsEnd, for: NSRange(location: min(map(header), new.length), length: 0))
        let old = NSMaxRange(fold.range)
        let end: Int
        if old < text.length, !Self.isBlank(text.character(at: old)) {
            // 括号块：到右括号之前
            end = map(old)
        } else {
            var lineEnd = 0
            new.getLineStart(nil, end: nil, contentsEnd: &lineEnd, for: NSRange(location: min(map(last), new.length), length: 0))
            end = lineEnd
        }
        guard end > contentsEnd, end <= new.length else { return nil }
        return FoldRegion(headerStart: start, range: NSRange(location: contentsEnd, length: end - contentsEnd))
    }

    private static func isBlank(_ unit: unichar) -> Bool { unit == 0x20 || unit == 0x09 || unit == 0x0A }

    private func offset(_ offset: Int, in old: NSString, _ new: NSString) -> Int {
        var i = 0, j = 0
        while i < offset {
            defer { i += 1 }
            if Self.isBlank(old.character(at: i)) { continue }
            while j < new.length, Self.isBlank(new.character(at: j)) { j += 1 }
            guard j < new.length, new.character(at: j) == old.character(at: i) else {
                return snapped(min(offset, new.length), in: new)
            }
            j += 1
        }
        return snapped(j, in: new)
    }

    /// 从 offset 到末尾的非空白字符在 new 的末尾原样出现时，offset 处的字符在 new 里的位置（前面插了新行时也认得出）
    private func offsetFromEnd(_ offset: Int, in old: NSString, _ new: NSString) -> Int? {
        var j = new.length
        for i in stride(from: old.length - 1, through: offset, by: -1) where !Self.isBlank(old.character(at: i)) {
            repeat { j -= 1 } while j >= 0 && Self.isBlank(new.character(at: j))
            guard j >= 0, new.character(at: j) == old.character(at: i) else { return nil }
        }
        return j < new.length ? j : nil
    }

    private func snapped(_ index: Int, in text: NSString) -> Int {
        index > 0 && index < text.length && UTF16.isTrailSurrogate(text.character(at: index)) ? index - 1 : index
    }
}
