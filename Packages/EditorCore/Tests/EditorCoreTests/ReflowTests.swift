import XCTest
@testable import EditorCore

final class ReflowTests: XCTestCase {
    private func reflow(_ text: String, at location: Int = 0, length: Int = 0, _ options: Reflow.Options) -> String? {
        Reflow.reflow(text, selectedRanges: [NSRange(location: location, length: length)], options: options)?.applied(to: text)
    }

    func testPlainParagraph() {
        let text = "one two three four five six seven\neight nine\n\nnext paragraph"
        XCTAssertEqual(reflow(text, Reflow.Options(width: 15)),
                       "one two three\nfour five six\nseven eight\nnine\n\nnext paragraph")
    }

    func testJoinsShortLines() {
        XCTAssertEqual(reflow("a b\nc d\ne", Reflow.Options(width: 80)), "a b c d e")
    }

    func testCommentPrefixAndIndentKept() {
        let swift = Reflow.Options(width: 30, lineComment: "//", hasBlockComment: true, commentsOnly: true)
        let text = "func f() {\n    // The quick brown fox jumps over\n    // the lazy dog.\n    let x = 1\n}"
        let caret = (text as NSString).range(of: "quick").location
        XCTAssertEqual(reflow(text, at: caret, swift),
                       "func f() {\n    // The quick brown fox\n    // jumps over the lazy\n    // dog.\n    let x = 1\n}")
        // 代码行不排
        let code = (text as NSString).range(of: "let x").location
        XCTAssertNil(reflow(text, at: code, swift))
        // 文档注释
        XCTAssertEqual(reflow("/// aaa bbb\n/// ccc", swift), "/// aaa bbb ccc")
    }

    func testBlockCommentStars() {
        let options = Reflow.Options(width: 20, lineComment: "//", hasBlockComment: true, commentsOnly: true)
        let text = "/**\n * one two three four five\n * six\n */"
        XCTAssertEqual(reflow(text, at: 6, options), "/**\n * one two three\n * four five six\n */")
    }

    func testMarkdownListsAndQuotes() {
        let options = Reflow.Options(width: 20, markdown: true)
        let text = "- first item has quite a few words\n- second\n\n> quoted text that is long enough\n> to wrap"
        XCTAssertEqual(reflow(text, length: (text as NSString).length, options),
                       "- first item has\n  quite a few words\n- second\n\n> quoted text that\n> is long enough to\n> wrap")
        // 列表项的续行并回去
        XCTAssertEqual(reflow("1. alpha\n   beta gamma", options), "1. alpha beta gamma")
    }

    func testMarkdownSkipsStructure() {
        let options = Reflow.Options(width: 10, markdown: true)
        let text = "# A long heading here\n\n```\ncode code code code\n```\n\n| a | b |"
        XCTAssertNil(reflow(text, length: (text as NSString).length, options))
    }

    func testCJK() {
        let options = Reflow.Options(width: 10)
        // 中文逐字断行（每字两列），不加空格，句号不放行首
        // 「。」不能放行首，连同前一个字一起换行
        XCTAssertEqual(reflow("这是一段比较长的中文。\n第二行", options), "这是一段比\n较长的中\n文。第二行")
    }

    func testOverlappingSelectionsMerged() throws {
        let text = "one two three\nfour five\nsix seven\neight\n\nnext"
        let nsText = text as NSString
        // 光标在第一行（整段）+ 选中第二、三行（段落的一部分）+ 同一段里的另一个光标
        let selections = [NSRange(location: 1, length: 0),
                          NSRange(location: nsText.range(of: "four").location, length: 12),
                          NSRange(location: nsText.range(of: "eight").location, length: 0)]
        let result = try XCTUnwrap(Reflow.reflow(text, selectedRanges: selections, options: Reflow.Options(width: 80)))
        XCTAssertEqual(result.replacements.count, 1)
        XCTAssertEqual(result.applied(to: text), "one two three four five six seven eight\n\nnext")
    }
}
