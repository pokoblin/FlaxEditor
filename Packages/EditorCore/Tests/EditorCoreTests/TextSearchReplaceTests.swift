import XCTest
@testable import EditorCore

final class TextSearchReplaceTests: XCTestCase {
    func testReplaceAllWithRegexGroups() throws {
        let options = FindOptions(usesRegex: true, ignoresCase: false)
        let regex = try TextSearch.regex(pattern: "(\\w+)=(\\d+)", options: options)
        let text = "a=1\nb=22\nc=x"
        let items = TextSearch.replacements(in: text, regex: regex, template: TextSearch.template(for: "$2:$1", options: options))
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(TextSearch.apply(items, to: text), "1:a\n22:b\nc=x")
    }

    func testWholeWordAndCase() throws {
        let options = FindOptions(usesRegex: false, ignoresCase: false, wholeWord: true)
        let regex = try TextSearch.regex(pattern: "cat", options: options)
        let text = "cat Cat concat cat."
        let items = TextSearch.replacements(in: text, regex: regex, template: TextSearch.template(for: "$dog", options: options))
        XCTAssertEqual(TextSearch.apply(items, to: text), "$dog Cat concat $dog.")
    }

    func testOnlyAndExcluding() throws {
        let regex = try TextSearch.regex(pattern: "x", options: FindOptions())
        let text = "x x x"
        let template = TextSearch.template(for: "y", options: FindOptions())
        let only = TextSearch.replacements(in: text, regex: regex, template: template,
                                           only: [NSRange(location: 0, length: 1), NSRange(location: 4, length: 1)])
        XCTAssertEqual(TextSearch.apply(only, to: text), "y x y")
        let excluded = TextSearch.replacements(in: text, regex: regex, template: template,
                                               excluding: [NSRange(location: 2, length: 1)])
        XCTAssertEqual(TextSearch.apply(excluded, to: text), "y x y")
    }
}

extension TextSearchReplaceTests {
    private func wholeWordMatches(_ pattern: String, in text: String, regex usesRegex: Bool = false) throws -> [String] {
        let regex = try TextSearch.regex(pattern: pattern, options: FindOptions(usesRegex: usesRegex, ignoresCase: false, wholeWord: true))
        let string = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: string.length)).map { string.substring(with: $0.range) }
    }

    func testWholeWordWithSymbolEdges() throws {
        XCTAssertEqual(try wholeWordMatches("foo()", in: "foo() xfoo() foo();"), ["foo()", "foo()"])
        XCTAssertEqual(try wholeWordMatches("$var", in: "$var $variable a$var echo $var"), ["$var", "$var"])
        XCTAssertEqual(try wholeWordMatches("-x", in: "ls -x -xy a-x"), ["-x"])
        XCTAssertEqual(try wholeWordMatches("cat", in: "cat concat cats cat_ cat."), ["cat", "cat"])
        XCTAssertEqual(try wholeWordMatches("中文", in: "中文 中文字"), ["中文"])
        XCTAssertEqual(try wholeWordMatches("\\$\\w+", in: "$a b$c $d", regex: true), ["$a", "$d"])
        XCTAssertEqual(try wholeWordMatches("a|b", in: "a ab b", regex: true), ["a", "b"])
    }

    private func regexReplaceAll(_ text: String, _ pattern: String, _ replacement: String) throws -> (String, Int) {
        let options = FindOptions(usesRegex: true, ignoresCase: false)
        let regex = try TextSearch.regex(pattern: pattern, options: options)
        let items = TextSearch.replacements(in: text, regex: regex, template: TextSearch.template(for: replacement, options: options))
        return (TextSearch.apply(items, to: text), items.count)
    }

    func testZeroLengthMatchesInsert() throws {
        XCTAssertEqual(try regexReplaceAll("a\nb\nc", "^", "> ").0, "> a\n> b\n> c")
        XCTAssertEqual(try regexReplaceAll("a\nb", "$", ";").0, "a;\nb;")
        XCTAssertEqual(try regexReplaceAll("ab12", "(?=\\d)", "_").0, "ab_1_2")
        // 插入内容为空的空匹配不算
        XCTAssertEqual(try regexReplaceAll("a\nb", "^", "").1, 0)
        // 空匹配和非空匹配混合
        XCTAssertEqual(try regexReplaceAll("ab", "x*", "-").0, "-a-b-")
    }
}

final class ReplacementTemplateTests: XCTestCase {
    private func replaceAll(_ text: String, _ pattern: String, _ replacement: String,
                            options: FindOptions = FindOptions(usesRegex: true, ignoresCase: false)) throws -> String {
        let regex = try TextSearch.regex(pattern: pattern, options: options)
        let items = TextSearch.replacements(in: text, regex: regex, template: TextSearch.template(for: replacement, options: options))
        return TextSearch.apply(items, to: text)
    }

    func testNamedGroupsAndBraces() throws {
        XCTAssertEqual(try replaceAll("a=1", "(?<key>\\w)=(?<value>\\d)", "${value}:${key}"), "1:a")
        XCTAssertEqual(try replaceAll("ab", "(a)(b)", "${2}0$1"), "b0a")
        // 不存在的组名展开为空，不崩溃
        XCTAssertEqual(try replaceAll("ab", "(a)b", "[${nope}]"), "[]")
    }

    func testMultiDigitGroupsOnlyWhenGroupExists() throws {
        XCTAssertEqual(try replaceAll("ab", "(a)(b)", "$10"), "a0")
        let pattern = String(repeating: "(.)", count: 11)
        XCTAssertEqual(try replaceAll("abcdefghijk", pattern, "$11$1"), "ka")
        XCTAssertEqual(try replaceAll("ab", "(a)(b)", "$9|$0"), "|ab")
    }

    func testCaseConversion() throws {
        XCTAssertEqual(try replaceAll("hello world", "(\\w+) (\\w+)", "\\U$1\\E $2"), "HELLO world")
        XCTAssertEqual(try replaceAll("hello world", "(\\w+) (\\w+)", "\\u$1 \\u$2"), "Hello World")
        XCTAssertEqual(try replaceAll("HELLO", "(\\w+)", "\\L\\u$1"), "Hello")
        XCTAssertEqual(try replaceAll("Foo", "(\\w+)", "\\l$1"), "foo")
    }

    func testEscapes() throws {
        XCTAssertEqual(try replaceAll("a b", " ", "\\n\\t"), "a\n\tb")
        XCTAssertEqual(try replaceAll("x", "x", "\\$1\\\\"), "$1\\")
        XCTAssertEqual(try replaceAll("x", "x", "$ and ${"), "$ and ${")
    }

    func testLiteralModeKeepsEverything() throws {
        let options = FindOptions(usesRegex: false, ignoresCase: false)
        XCTAssertEqual(try replaceAll("x", "x", "\\U$1\\n", options: options), "\\U$1\\n")
        XCTAssertTrue(TextSearch.template(for: "\\U$1", options: options).isLiteral)
        XCTAssertFalse(TextSearch.template(for: "$1", options: FindOptions(usesRegex: true)).isLiteral)
    }

    func testDotMatchesLineSeparators() throws {
        XCTAssertEqual(try replaceAll("a\nb", "a.b", "x"), "a\nb")
        XCTAssertEqual(try replaceAll("a\nb", "a.b", "x", options: FindOptions(usesRegex: true, dotMatchesLineSeparators: true)), "x")
    }

    func testGroupNamesIgnoreLookbehind() {
        XCTAssertEqual(ReplacementTemplate.groupNames(in: "(?<=a)(?<!b)(?<word>\\w+)[(?<x>)]\\(?<y>"), ["word"])
    }

    func testHistory() {
        var list = FindHistory.adding("a", to: [])
        list = FindHistory.adding("b", to: list)
        list = FindHistory.adding("a", to: list)
        XCTAssertEqual(list, ["a", "b"])
        XCTAssertEqual(FindHistory.adding("", to: list), list)
        XCTAssertEqual(FindHistory.adding("z", to: Array(repeating: "", count: 0) + (0..<20).map(String.init)).count, 20)
        XCTAssertEqual(FindHistory.title(for: "a\n\tb"), "a↵⇥b")
    }
}
