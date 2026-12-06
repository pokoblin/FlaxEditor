import XCTest
@testable import EditorCore

final class CodeEditingTests: XCTestCase {
    private func comment(_ text: String, _ ranges: [NSRange], line: String? = "//",
                         block: (begin: String, end: String)? = ("/*", "*/")) -> (String, [NSRange])? {
        guard let result = CodeEditing.toggleComment(text, selectedRanges: ranges, lineComment: line, blockComment: block) else { return nil }
        return (result.applied(to: text), result.selectedRanges)
    }

    func testCommentCurrentLineKeepsCursor() {
        let r = comment("  let a\nlet b", [NSRange(location: 4, length: 0)])!
        XCTAssertEqual(r.0, "  // let a\nlet b")
        XCTAssertEqual(r.1, [NSRange(location: 7, length: 0)])
    }

    func testCommentLinesAtMinimumIndentSkippingBlank() {
        let text = "    a\n\n  b\nc"
        let r = comment(text, [NSRange(location: 0, length: 10)])!
        XCTAssertEqual(r.0, "  //   a\n\n  // b\nc")
        XCTAssertEqual(r.1, [NSRange(location: 0, length: 16)])
    }

    func testUncommentWhenAllCommented() {
        let r = comment("  // a\n  //b\n", [NSRange(location: 0, length: 12)])!
        XCTAssertEqual(r.0, "  a\n  b\n")
        XCTAssertEqual(r.1, [NSRange(location: 0, length: 7)])
    }

    func testMixedLinesGetCommented() {
        XCTAssertEqual(comment("// a\nb", [NSRange(location: 0, length: 6)])!.0, "// // a\n// b")
    }

    func testCommentEmptyLine() {
        XCTAssertEqual(comment("", [NSRange(location: 0, length: 0)], line: "#")!.0, "# ")
    }

    func testBlockCommentWrapsAndUnwraps() {
        let wrapped = comment("<p>x</p>", [NSRange(location: 3, length: 1)], line: nil, block: ("<!--", "-->"))!
        XCTAssertEqual(wrapped.0, "<p><!-- x --></p>")
        let unwrapped = comment(wrapped.0, [NSRange(location: 3, length: 10)], line: nil, block: ("<!--", "-->"))!
        XCTAssertEqual(unwrapped.0, "<p>x</p>")
        XCTAssertEqual(unwrapped.1, [NSRange(location: 3, length: 1)])
    }

    func testBlockCommentCurrentLineWithoutSelection() {
        XCTAssertEqual(comment("  a { b }\nc", [NSRange(location: 5, length: 0)], line: nil)!.0, "  /* a { b } */\nc")
    }

    func testNoCommentSyntax() {
        XCTAssertNil(comment("a", [NSRange(location: 0, length: 0)], line: nil, block: nil))
    }

    func testIndentSelectionAndCursor() {
        let text = "a\n\nb"
        let result = CodeEditing.indent(text, selectedRanges: [NSRange(location: 0, length: 4)], unit: "    ")!
        XCTAssertEqual(result.applied(to: text), "    a\n\n    b")
        XCTAssertEqual(result.selectedRanges, [NSRange(location: 0, length: 12)])

        let cursor = CodeEditing.indent("ab", selectedRanges: [NSRange(location: 1, length: 0)], unit: "\t")!
        XCTAssertEqual(cursor.applied(to: "ab"), "\tab")
        XCTAssertEqual(cursor.selectedRanges, [NSRange(location: 2, length: 0)])
    }

    func testOutdent() {
        let text = "\ta\n      b\n  c\nd"
        let result = CodeEditing.outdent(text, selectedRanges: [NSRange(location: 0, length: 17)], tabWidth: 4)!
        XCTAssertEqual(result.applied(to: text), "a\n  b\nc\nd")
        XCTAssertNil(CodeEditing.outdent("abc", selectedRanges: [NSRange(location: 1, length: 0)], tabWidth: 4))
    }

    func testOutdentCursorInsideRemovedIndent() {
        let result = CodeEditing.outdent("    ab", selectedRanges: [NSRange(location: 2, length: 0)], tabWidth: 4)!
        XCTAssertEqual(result.selectedRanges, [NSRange(location: 0, length: 0)])
    }
}
