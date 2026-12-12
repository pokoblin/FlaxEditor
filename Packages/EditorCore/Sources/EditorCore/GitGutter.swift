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

    static func normalized(_ text: String) -> String {
        // "\r\n" 是一个字素，按 UTF-16 判断
        guard text.utf16.contains(0x0D) else { return text }
        return text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }
}

// MARK: - 改动块：查看差异、跳转、还原

/// 一处连续的改动：当前文本里的几行（纯删除时为空区间，位置是删除点之后的那一行）和上次提交里对应的几行
public struct GitHunk: Equatable, Sendable {
    public enum Kind: Sendable { case added, modified, deleted }

    public var currentLines: Range<Int>
    public var baseLines: Range<Int>

    public init(currentLines: Range<Int>, baseLines: Range<Int>) {
        self.currentLines = currentLines
        self.baseLines = baseLines
    }

    public var kind: Kind {
        if baseLines.isEmpty { return .added }
        if currentLines.isEmpty { return .deleted }
        return .modified
    }

    /// 光标或点击落在 line 行时是不是这一处：改动的行本身；纯删除时删除点前后两行都算
    public func touches(line: Int) -> Bool {
        if currentLines.isEmpty { return line == currentLines.lowerBound || line == currentLines.lowerBound - 1 }
        return currentLines.contains(line)
    }
}

extension GitGutter {
    /// 逐行比较，按块列出改动（按位置升序）
    public static func hunks(base: String, current: String) -> [GitHunk] {
        let old = LineDiff.lines(normalized(base)), new = LineDiff.lines(normalized(current))
        let rows = LineDiff.rows(old: old, new: new)
        var result: [GitHunk] = []
        // 每行之前已经走过的两边行数
        var leftBefore = [Int](repeating: 0, count: rows.count + 1)
        var rightBefore = [Int](repeating: 0, count: rows.count + 1)
        for (index, row) in rows.enumerated() {
            leftBefore[index + 1] = leftBefore[index] + (row.left == nil ? 0 : 1)
            rightBefore[index + 1] = rightBefore[index] + (row.right == nil ? 0 : 1)
        }
        for block in LineDiff.hunks(rows) {
            result.append(GitHunk(currentLines: rightBefore[block.lowerBound]..<rightBefore[block.upperBound],
                                  baseLines: leftBefore[block.lowerBound]..<leftBefore[block.upperBound]))
        }
        return result
    }

    /// 上次提交里这一处的原文（各行以换行结尾的形式连起来，末尾不带换行）
    public static func baseText(of hunk: GitHunk, base: String) -> String {
        let old = LineDiff.lines(normalized(base))
        return old[hunk.baseLines].joined(separator: "\n")
    }

    /// 当前文本里这一处的内容
    public static func currentText(of hunk: GitHunk, current: String) -> String {
        let new = LineDiff.lines(normalized(current))
        return new[hunk.currentLines].joined(separator: "\n")
    }

    /// 把 current 里的这一处换回上次提交的原文，返回要替换的范围（UTF-16，相对 current）和替换成的文字。
    /// current 的换行应为 LF（编辑器内部就是）。只改真正不同的那一段，撤销和光标位置都更自然。
    public static func revert(_ hunk: GitHunk, base: String, current: String) -> (range: NSRange, replacement: String) {
        let old = LineDiff.lines(normalized(base)), new = LineDiff.lines(normalized(current))
        let baseEndsWithNewline = normalized(base).hasSuffix("\n")
        let currentEndsWithNewline = current.hasSuffix("\n")
        let lines = new[..<hunk.currentLines.lowerBound] + old[hunk.baseLines] + new[hunk.currentLines.upperBound...]
        // 改动一直到两边末尾时，末尾换行跟原文
        let reachesEnd = hunk.currentLines.upperBound == new.count && hunk.baseLines.upperBound == old.count
        let endsWithNewline = reachesEnd ? baseEndsWithNewline : currentEndsWithNewline
        var reverted = lines.joined(separator: "\n")
        if endsWithNewline, !lines.isEmpty { reverted += "\n" }
        return minimalEdit(from: current, to: reverted)
    }

    /// 整个文件还原到上次提交
    public static func revertAll(base: String, current: String) -> (range: NSRange, replacement: String) {
        minimalEdit(from: current, to: normalized(base))
    }

    /// 去掉共同前后缀，得到把 from 变成 to 的一次替换（UTF-16）
    static func minimalEdit(from: String, to: String) -> (range: NSRange, replacement: String) {
        let a = Array(from.utf16), b = Array(to.utf16)
        var prefix = 0
        while prefix < a.count, prefix < b.count, a[prefix] == b[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < a.count - prefix, suffix < b.count - prefix, a[a.count - 1 - suffix] == b[b.count - 1 - suffix] { suffix += 1 }
        // 不切开代理对
        while prefix > 0, prefix < a.count, UTF16.isTrailSurrogate(a[prefix]) { prefix -= 1 }
        while suffix > 0, UTF16.isTrailSurrogate(a[a.count - suffix]) { suffix -= 1 }
        let replacement = String(utf16CodeUnits: Array(b[prefix..<(b.count - suffix)]), count: b.count - suffix - prefix)
        return (NSRange(location: prefix, length: a.count - suffix - prefix), replacement)
    }
}

// MARK: - 工作区状态（文件树上色）

public enum GitFileStatus: Equatable, Sendable {
    case modified, added, untracked, conflicted

    /// 目录汇总子项时谁优先
    var weight: Int {
        switch self {
        case .conflicted: return 3
        case .modified: return 2
        case .added: return 1
        case .untracked: return 0
        }
    }
}

public enum GitStatusParser {
    /// 解析 `git status --porcelain=v1 -z` 的输出：仓库内的相对路径 → 状态（已删除的文件不列）。
    public static func parse(_ output: String) -> [String: GitFileStatus] {
        var result: [String: GitFileStatus] = [:]
        var entries = output.split(separator: "\0", omittingEmptySubsequences: true).makeIterator()
        while let entry = entries.next() {
            guard entry.count > 3 else { continue }
            let x = entry[entry.startIndex], y = entry[entry.index(after: entry.startIndex)]
            let path = String(entry.dropFirst(3))
            // 改名、复制：后面跟着原路径，跳过
            if x == "R" || x == "C" { _ = entries.next() }
            let status: GitFileStatus?
            switch (x, y) {
            case ("?", "?"): status = .untracked
            case ("!", "!"): status = nil
            case ("U", _), (_, "U"), ("A", "A"), ("D", "D"): status = .conflicted
            case (_, "D"), ("D", _): status = nil
            case ("A", _): status = y == "M" ? .modified : .added
            default: status = .modified
            }
            if let status { result[path] = status }
        }
        return result
    }

    /// 各级目录的汇总状态（键为目录的相对路径，不含末尾 /；仓库根为空串不算）
    public static func directories(of files: [String: GitFileStatus]) -> [String: GitFileStatus] {
        var result: [String: GitFileStatus] = [:]
        for (path, status) in files {
            var directory = (path as NSString).deletingLastPathComponent
            // 未跟踪的整个目录会列成 "dir/"
            if path.hasSuffix("/") { directory = String(path.dropLast()) }
            while !directory.isEmpty {
                if let existing = result[directory], existing.weight >= status.weight { break }
                result[directory] = status
                directory = (directory as NSString).deletingLastPathComponent
            }
        }
        return result
    }
}
