import XCTest
@testable import EditorCore

final class MarkdownTableTests: XCTestCase {
    func testFormatAlignsColumnsAndKeepsAlignment() {
        let input = "|Name|Qty|Note|\n|:-|-:|:-:|\n|苹果|3|ok|\n|banana|12|"
        let expected = """
        | Name   | Qty | Note |
        | :----- | --: | :--: |
        | 苹果   |   3 |  ok  |
        | banana |  12 |      |
        """
        XCTAssertEqual(MarkdownTable.format(input), expected)
    }

    func testPipesInCodeAndEscapes() {
        let input = "a | b\n--|--\n`x|y` | c\\|d"
        XCTAssertEqual(MarkdownTable.format(input), "| a     | b    |\n| ----- | ---- |\n| `x|y` | c\\|d |")
    }

    func testFindsTablesOutsideCodeFences() {
        let text = "intro\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\n```\n| x | y |\n|---|---|\n```\n" as NSString
        let tables = MarkdownTable.tables(in: text)
        XCTAssertEqual(tables.count, 1)
        XCTAssertEqual(text.substring(with: tables[0]), "| a | b |\n|---|---|\n| 1 | 2 |")
        XCTAssertNotNil(MarkdownTable.table(in: text, at: 10))
        XCTAssertNil(MarkdownTable.table(in: text, at: 1))
    }
}
