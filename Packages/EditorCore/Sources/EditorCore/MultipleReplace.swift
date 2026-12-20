import Foundation

/// 多重替换的一条规则
public struct ReplaceRule: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var find: String
    public var replace: String
    public var usesRegex: Bool
    public var ignoresCase: Bool
    public var wholeWord: Bool
    public var comment: String

    public init(isEnabled: Bool = true, find: String = "", replace: String = "", usesRegex: Bool = false,
                ignoresCase: Bool = false, wholeWord: Bool = false, comment: String = "") {
        self.isEnabled = isEnabled
        self.find = find
        self.replace = replace
        self.usesRegex = usesRegex
        self.ignoresCase = ignoresCase
        self.wholeWord = wholeWord
        self.comment = comment
    }

    public var options: FindOptions {
        FindOptions(usesRegex: usesRegex, ignoresCase: ignoresCase, wholeWord: wholeWord)
    }

    // 字段缺省时用默认值，便于手写或旧版文件
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        find = try c.decodeIfPresent(String.self, forKey: .find) ?? ""
        replace = try c.decodeIfPresent(String.self, forKey: .replace) ?? ""
        usesRegex = try c.decodeIfPresent(Bool.self, forKey: .usesRegex) ?? false
        ignoresCase = try c.decodeIfPresent(Bool.self, forKey: .ignoresCase) ?? false
        wholeWord = try c.decodeIfPresent(Bool.self, forKey: .wholeWord) ?? false
        comment = try c.decodeIfPresent(String.self, forKey: .comment) ?? ""
    }

    private enum CodingKeys: String, CodingKey {
        case isEnabled = "enabled", find, replace, usesRegex = "regex", ignoresCase, wholeWord, comment
    }
}

/// 一组规则（存成一个 JSON 文件）
public struct ReplaceRuleSet: Codable, Equatable, Sendable {
    public var rules: [ReplaceRule]

    public init(rules: [ReplaceRule] = []) {
        self.rules = rules
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    public static func decode(_ data: Data) throws -> ReplaceRuleSet {
        try JSONDecoder().decode(ReplaceRuleSet.self, from: data)
    }
}

/// 多重替换：按规则顺序依次执行，后一条规则作用于前一条替换后的文本
public enum MultipleReplace {
    public struct Outcome: Equatable {
        /// 每条规则的命中数（未启用、查找为空或出错时为 nil）
        public var counts: [Int?]
        /// 正则出错的规则：下标 → 错误说明
        public var errors: [Int: String]
        /// 整组替换的结果（没有任何改动时为 nil）
        public var result: EditingResult?
    }

    /// 编译规则；出错的记进 errors
    static func compile(_ rules: [ReplaceRule]) -> (regexes: [NSRegularExpression?], errors: [Int: String]) {
        var regexes: [NSRegularExpression?] = []
        var errors: [Int: String] = [:]
        for (index, rule) in rules.enumerated() {
            guard rule.isEnabled, !rule.find.isEmpty else { regexes.append(nil); continue }
            do {
                regexes.append(try TextSearch.regex(pattern: rule.find, options: rule.options))
            } catch {
                regexes.append(nil)
                errors[index] = (error as NSError).localizedDescription
            }
        }
        return (regexes, errors)
    }

    /// 范围：有选区时为各选区，否则全文
    static func scopes(in text: NSString, selectedRanges: [NSRange], inSelection: Bool) -> [NSRange] {
        let selected = selectedRanges.filter { $0.length > 0 }
        if inSelection, !selected.isEmpty {
            return LineProcessing.merged(selected).map { NSIntersectionRange($0, NSRange(location: 0, length: text.length)) }
        }
        return [NSRange(location: 0, length: text.length)]
    }

    /// 高亮预览：每条规则单独在当前文本里的匹配（不依次替换）
    public static func matches(in string: String, rules: [ReplaceRule], selectedRanges: [NSRange] = [],
                               inSelection: Bool = false) -> (ranges: [[NSRange]], errors: [Int: String]) {
        let text = string as NSString
        let (regexes, errors) = compile(rules)
        let scopes = scopes(in: text, selectedRanges: selectedRanges, inSelection: inSelection)
        let ranges = regexes.map { regex -> [NSRange] in
            guard let regex else { return [] }
            return scopes.flatMap { scope in
                regex.matches(in: string, range: scope).map(\.range).filter { $0.length > 0 }
            }
        }
        return (ranges, errors)
    }

    /// 全部替换：每个范围内按规则顺序依次替换，合成一次编辑
    public static func replaceAll(in string: String, rules: [ReplaceRule], selectedRanges: [NSRange] = [],
                                  inSelection: Bool = false) -> Outcome {
        let text = string as NSString
        let (regexes, errors) = compile(rules)
        var counts: [Int?] = regexes.map { $0 == nil ? nil : 0 }
        let scopes = scopes(in: text, selectedRanges: selectedRanges, inSelection: inSelection)

        var replacements: [Replacement] = []
        var selections: [NSRange] = []
        var delta = 0
        for scope in scopes {
            var segment = text.substring(with: scope)
            for (index, regex) in regexes.enumerated() {
                guard let regex else { continue }
                let (replaced, count) = replace(segment, regex: regex, rule: rules[index])
                counts[index]! += count
                segment = replaced
            }
            let original = text.substring(with: scope)
            let newLength = (segment as NSString).length
            selections.append(NSRange(location: scope.location + delta, length: newLength))
            if segment != original {
                replacements.append(minimalReplacement(of: original, with: segment, at: scope.location))
            }
            delta += newLength - scope.length
        }

        var result: EditingResult?
        if !replacements.isEmpty {
            let wholeText = !(inSelection && selectedRanges.contains { $0.length > 0 })
            if wholeText {
                let length = text.length + delta
                selections = (selectedRanges.isEmpty ? [NSRange(location: 0, length: 0)] : selectedRanges)
                    .map { NSRange(location: min($0.location, length), length: 0) }
            }
            result = EditingResult(replacements: replacements, selectedRanges: selections)
        }
        return Outcome(counts: counts, errors: errors, result: result)
    }

    /// 单条规则替换，返回结果和命中数。零宽匹配（^、$、\b 等）是在该处插入；插入内容为空的不算
    static func replace(_ string: String, regex: NSRegularExpression, rule: ReplaceRule) -> (String, Int) {
        let template = TextSearch.template(for: rule.replace, options: rule.options).bound(to: regex)
        let matches = regex.matches(in: string, range: NSRange(location: 0, length: (string as NSString).length))
        guard !matches.isEmpty else { return (string, 0) }
        let result = NSMutableString(string: string)
        var count = 0
        for match in matches.reversed() {
            let replacement = template.expand(match, in: string as NSString)
            if match.range.length == 0, replacement.isEmpty { continue }
            result.replaceCharacters(in: match.range, with: replacement)
            count += 1
        }
        return (result as String, count)
    }

    /// 只替换首尾不同的部分，减少对折叠、标记等的影响
    static func minimalReplacement(of original: String, with new: String, at location: Int) -> Replacement {
        let a = original as NSString, b = new as NSString
        var prefix = 0
        let limit = min(a.length, b.length)
        while prefix < limit, a.character(at: prefix) == b.character(at: prefix) { prefix += 1 }
        // 不拆开代理对
        if prefix > 0, prefix < a.length, UTF16.isTrailSurrogate(a.character(at: prefix)) { prefix -= 1 }
        var suffix = 0
        while suffix < limit - prefix, a.character(at: a.length - 1 - suffix) == b.character(at: b.length - 1 - suffix) { suffix += 1 }
        if suffix > 0, a.length - suffix > 0, UTF16.isLeadSurrogate(a.character(at: a.length - suffix - 1)) { suffix -= 1 }
        return Replacement(range: NSRange(location: location + prefix, length: a.length - prefix - suffix),
                           string: b.substring(with: NSRange(location: prefix, length: b.length - prefix - suffix)))
    }
}
