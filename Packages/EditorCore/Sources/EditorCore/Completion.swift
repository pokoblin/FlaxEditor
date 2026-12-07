import Foundation

// MARK: - 单词规则

/// 补全用的单词：ASCII 字母、数字、下划线，按语言可多允许几个字符（CSS 的 -、Shell 的 $）。
/// 中文等非 ASCII 字符不算单词字符，不参与补全，避免干扰输入法。
public struct CompletionWordRule: Equatable, Sendable {
    public var extraCharacters: Set<UInt16>

    public init(extraCharacters: String = "") {
        self.extraCharacters = Set(extraCharacters.utf16)
    }

    public static let standard = CompletionWordRule()

    /// 各语言额外允许的单词字符
    public static func rule(for language: String?) -> CompletionWordRule {
        switch language?.lowercased() {
        case "css", "scss", "less", "sass", "html", "xml", "yaml", "makefile", "lisp", "clojure":
            return CompletionWordRule(extraCharacters: "-")
        case "shell", "bash", "zsh", "php", "perl", "powershell":
            return CompletionWordRule(extraCharacters: "$")
        default:
            return .standard
        }
    }

    @inline(__always)
    public func isWordCharacter(_ c: UInt16) -> Bool {
        (c >= 0x61 && c <= 0x7A) || (c >= 0x41 && c <= 0x5A) || (c >= 0x30 && c <= 0x39) || c == 0x5F
            || extraCharacters.contains(c)
    }

    /// 能作单词开头的字符（不以数字开头）
    @inline(__always)
    func isWordStart(_ c: UInt16) -> Bool {
        isWordCharacter(c) && !(c >= 0x30 && c <= 0x39)
    }

    /// location 之前紧挨着的已输入部分（单词前缀）
    public func prefixRange(before location: Int, in text: NSString) -> NSRange {
        var start = location
        while start > 0, isWordCharacter(text.character(at: start - 1)) { start -= 1 }
        // 去掉开头的数字（如 3px 里的 px 不算从 3 开始）
        while start < location, !isWordStart(text.character(at: start)) { start += 1 }
        return NSRange(location: start, length: location - start)
    }

    /// 包含 location 的整个单词（光标前后都算）
    public func wordRange(at location: Int, in text: NSString) -> NSRange {
        let prefix = prefixRange(before: location, in: text)
        var end = location
        while end < text.length, isWordCharacter(text.character(at: end)) { end += 1 }
        return NSRange(location: prefix.location, length: end - prefix.location)
    }

    /// 扫描 range 内的单词（长度 ≥ minLength），回调单词和位置；给了 firstLetter 时只要首字母（不分大小写）相同的
    public func scan(_ text: NSString, in range: NSRange, minLength: Int = 3, firstLetter: UInt16? = nil,
                     _ body: (String, Int) -> Void) {
        guard range.length > 0 else { return }
        var buffer = [UInt16](repeating: 0, count: range.length)
        text.getCharacters(&buffer, range: range)
        var index = 0
        let count = buffer.count
        while index < count {
            let c = buffer[index]
            guard isWordCharacter(c) else { index += 1; continue }
            // 前面紧挨着非 ASCII 字母（如汉字后接英文）照样算新词
            let start = index
            while index < count, isWordCharacter(buffer[index]) { index += 1 }
            var wordStart = start
            while wordStart < index, !isWordStart(buffer[wordStart]) { wordStart += 1 }
            let length = index - wordStart
            if length >= minLength, firstLetter == nil || WordIndex.foldCase(buffer[wordStart]) == firstLetter {
                body(String(utf16CodeUnits: Array(buffer[wordStart..<index]), count: length), range.location + wordStart)
            }
        }
    }
}

// MARK: - 单词索引

/// 一份文本里的单词及出现次数，按小写首字母分桶（筛选时只看首字母相同的）
public struct WordIndex: Sendable {
    public private(set) var counts: [String: Int] = [:]
    private var buckets: [UInt16: [String]] = [:]

    public init() {}

    public init(text: NSString, rule: CompletionWordRule, minLength: Int = 3) {
        var counts: [String: Int] = [:]
        rule.scan(text, in: NSRange(location: 0, length: text.length), minLength: minLength) { word, _ in
            counts[word, default: 0] += 1
        }
        self.counts = counts
        var buckets: [UInt16: [String]] = [:]
        for word in counts.keys {
            buckets[Self.bucketKey(word), default: []].append(word)
        }
        self.buckets = buckets
    }

    public var isEmpty: Bool { counts.isEmpty }

    static func bucketKey(_ word: String) -> UInt16 {
        foldCase(word.utf16.first ?? 0)
    }

    @inline(__always)
    static func foldCase(_ c: UInt16) -> UInt16 {
        c >= 0x41 && c <= 0x5A ? c + 0x20 : c
    }

    /// 首字母（不分大小写）与查询相同的单词
    public func words(startingLike query: String) -> [String] {
        buckets[Self.bucketKey(query)] ?? []
    }
}

// MARK: - 候选与排序

public struct CompletionCandidate: Equatable, Sendable {
    public enum Kind: Int, Sendable, Comparable {
        /// 当前文档里的单词
        case word
        /// 语言关键字、类型、命令等
        case keyword
        /// 其他已打开标签里的单词
        case otherDocument
        /// 代码片段（选中后按片段展开）
        case snippet

        public static func < (lhs: Kind, rhs: Kind) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public var text: String
    public var kind: Kind
    /// 说明（片段名、关键字种类等）
    public var detail: String?
    /// 离光标的距离（字符数），越近越优先；未知为 nil
    public var distance: Int?

    public init(text: String, kind: Kind, detail: String? = nil, distance: Int? = nil) {
        self.text = text
        self.kind = kind
        self.detail = detail
        self.distance = distance
    }
}

public struct CompletionMatch: Equatable, Sendable {
    public var candidate: CompletionCandidate
    public var score: Int
    /// 命中字符在候选文本中的位置（按 Character 计）
    public var matchedIndices: [Int]
}

/// 用过的补全：次数和先后，用来给排序加权
public struct CompletionUsage: Sendable {
    private var entries: [String: (count: Int, tick: Int)] = [:]
    private var tick = 0

    public init() {}

    public mutating func record(_ text: String) {
        tick += 1
        let count = (entries[text]?.count ?? 0) + 1
        entries[text] = (count, tick)
    }

    /// 加分：用得越多、越近越高（最多约 400）
    public func boost(for text: String) -> Int {
        guard let entry = entries[text] else { return 0 }
        let recency = max(0, 200 - (tick - entry.tick) * 10)
        return min(entry.count, 10) * 20 + recency
    }
}

public enum CompletionRanker {
    /// 合并多来源的候选：同一文本只留优先级最高的来源（片段与单词各自保留），距离取最近
    public static func merge(_ groups: [[CompletionCandidate]]) -> [CompletionCandidate] {
        var result: [CompletionCandidate] = []
        var positions: [String: Int] = [:]
        for candidate in groups.joined() {
            let key = candidate.kind == .snippet ? "\u{1}" + candidate.text : candidate.text
            if let index = positions[key] {
                var existing = result[index]
                if candidate.kind < existing.kind {
                    existing.kind = candidate.kind
                    existing.detail = candidate.detail ?? existing.detail
                }
                if let distance = candidate.distance {
                    existing.distance = min(existing.distance ?? .max, distance)
                }
                result[index] = existing
            } else {
                positions[key] = result.count
                result.append(candidate)
            }
        }
        return result
    }

    /// 粗筛：首字母相同、且查询的字符（不分大小写）按顺序都出现在 word 里。排序前先用它挡掉大部分候选，
    /// 查询变长时结果只会变少，所以按短查询筛过的候选可以留给后续输入继续用
    public static func couldMatch(_ query: String, _ word: String) -> Bool {
        couldMatch(folded(query), word)
    }

    static func folded(_ query: String) -> [UInt16] { query.utf16.map(WordIndex.foldCase) }

    static func couldMatch(_ query: [UInt16], _ word: String) -> Bool {
        guard let first = query.first else { return true }
        var iterator = word.utf16.makeIterator()
        guard let head = iterator.next(), WordIndex.foldCase(head) == first else { return false }
        var index = 1
        while index < query.count {
            guard let c = iterator.next() else { return false }
            if WordIndex.foldCase(c) == query[index] { index += 1 }
        }
        return true
    }

    /// 不分大小写的前缀（只折叠 ASCII 字母）
    static func hasFoldedPrefix(_ word: String, _ query: [UInt16]) -> Bool {
        var iterator = word.utf16.makeIterator()
        for q in query {
            guard let c = iterator.next(), WordIndex.foldCase(c) == q else { return false }
        }
        return true
    }

    /// 前缀匹配优先（区分大小写的更前），其次按词首的模糊匹配；再按使用记录、来源、距光标远近加权。
    /// 与已输入完全相同的单词不出现（片段除外）。
    public static func rank(query: String, candidates: [CompletionCandidate], usage: CompletionUsage = CompletionUsage(),
                            limit: Int = 50) -> [CompletionMatch] {
        guard !query.isEmpty else { return [] }
        let queryChars = Array(query)
        let foldedQuery = folded(query)
        var matches: [CompletionMatch] = []
        for candidate in candidates {
            let text = candidate.text
            guard couldMatch(foldedQuery, text) else { continue }
            if text == query, candidate.kind != .snippet { continue }
            var score: Int
            var indices: [Int]
            if text.utf16.starts(with: query.utf16) {
                score = 3000
                indices = Array(0..<queryChars.count)
            } else if hasFoldedPrefix(text, foldedQuery) {
                score = 2000
                indices = Array(0..<queryChars.count)
            } else if let fuzzy = FuzzyMatch.match(queryChars, in: Array(text)), fuzzy.indices.first == 0 {
                // 模糊匹配要求首字母相同，避免输入一个词时冒出一堆不相干的词
                score = 1000 + fuzzy.score * 10
                indices = fuzzy.indices
            } else {
                continue
            }
            score += usage.boost(for: text)
            switch candidate.kind {
            case .word: score += 60
            case .keyword: score += 60
            case .otherDocument: score += 20
            case .snippet: score += 30
            }
            if let distance = candidate.distance {
                // 离光标越近越优先：2000 字符内最多加 150
                score += max(0, 150 - distance / 14)
            }
            // 短的略优先
            score -= min(text.count, 40)
            matches.append(CompletionMatch(candidate: candidate, score: score, matchedIndices: indices))
        }
        matches.sort { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.candidate.text < rhs.candidate.text
        }
        return Array(matches.prefix(limit))
    }

    /// 光标附近窗口里的单词，按离光标的距离去重（同一词取最近一次）；跳过光标所在的那个词。
    /// 给了 startingLike 时只收首字母（不分大小写）与它相同的词
    public static func nearbyWords(in text: NSString, around location: Int, window: Int, rule: CompletionWordRule,
                                   minLength: Int = 3, startingLike query: String? = nil) -> [CompletionCandidate] {
        let start = max(0, location - window)
        let end = min(text.length, location + window)
        let current = rule.wordRange(at: location, in: text)
        var best: [String: Int] = [:]
        let firstLetter = query.map(WordIndex.bucketKey)
        rule.scan(text, in: NSRange(location: start, length: end - start), minLength: minLength,
                  firstLetter: firstLetter) { word, position in
            guard position != current.location else { return }
            let distance = abs(position - location)
            if distance < best[word] ?? .max { best[word] = distance }
        }
        return best.map { CompletionCandidate(text: $0.key, kind: .word, distance: $0.value) }
    }
}

// MARK: - 应用

public enum CompletionEdit {
    /// 在每个光标处把已输入的单词前缀换成 text（多光标同时补全）；有选中文本的选区直接替换选中内容
    public static func apply(_ text: String, in string: NSString, at selections: [TextSelection],
                             rule: CompletionWordRule) -> MultiCursor.Edit {
        let ranges = selections.map { selection -> NSRange in
            guard selection.isEmpty else { return selection.range }
            return rule.prefixRange(before: selection.head, in: string)
        }
        return MultiCursor.makeEdit(ranges: ranges, strings: Array(repeating: text, count: ranges.count))
    }
}
