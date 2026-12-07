import XCTest
@testable import EditorCore

final class CompletionTests: XCTestCase {
    let rule = CompletionWordRule.standard

    func testWordCharactersAndPrefix() {
        let text = "let fooBar = 中文abc_1 + 3px" as NSString
        XCTAssertEqual(rule.prefixRange(before: 10, in: text), NSRange(location: 4, length: 6), "fooBar")
        XCTAssertEqual(rule.prefixRange(before: 7, in: text), NSRange(location: 4, length: 3))
        let abc = text.range(of: "abc_1")
        XCTAssertEqual(rule.prefixRange(before: NSMaxRange(abc), in: text), abc, "汉字不算单词字符")
        let px = text.range(of: "3px")
        XCTAssertEqual(rule.prefixRange(before: NSMaxRange(px), in: text), NSRange(location: px.location + 1, length: 2), "不以数字开头")
        XCTAssertEqual(rule.wordRange(at: 6, in: text), NSRange(location: 4, length: 6))
        let css = CompletionWordRule.rule(for: "CSS")
        let style = "margin-top: 1px" as NSString
        XCTAssertEqual(css.prefixRange(before: 10, in: style).length, 10)
        XCTAssertEqual(CompletionWordRule.rule(for: "Shell").prefixRange(before: 5, in: "$HOME" as NSString).length, 5)
    }

    func testScanAndIndex() {
        let text = "alpha beta alpha 中文gamma ab x1y2 9zeta" as NSString
        var words: [String] = []
        rule.scan(text, in: NSRange(location: 0, length: text.length)) { word, _ in words.append(word) }
        XCTAssertEqual(words, ["alpha", "beta", "alpha", "gamma", "x1y2", "zeta"])
        let index = WordIndex(text: text, rule: rule)
        XCTAssertEqual(index.counts["alpha"], 2)
        XCTAssertNil(index.counts["ab"], "太短的不收")
        XCTAssertEqual(Set(index.words(startingLike: "A")), ["alpha"])
        XCTAssertEqual(Set(index.words(startingLike: "g")), ["gamma"])
    }

    func testNearbyWordsSkipCurrentWordAndKeepNearest() {
        let text = "counter = 1\ncount\ncountdown = counter" as NSString
        let caret = text.range(of: "count\n").location + 5
        let words = CompletionRanker.nearbyWords(in: text, around: caret, window: 1000, rule: rule)
        let map = Dictionary(uniqueKeysWithValues: words.map { ($0.text, $0.distance!) })
        XCTAssertNil(map["count"], "光标所在的词不算")
        XCTAssertEqual(map["counter"], text.range(of: "counter", options: .backwards).location - caret, "取最近的一次")
        XCTAssertNotNil(map["countdown"])

        let filtered = CompletionRanker.nearbyWords(in: "Counter value cache Zeta " as NSString, around: 25, window: 100,
                                                    rule: rule, startingLike: "c")
        XCTAssertEqual(Set(filtered.map(\.text)), ["Counter", "cache"], "只收首字母相同的（不分大小写）")
    }

    func testMergeKeepsHighestPrioritySource() {
        let merged = CompletionRanker.merge([
            [CompletionCandidate(text: "return", kind: .word, distance: 50)],
            [CompletionCandidate(text: "return", kind: .keyword, detail: "keyword"), CompletionCandidate(text: "repeat", kind: .keyword)],
            [CompletionCandidate(text: "return", kind: .otherDocument)],
            [CompletionCandidate(text: "return", kind: .snippet, detail: "return value")],
        ])
        XCTAssertEqual(merged.map(\.text), ["return", "repeat", "return"])
        XCTAssertEqual(merged[0].kind, .word)
        XCTAssertEqual(merged[0].distance, 50)
        XCTAssertEqual(merged[2].kind, .snippet, "片段和单词分开保留")
    }

    func testRanking() {
        let candidates = [
            CompletionCandidate(text: "foreground", kind: .word, distance: 5000),
            CompletionCandidate(text: "format", kind: .word, distance: 10),
            CompletionCandidate(text: "Format", kind: .keyword),
            CompletionCandidate(text: "fileOrderRange", kind: .word, distance: 20),
            CompletionCandidate(text: "for", kind: .keyword),
            CompletionCandidate(text: "fo", kind: .word),
            CompletionCandidate(text: "info", kind: .word),
        ]
        let ranked = CompletionRanker.rank(query: "fo", candidates: candidates).map(\.candidate.text)
        XCTAssertEqual(Array(ranked.prefix(3)), ["format", "for", "foreground"], "区分大小写的前缀优先，离光标近的、短的靠前")
        XCTAssertTrue(ranked.contains("Format"))
        XCTAssertFalse(ranked.contains("fo"), "与已输入相同的不出现")
        XCTAssertFalse(ranked.contains("info"), "模糊匹配也要首字母相同")
        XCTAssertEqual(ranked.last, "fileOrderRange", "模糊匹配排在前缀匹配之后")
        let match = CompletionRanker.rank(query: "fOR", candidates: candidates).first { $0.candidate.text == "fileOrderRange" }
        XCTAssertEqual(match?.matchedIndices, [0, 4, 5])
    }

    func testUsageBoost() {
        let candidates = [CompletionCandidate(text: "alpha", kind: .word), CompletionCandidate(text: "alphabet", kind: .word)]
        XCTAssertEqual(CompletionRanker.rank(query: "al", candidates: candidates).first?.candidate.text, "alpha")
        var usage = CompletionUsage()
        usage.record("alphabet")
        XCTAssertEqual(CompletionRanker.rank(query: "al", candidates: candidates, usage: usage).first?.candidate.text, "alphabet")
    }

    func testApplyAtMultipleCursors() {
        let text = "fo\nx fo\nf" as NSString
        let selections = [TextSelection(caret: 2), TextSelection(caret: 7), TextSelection(caret: 9)]
        let edit = CompletionEdit.apply("format", in: text, at: selections, rule: rule)
        var result = text as String
        for replacement in edit.replacements.reversed() {
            result = (result as NSString).replacingCharacters(in: replacement.range, with: replacement.string)
        }
        XCTAssertEqual(result, "format\nx format\nformat")
        XCTAssertEqual(edit.selections.map(\.head), [6, 15, 22])
    }

    func testSyntaxVocabulary() throws {
        let swift = try XCTUnwrap(SyntaxDefinitions.named("Swift"))
        XCTAssertEqual(swift.vocabulary["guard"], .keyword)
        XCTAssertEqual(swift.vocabulary["true"], .value)
        XCTAssertNil(swift.vocabulary["//"])
    }

    func testCouldMatch() {
        XCTAssertTrue(CompletionRanker.couldMatch("fOR", "fileOrderRange"))
        XCTAssertTrue(CompletionRanker.couldMatch("Co", "count"))
        XCTAssertFalse(CompletionRanker.couldMatch("ou", "count"), "首字母要相同")
        XCTAssertFalse(CompletionRanker.couldMatch("cz", "count"))
        XCTAssertFalse(CompletionRanker.couldMatch("counter", "count"))
    }
}
