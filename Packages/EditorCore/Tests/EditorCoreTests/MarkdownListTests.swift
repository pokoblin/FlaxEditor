import XCTest
@testable import EditorCore

final class MarkdownListTests: XCTestCase {
    /// | 是光标（可以有多个）；返回回车后的文本，同样用 | 标出光标
    private func enter(_ marked: String, continuesLists: Bool = true) -> String {
        let parts = marked.components(separatedBy: "|")
        var carets: [TextSelection] = []
        var offset = 0
        for part in parts.dropLast() {
            offset += (part as NSString).length
            carets.append(TextSelection(caret: offset))
        }
        let edit = SmartIndent.newline(in: parts.joined() as NSString, at: carets, rules: SyntaxDefinitions.named("Markdown")!.editing,
                                       indentUnit: "    ", continuesLists: continuesLists)
        let result = NSMutableString(string: parts.joined())
        for replacement in edit.replacements.reversed() { result.replaceCharacters(in: replacement.range, with: replacement.string) }
        for selection in edit.selections.reversed() { result.insert("|", at: selection.head) }
        return result as String
    }

    func testContinuesBullets() {
        XCTAssertEqual(enter("- a|"), "- a\n- |")
        XCTAssertEqual(enter("  * a|\nb"), "  * a\n  * |\nb")
        XCTAssertEqual(enter("+   a|"), "+   a\n+   |")
        XCTAssertEqual(enter("- 你好|世界"), "- 你好\n- |世界")
        XCTAssertEqual(enter("- a| b"), "- a\n- |b")
    }

    func testContinuesTasksUnchecked() {
        XCTAssertEqual(enter("- [x] a|"), "- [x] a\n- [ ] |")
        XCTAssertEqual(enter("1. [ ] a|"), "1. [ ] a\n2. [ ] |")
        // 普通链接不是任务框
        XCTAssertEqual(enter("- [a](b)|"), "- [a](b)\n- |")
    }

    func testContinuesNumbersAndRenumbersFollowing() {
        XCTAssertEqual(enter("9. a|"), "9. a\n10. |")
        XCTAssertEqual(enter("1) a|"), "1) a\n2) |")
        XCTAssertEqual(enter("1. a|\n2. b\n   - x\n\n3. c\n5. d"), "1. a\n2. |\n3. b\n   - x\n\n4. c\n5. d")
        XCTAssertEqual(enter("1. a|\n\ntext\n2. b"), "1. a\n2. |\n\ntext\n2. b")
        XCTAssertEqual(enter("1. a\n1. b|"), "1. a\n1. b\n1. |")
        XCTAssertEqual(enter("1. a|\n1. b"), "1. a\n1. |\n1. b")
    }

    func testEmptyItemEndsList() {
        XCTAssertEqual(enter("- a\n- |"), "- a\n|")
        XCTAssertEqual(enter("1. a\n2. |\nb"), "1. a\n|\nb")
        XCTAssertEqual(enter("- [ ] |"), "|")
        XCTAssertEqual(enter("- [ ]|"), "|")
    }

    func testEmptyNestedItemReturnsToParent() {
        XCTAssertEqual(enter("- a\n  - b\n  - |"), "- a\n  - b\n- |")
        XCTAssertEqual(enter("1. a\n   - b\n   - |\n2. c"), "1. a\n   - b\n2. |\n3. c")
        XCTAssertEqual(enter("text\n  - |"), "text\n|")
    }

    func testPlainNewlineElsewhere() {
        XCTAssertEqual(enter("|- a"), "\n|- a")
        XCTAssertEqual(enter("-a|"), "-a\n|")
        XCTAssertEqual(enter("* * *|"), "* * *\n|")
        XCTAssertEqual(enter("- - -|"), "- - -\n|")
        XCTAssertEqual(enter("```\n- a|\n```"), "```\n- a\n|\n```")
        XCTAssertEqual(enter("```\nx\n```\n- a|"), "```\nx\n```\n- a\n- |")
        XCTAssertEqual(enter("- a|", continuesLists: false), "- a\n|")
    }

    func testMultipleCursorsAndSelection() {
        XCTAssertEqual(enter("- a|\nb|"), "- a\n- |\nb\n|")
        XCTAssertEqual(enter("1. a|\n2. b|"), "1. a\n2. |\n2. b\n3. |")
        let edit = SmartIndent.newline(in: "- abc", at: [TextSelection(range: NSRange(location: 3, length: 1))], rules: nil,
                                       indentUnit: "\t", continuesLists: true)
        XCTAssertEqual(edit.replacements, [Replacement(range: NSRange(location: 3, length: 1), string: "\n- ")])
    }
}
