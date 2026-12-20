import XCTest
@testable import EditorCore

final class MultipleReplaceTests: XCTestCase {
    private func run(_ text: String, _ rules: [ReplaceRule], selection: [NSRange] = [], inSelection: Bool = false) -> (String, MultipleReplace.Outcome) {
        let outcome = MultipleReplace.replaceAll(in: text, rules: rules, selectedRanges: selection, inSelection: inSelection)
        return (outcome.result?.applied(to: text) ?? text, outcome)
    }

    func testRulesRunInOrderOnPreviousResult() {
        let rules = [ReplaceRule(find: "a", replace: "b"), ReplaceRule(find: "b", replace: "c")]
        let (text, outcome) = run("ab", rules)
        XCTAssertEqual(text, "cc")
        XCTAssertEqual(outcome.counts, [1, 2])
        // 顺序反过来结果不同
        XCTAssertEqual(run("ab", rules.reversed()).0, "bc")
    }

    func testDisabledAndEmptyRulesAreSkipped() {
        let rules = [ReplaceRule(isEnabled: false, find: "a", replace: "x"), ReplaceRule(find: "", replace: "y"), ReplaceRule(find: "b", replace: "z")]
        let (text, outcome) = run("ab", rules)
        XCTAssertEqual(text, "az")
        XCTAssertEqual(outcome.counts, [nil, nil, 1])
    }

    func testEmptyMatchesInsert() {
        let (text, outcome) = run("abc", [ReplaceRule(find: "x*", replace: "-", usesRegex: true)])
        XCTAssertEqual(text, "-a-b-c-")
        XCTAssertEqual(outcome.counts, [4])
    }

    func testLineStartInsertsPrefix() {
        let (text, outcome) = run("a\nb", [ReplaceRule(find: "^", replace: "> ", usesRegex: true)])
        XCTAssertEqual(text, "> a\n> b")
        XCTAssertEqual(outcome.counts, [2])
    }

    func testEmptyMatchWithEmptyReplacementIsNoChange() {
        let (text, outcome) = run("abc", [ReplaceRule(find: "x*", replace: "", usesRegex: true)])
        XCTAssertEqual(text, "abc")
        XCTAssertEqual(outcome.counts, [0])
        XCTAssertNil(outcome.result)
    }

    func testCaptureGroupsAndEscapes() {
        let rule = ReplaceRule(find: #"(\w+)=(\d+)"#, replace: #"$2\t$1"#, usesRegex: true)
        XCTAssertEqual(run("a=1 b=22", [rule]).0, "1\ta 22\tb")
    }

    func testLiteralRuleEscapesTemplate() {
        XCTAssertEqual(run("x", [ReplaceRule(find: "x", replace: "$1\\n")]).0, "$1\\n")
    }

    func testOptions() {
        XCTAssertEqual(run("Cat cat", [ReplaceRule(find: "cat", replace: "dog", ignoresCase: true)]).0, "dog dog")
        XCTAssertEqual(run("Cat cat", [ReplaceRule(find: "cat", replace: "dog")]).0, "Cat dog")
        XCTAssertEqual(run("cat cats", [ReplaceRule(find: "cat", replace: "dog", wholeWord: true)]).0, "dog cats")
    }

    func testOnlyInSelection() {
        let text = "aaa|aaa|aaa"
        let (result, outcome) = run(text, [ReplaceRule(find: "a", replace: "b")], selection: [NSRange(location: 4, length: 3)], inSelection: true)
        XCTAssertEqual(result, "aaa|bbb|aaa")
        XCTAssertEqual(outcome.counts, [3])
        XCTAssertEqual(outcome.result?.selectedRanges, [NSRange(location: 4, length: 3)])
        // 没有选区时作用于全文
        XCTAssertEqual(run(text, [ReplaceRule(find: "a", replace: "b")], inSelection: true).0, "bbb|bbb|bbb")
    }

    func testMultipleSelectionsKeepOffsets() {
        let text = "ab ab ab"
        let (result, outcome) = run(text, [ReplaceRule(find: "a", replace: "xyz")],
                                    selection: [NSRange(location: 0, length: 2), NSRange(location: 6, length: 2)], inSelection: true)
        XCTAssertEqual(result, "xyzb ab xyzb")
        XCTAssertEqual(outcome.result?.selectedRanges, [NSRange(location: 0, length: 4), NSRange(location: 8, length: 4)])
    }

    func testRegexErrorIsReportedPerRule() {
        let rules = [ReplaceRule(find: "(", replace: "", usesRegex: true), ReplaceRule(find: "a", replace: "b")]
        let (text, outcome) = run("a", rules)
        XCTAssertEqual(text, "b")
        XCTAssertNotNil(outcome.errors[0])
        XCTAssertNil(outcome.errors[1])
    }

    func testMinimalReplacementKeepsCommonEnds() {
        let replacement = MultipleReplace.minimalReplacement(of: "hello world", with: "hello there world", at: 10)
        XCTAssertEqual(replacement, Replacement(range: NSRange(location: 16, length: 0), string: "there "))
        // 不拆开 emoji 的代理对
        let emoji = MultipleReplace.minimalReplacement(of: "😀", with: "😃", at: 0)
        XCTAssertEqual(emoji.range, NSRange(location: 0, length: 2))
    }

    func testMatchesPreviewEachRuleIndependently() {
        let rules = [ReplaceRule(find: "a", replace: "b"), ReplaceRule(find: "b", replace: "c")]
        let (ranges, _) = MultipleReplace.matches(in: "ab", rules: rules)
        XCTAssertEqual(ranges.map(\.count), [1, 1])
    }

    func testRuleSetRoundTripAndLenientDecoding() throws {
        let set = ReplaceRuleSet(rules: [ReplaceRule(find: "a", replace: "b", usesRegex: true, comment: "注释")])
        XCTAssertEqual(try ReplaceRuleSet.decode(try set.encoded()), set)
        let partial = try ReplaceRuleSet.decode(Data(#"{"rules":[{"find":"x"}]}"#.utf8))
        XCTAssertEqual(partial.rules, [ReplaceRule(find: "x")])
    }

    func testSettingsArchiveAcceptsRuleSets() {
        XCTAssertTrue(SettingsArchive.isAllowedFilePath("MultipleReplace/Cleanup.json"))
    }
}

final class TextTransformTests: XCTestCase {
    private func t(_ s: String, _ kind: TextTransform) throws -> String { try TextTransforms.transform(s, kind) }

    func testWidthConversion() throws {
        XCTAssertEqual(try t("Ab1 !", .toFullwidth), "Ａｂ１　！")
        XCTAssertEqual(try t("Ａｂ１　！カ", .toHalfwidth), "Ab1 !カ")
        XCTAssertEqual(try t("Ab1 !", .toFullwidthAlphanumerics), "Ａｂ１ !")
        XCTAssertEqual(try t("Ａｂ１　！", .toHalfwidthAlphanumerics), "Ab1　！")
    }

    func testNormalization() throws {
        let decomposed = "e\u{301}"
        XCTAssertEqual(try t(decomposed, .nfc), "é")
        XCTAssertEqual(try t("é", .nfd).unicodeScalars.count, 2)
        XCTAssertEqual(try t("ｶﾞ①", .nfkc), "ガ1")
        XCTAssertEqual(try t("ガ", .nfkd).unicodeScalars.count, 2)
        XCTAssertEqual(try t("ＡＢＣ\u{AD}ß", .nfkcCasefold), "abcss")
    }

    func testHTMLEntities() throws {
        XCTAssertEqual(try t("<a href=\"x\">Tom & 'Jerry'</a>", .htmlEncode), "&lt;a href=&quot;x&quot;&gt;Tom &amp; &#39;Jerry&#39;&lt;/a&gt;")
        XCTAssertEqual(try t("&lt;b&gt; &amp;amp; &#20013;&#x6587; &copy; &bogus; & x", .htmlDecode), "<b> &amp; 中文 © &bogus; & x")
    }

    func testJSONStringEscaping() throws {
        XCTAssertEqual(try t("say \"hi\"\n\ttab\\ 中\u{1}", .jsonEscape), #"say \"hi\"\n\ttab\\ 中\u0001"#)
        XCTAssertEqual(try t(#"say \"hi\"\n\ttab\\ \u4e2d\ud83d\ude00\/"#, .jsonUnescape), "say \"hi\"\n\ttab\\ 中😀/")
        XCTAssertThrowsError(try t(#"bad \x"#, .jsonUnescape)) { XCTAssertEqual(($0 as? TextTransformError)?.offset, 4) }
        XCTAssertThrowsError(try t(#"\u12"#, .jsonUnescape))
    }

    func testFormatXML() throws {
        let xml = #"<?xml version="1.0"?><root a="1>2"><!-- c --><item id="1">text</item><empty/><list><x>1</x> <y><![CDATA[<z>]]></y></list><e></e></root>"#
        let pretty = try TextTransforms.formatXML(xml, indent: "  ")
        XCTAssertEqual(pretty, """
        <?xml version="1.0"?>
        <root a="1>2">
          <!-- c -->
          <item id="1">text</item>
          <empty/>
          <list>
            <x>1</x>
            <y>
              <![CDATA[<z>]]>
            </y>
          </list>
          <e></e>
        </root>
        """)
        XCTAssertEqual(try TextTransforms.formatXML(pretty, indent: nil), xml.replacingOccurrences(of: "</x> <y>", with: "</x><y>"))
    }

    func testFormatXMLKeepsMixedContentWhitespace() throws {
        let xml = "<doc><p>Hello <b>world</b> again</p><q><i>a</i> <i>b</i>.</q></doc>"
        XCTAssertEqual(try TextTransforms.formatXML(xml, indent: "  "), """
        <doc>
          <p>Hello <b>world</b> again</p>
          <q><i>a</i> <i>b</i>.</q>
        </doc>
        """)
        XCTAssertEqual(try TextTransforms.formatXML(xml, indent: nil), xml)
    }

    func testDeepNestingFailsInsteadOfCrashing() {
        let depth = 100_000
        XCTAssertThrowsError(try TextTransforms.formatJSON(String(repeating: "[", count: depth) + String(repeating: "]", count: depth), indent: "  "))
        XCTAssertThrowsError(try TextTransforms.formatXML(String(repeating: "<a>", count: depth) + String(repeating: "</a>", count: depth), indent: "  "))
        // 上限以内照常
        let nested = String(repeating: "[", count: 100) + String(repeating: "]", count: 100)
        XCTAssertEqual(try TextTransforms.formatJSON(nested, indent: nil), nested)
    }

    func testFormatXMLErrors() {
        func offset(_ s: String) -> Int? {
            do { _ = try TextTransforms.formatXML(s, indent: "  "); return nil } catch { return (error as? TextTransformError)?.offset }
        }
        XCTAssertEqual(offset("<a><b></a>"), 6)
        XCTAssertEqual(offset("<a>text"), 0)
        XCTAssertEqual(offset("<a></a></b>"), 7)
        XCTAssertEqual(offset("<a><!-- x </a>"), 3)
        XCTAssertNil(offset("<!DOCTYPE note [<!ENTITY a \"b\">]><note/>"))
    }

    func testURLAndBase64() throws {
        XCTAssertEqual(try t("a b/中?x=1&y", .urlEncode), "a%20b%2F%E4%B8%AD%3Fx%3D1%26y")
        // 只做百分号解码，+ 原样保留
        XCTAssertEqual(try t("a%20b+c%E4%B8%AD", .urlDecode), "a b+c中")
        XCTAssertEqual(try t("1%2B1", .urlDecode), "1+1")
        XCTAssertThrowsError(try t("%E4%B8", .urlDecode))
        XCTAssertEqual(try t("中文 ok", .base64Encode), "5Lit5paHIG9r")
        XCTAssertEqual(try t("5Lit5paH\nIG9r", .base64Decode), "中文 ok")
        XCTAssertEqual(try t("YQ", .base64Decode), "a")  // 缺少补位
        XCTAssertThrowsError(try t("!!!", .base64Decode))
    }

    func testApplyToSelectionsOrWholeText() throws {
        let text = "ab cd"
        let selected = try TextTransforms.apply(text, selectedRanges: [NSRange(location: 3, length: 2)]) { $0.uppercased() }
        XCTAssertEqual(selected?.applied(to: text), "ab CD")
        XCTAssertEqual(selected?.selectedRanges, [NSRange(location: 3, length: 2)])
        let whole = try TextTransforms.apply(text, selectedRanges: [NSRange(location: 1, length: 0)]) { $0.uppercased() }
        XCTAssertEqual(whole?.applied(to: text), "AB CD")
        XCTAssertEqual(whole?.selectedRanges, [NSRange(location: 1, length: 0)])
        XCTAssertNil(try TextTransforms.apply(text, selectedRanges: []) { $0 })
    }

    func testErrorOffsetIsShiftedToDocument() {
        let text = "xx {\"a\" 1}"
        XCTAssertThrowsError(try TextTransforms.apply(text, selectedRanges: [NSRange(location: 3, length: 7)]) {
            try TextTransforms.formatJSON($0, indent: "  ")
        }) { error in
            XCTAssertEqual((error as? TextTransformError)?.offset, 8)
        }
    }

    func testJSONFormatKeepsOrderAndNumbers() throws {
        let json = #"{"b":1.50,"a":[1,2,{}],"c":{"x":null,"y":"\u00e9\"q"},"d":[],"e":-0.5e+3,"f":true}"#
        XCTAssertEqual(try TextTransforms.formatJSON(json, indent: "  "), """
        {
          "b": 1.50,
          "a": [
            1,
            2,
            {}
          ],
          "c": {
            "x": null,
            "y": "\\u00e9\\"q"
          },
          "d": [],
          "e": -0.5e+3,
          "f": true
        }
        """)
        let pretty = try TextTransforms.formatJSON(json, indent: "\t")
        XCTAssertEqual(try TextTransforms.formatJSON(pretty, indent: nil), json)
    }

    func testJSONErrorsCarryPosition() {
        func offset(_ s: String) -> Int? {
            do { _ = try TextTransforms.formatJSON(s, indent: nil); return nil } catch { return (error as? TextTransformError)?.offset }
        }
        XCTAssertEqual(offset(#"{"a":1,}"#), 7)
        XCTAssertEqual(offset(#"[1 2]"#), 3)
        XCTAssertEqual(offset(#"{"a":01}"#), 6)
        XCTAssertEqual(offset(#""abc"#), 0)
        XCTAssertEqual(offset("[1] x"), 4)
        XCTAssertEqual(offset(""), 0)
    }

    func testIndentConversion() {
        let text = "\tif x:\n  \t y\n a\tb"
        let spaces = TextTransforms.convertIndentation(text, selectedRanges: [], toSpaces: true, tabWidth: 4)
        XCTAssertEqual(spaces?.applied(to: text), "    if x:\n     y\n a\tb")
        let tabs = TextTransforms.convertIndentation("        a\n     b", selectedRanges: [], toSpaces: false, tabWidth: 4)
        XCTAssertEqual(tabs?.applied(to: "        a\n     b"), "\t\ta\n\t b")
    }

    func testMergeBlankLines() {
        let text = "a\n\n \n\t\nb\n\nc"
        XCTAssertEqual(TextTransforms.mergeBlankLines(text, selectedRanges: [])?.applied(to: text), "a\n\nb\n\nc")
    }

    func testAffixesAndNumbering() {
        let text = "a\nb\n"
        XCTAssertEqual(TextTransforms.addAffixes(text, selectedRanges: [], prefix: "- ", suffix: ";")?.applied(to: text), "- a;\n- b;\n")
        let lines = (1...10).map(String.init).joined(separator: "\n")
        let numbered = TextTransforms.numberLines(lines, selectedRanges: [], numbering: .init(start: 1, step: 1, zeroPadded: true, separator: ": "))
        XCTAssertEqual(numbered?.applied(to: lines).components(separatedBy: "\n").first, "01: 1")
        XCTAssertEqual(TextTransforms.LineNumbering(start: 10, step: -5, zeroPadded: true).numbers(count: 4), ["10", "05", "00", "-05"])
    }

    func testSortByLengthIsStable() {
        let text = "ccc\na\nbb\nd\n中文"
        XCTAssertEqual(TextTransforms.sortByLength(text, selectedRanges: [])?.applied(to: text), "a\nd\nbb\n中文\nccc")
        XCTAssertEqual(TextTransforms.sortByLength(text, selectedRanges: [], descending: true)?.applied(to: text), "ccc\nbb\n中文\na\nd")
    }

    func testCountDuplicateLines() {
        let text = "b\na\nb\nc\nb\na\n"
        XCTAssertEqual(TextTransforms.countDuplicateLines(text, selectedRanges: []), "3  b\n2  a\n1  c\n")
    }

    func testWrapSelections() {
        let text = "one two"
        let result = TextTransforms.wrap(text, selectedRanges: [NSRange(location: 0, length: 3), NSRange(location: 4, length: 3)], prefix: "(", suffix: ")")
        XCTAssertEqual(result?.applied(to: text), "(one) (two)")
        XCTAssertEqual(result?.selectedRanges, [NSRange(location: 1, length: 3), NSRange(location: 7, length: 3)])
        let caret = TextTransforms.wrap(text, selectedRanges: [NSRange(location: 3, length: 0)], prefix: "\"", suffix: "\"")
        XCTAssertEqual(caret?.applied(to: text), "one\"\" two")
        XCTAssertEqual(caret?.selectedRanges, [NSRange(location: 4, length: 0)])
        XCTAssertEqual(TextTransforms.closing(for: "{"), "}")
        XCTAssertEqual(TextTransforms.closing(for: "`"), "`")
    }
}

final class FindAllTests: XCTestCase {
    func testResultsCarryLineColumnAndContext() throws {
        let text = "let a = 1\n    let 中文 = a + a\nend"
        let regex = try TextSearch.regex(pattern: "a", options: FindOptions(wholeWord: true))
        let (results, truncated) = FindAll.results(in: text, regex: regex)
        XCTAssertFalse(truncated)
        XCTAssertEqual(results.map(\.line), [1, 2, 2])
        XCTAssertEqual(results.map(\.column), [5, 14, 18])
        XCTAssertEqual(results[1].context, "let 中文 = a + a")
        XCTAssertEqual((results[1].context as NSString).substring(with: results[1].contextRange), "a")
    }

    func testLongLinesAreTrimmedAroundMatch() throws {
        let text = String(repeating: "x", count: 200) + "needle" + String(repeating: "y", count: 300)
        let regex = try TextSearch.regex(pattern: "needle", options: FindOptions())
        let result = FindAll.results(in: text, regex: regex).results[0]
        XCTAssertTrue(result.context.hasPrefix("…"))
        XCTAssertTrue(result.context.hasSuffix("…"))
        XCTAssertEqual((result.context as NSString).substring(with: result.contextRange), "needle")
    }

    func testScopesAndLimit() throws {
        let text = "aaaa"
        let regex = try TextSearch.regex(pattern: "a", options: FindOptions())
        XCTAssertEqual(FindAll.results(in: text, regex: regex, scopes: [NSRange(location: 1, length: 2)]).results.map(\.range.location), [1, 2])
        let limited = FindAll.results(in: text, regex: regex, limit: 2)
        XCTAssertEqual(limited.results.count, 2)
        XCTAssertTrue(limited.truncated)
    }

    func testGoToLineParsing() {
        XCTAssertEqual(GoToLine.parse("12")?.line, 12)
        XCTAssertNil(GoToLine.parse("12")?.column)
        XCTAssertEqual(GoToLine.parse(" 3:7 ")?.column, 7)
        XCTAssertEqual(GoToLine.parse("3:")?.line, 3)
        XCTAssertNil(GoToLine.parse("x"))
        XCTAssertNil(GoToLine.parse("1:2:3"))
    }

    func testGoToLineLocation() {
        let text = "ab\n😀cd\nlast" as NSString
        XCTAssertEqual(GoToLine.location(line: 2, column: nil, in: text), 3)
        XCTAssertEqual(GoToLine.location(line: 2, column: 2, in: text), 5)   // emoji 算一个字符
        XCTAssertEqual(GoToLine.location(line: 2, column: 99, in: text), 7)  // 夹到行尾
        XCTAssertEqual(GoToLine.location(line: 99, column: nil, in: text), 8)
        XCTAssertEqual(GoToLine.location(line: -1, column: nil, in: text), 8)
        XCTAssertEqual(GoToLine.location(line: 0, column: nil, in: text), 0)
    }

    func testStatistics() {
        let stats = TextStatistics.count("Hello, world! 你好世界 😀\nsecond line\n")!
        XCTAssertEqual(stats.lines, 2)
        XCTAssertEqual(stats.characters, 33)
        XCTAssertEqual(stats.bytes, "Hello, world! 你好世界 😀\nsecond line\n".utf8.count)
        XCTAssertGreaterThanOrEqual(stats.words, 5)
        XCTAssertEqual(TextStatistics.count("")!, TextStatistics(characters: 0, words: 0, lines: 0, bytes: 0))
    }
}
