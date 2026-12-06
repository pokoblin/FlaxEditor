import XCTest
@testable import EditorCore

/// 确定性的随机数，用于测试打乱
private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

private func caret(_ location: Int) -> [NSRange] { [NSRange(location: location, length: 0)] }
private func range(_ location: Int, _ length: Int) -> NSRange { NSRange(location: location, length: length) }

final class LineProcessingTests: XCTestCase {

    // MARK: 排序

    func testSortWholeTextWhenNoSelection() throws {
        let text = "b\nc\na"
        let result = try XCTUnwrap(LineProcessing.sortLines(text, selectedRanges: caret(0)))
        XCTAssertEqual(result.applied(to: text), "a\nb\nc")
        XCTAssertEqual(result.selectedRanges, caret(0))
    }

    func testSortKeepsTrailingNewline() throws {
        let text = "b\na\n"
        let result = try XCTUnwrap(LineProcessing.sortLines(text, selectedRanges: caret(4)))
        XCTAssertEqual(result.applied(to: text), "a\nb\n")
        XCTAssertEqual(result.selectedRanges, caret(4))
    }

    func testSortSelectedLinesOnly() throws {
        let text = "z\nc\nb\na\ny"
        // 选区从第 2 行中间到第 4 行中间
        let result = try XCTUnwrap(LineProcessing.sortLines(text, selectedRanges: [range(3, 4)]))
        XCTAssertEqual(result.applied(to: text), "z\na\nb\nc\ny")
        XCTAssertEqual(result.selectedRanges, [range(2, 5)])
    }

    func testSelectionEndingAtLineStartExcludesThatLine() throws {
        let text = "b\na\nc\n"
        // 选中前两行（含第二行的换行，止于第三行行首）
        let result = try XCTUnwrap(LineProcessing.sortLines(text, selectedRanges: [range(0, 4)]))
        XCTAssertEqual(result.applied(to: text), "a\nb\nc\n")
        XCTAssertEqual(result.selectedRanges, [range(0, 3)])
    }

    func testSortDescendingNumericAndCase() throws {
        let text = "file10\nfile2\nFile1"
        let numeric = try XCTUnwrap(LineProcessing.sortLines(text, selectedRanges: caret(0),
                                                             options: .init(ignoresCase: true, numeric: true)))
        XCTAssertEqual(numeric.applied(to: text), "File1\nfile2\nfile10")
        let ascending = numeric.applied(to: text)
        let descending = try XCTUnwrap(LineProcessing.sortLines(ascending, selectedRanges: caret(0),
                                                                options: .init(descending: true, ignoresCase: true, numeric: true)))
        XCTAssertEqual(descending.applied(to: ascending), "file10\nfile2\nFile1")
    }

    func testSortAlreadySortedReturnsNil() {
        XCTAssertNil(LineProcessing.sortLines("a\nb", selectedRanges: caret(0)))
    }

    func testSortMultipleSelectionsSeparately() throws {
        let text = "b\na\nx\nd\nc"
        let result = try XCTUnwrap(LineProcessing.sortLines(text, selectedRanges: [range(0, 3), range(6, 3)]))
        XCTAssertEqual(result.applied(to: text), "a\nb\nx\nc\nd")
        XCTAssertEqual(result.selectedRanges, [range(0, 3), range(6, 3)])
    }

    func testSortChineseAndEmoji() throws {
        let text = "😀 笑\n苹果\n🍎 apple"
        let result = try XCTUnwrap(LineProcessing.sortLines(text, selectedRanges: [range(0, (text as NSString).length)]))
        let sortedLines = result.applied(to: text).components(separatedBy: "\n")
        XCTAssertEqual(Set(sortedLines), Set(["😀 笑", "苹果", "🍎 apple"]))
        XCTAssertEqual(result.selectedRanges, [range(0, (text as NSString).length)])
    }

    // MARK: 按模式排序

    func testPatternSortByColumnNumeric() throws {
        let text = "b,10\na,9\nc,x\nd"
        let pattern = LinePatternSort(key: .column(separator: ",", column: 2), numeric: true)
        let result = try XCTUnwrap(LineProcessing.sortLines(text, selectedRanges: caret(0), pattern: pattern))
        // 数字在前，非数字其次，取不到列的行最后
        XCTAssertEqual(result.applied(to: text), "a,9\nb,10\nc,x\nd")
    }

    func testPatternSortByRegexGroupDescending() throws {
        let text = "id=3 x\nid=12 y\nid=7 z"
        let regex = try NSRegularExpression(pattern: "id=(\\d+)")
        let pattern = LinePatternSort(key: .regex(regex, group: 1), descending: true, numeric: true)
        let result = try XCTUnwrap(LineProcessing.sortLines(text, selectedRanges: caret(0), pattern: pattern))
        XCTAssertEqual(result.applied(to: text), "id=12 y\nid=7 z\nid=3 x")
        XCTAssertEqual(pattern.sortKey(for: "id=5"), "5")
        XCTAssertNil(pattern.sortKey(for: "none"))
    }

    func testPatternSortTabColumn() {
        let pattern = LinePatternSort(key: .column(separator: "\t", column: 2))
        XCTAssertEqual(pattern.sorted(["1\tb", "2\ta", "3\tc"]), ["2\ta", "1\tb", "3\tc"])
    }

    // MARK: 去重 / 反转 / 打乱 / 空行 / 行尾空白

    func testRemoveDuplicates() throws {
        let text = "a\nb\na\nb\nb\nc\n"
        let all = try XCTUnwrap(LineProcessing.removeDuplicateLines(text, selectedRanges: caret(0)))
        XCTAssertEqual(all.applied(to: text), "a\nb\nc\n")
        let adjacent = try XCTUnwrap(LineProcessing.removeDuplicateLines(text, selectedRanges: caret(0), adjacentOnly: true))
        XCTAssertEqual(adjacent.applied(to: text), "a\nb\na\nb\nc\n")
    }

    func testRemoveDuplicatesKeepsEmptyLineOnce() throws {
        let text = "a\n\n\nb"
        let result = try XCTUnwrap(LineProcessing.removeDuplicateLines(text, selectedRanges: caret(0)))
        XCTAssertEqual(result.applied(to: text), "a\n\nb")
    }

    func testReverse() throws {
        let text = "1\n2\n3"
        XCTAssertEqual(LineProcessing.reverseLines(text, selectedRanges: caret(0))?.applied(to: text), "3\n2\n1")
    }

    func testShuffleIsDeterministicWithGenerator() throws {
        let text = (1...20).map(String.init).joined(separator: "\n")
        var g1 = SeededGenerator(state: 42), g2 = SeededGenerator(state: 42)
        let r1 = try XCTUnwrap(LineProcessing.shuffleLines(text, selectedRanges: caret(0), using: &g1))
        let r2 = try XCTUnwrap(LineProcessing.shuffleLines(text, selectedRanges: caret(0), using: &g2))
        XCTAssertEqual(r1, r2)
        let lines = r1.applied(to: text).components(separatedBy: "\n")
        XCTAssertEqual(lines.sorted(), text.components(separatedBy: "\n").sorted())
    }

    func testRemoveBlankLinesAndTrailingWhitespace() throws {
        let text = "a  \n \t\n\nb\t\n"
        let blank = try XCTUnwrap(LineProcessing.removeBlankLines(text, selectedRanges: caret(0)))
        XCTAssertEqual(blank.applied(to: text), "a  \nb\t\n")
        let trimmed = try XCTUnwrap(LineProcessing.trimTrailingWhitespace(text, selectedRanges: caret(0)))
        XCTAssertEqual(trimmed.applied(to: text), "a\n\n\nb\n")
    }

    // MARK: 过滤

    func testFilterLines() throws {
        let text = "error: 1\ninfo\nerror: 2\n"
        let regex = try NSRegularExpression(pattern: "^error")
        let keep = try XCTUnwrap(LineProcessing.filterLines(text, selectedRanges: caret(0), regex: regex, keepMatches: true))
        XCTAssertEqual(keep.applied(to: text), "error: 1\nerror: 2\n")
        let drop = try XCTUnwrap(LineProcessing.filterLines(text, selectedRanges: caret(0), regex: regex, keepMatches: false))
        XCTAssertEqual(drop.applied(to: text), "info\n")
        let preview = LineProcessing.filterPreview(text, selectedRanges: caret(0), regex: regex)
        XCTAssertEqual(preview.total, 3)
        XCTAssertEqual(preview.matched, 2)
    }

    // MARK: 移动

    func testMoveLineUpAndDown() throws {
        let text = "a\nb\nc"
        let up = try XCTUnwrap(LineProcessing.moveLinesUp(text, selectedRanges: caret(3)))   // 光标在 b 后
        XCTAssertEqual(up.applied(to: text), "b\na\nc")
        XCTAssertEqual(up.selectedRanges, caret(1))
        let down = try XCTUnwrap(LineProcessing.moveLinesDown(text, selectedRanges: caret(2)))  // 光标在 b 前
        XCTAssertEqual(down.applied(to: text), "a\nc\nb")
        XCTAssertEqual(down.selectedRanges, caret(4))
    }

    func testMoveBoundaries() {
        XCTAssertNil(LineProcessing.moveLinesUp("a\nb", selectedRanges: caret(0)))
        XCTAssertNil(LineProcessing.moveLinesDown("a\nb", selectedRanges: caret(3)))
        // 文末换行后的空行不参与交换
        XCTAssertNil(LineProcessing.moveLinesDown("a\nb\n", selectedRanges: caret(2)))
    }

    func testMoveLastLineWithoutNewlineUp() throws {
        let text = "a\nb"
        let up = try XCTUnwrap(LineProcessing.moveLinesUp(text, selectedRanges: caret(3)))
        XCTAssertEqual(up.applied(to: text), "b\na")
        XCTAssertEqual(up.selectedRanges, caret(1))
    }

    func testMoveMultipleSelections() throws {
        let text = "1\n2\n3\n4\n5"
        // 光标分别在第 2 行和第 4 行
        let up = try XCTUnwrap(LineProcessing.moveLinesUp(text, selectedRanges: [range(2, 0), range(6, 0)]))
        XCTAssertEqual(up.applied(to: text), "2\n1\n4\n3\n5")
        XCTAssertEqual(up.selectedRanges, [range(0, 0), range(4, 0)])
    }

    func testMoveSelectedBlockWithEmoji() throws {
        let text = "x\n😀\n中"
        let selection = range(2, 2) // 选中 😀（UTF-16 长度 2）
        let down = try XCTUnwrap(LineProcessing.moveLinesDown(text, selectedRanges: [selection]))
        XCTAssertEqual(down.applied(to: text), "x\n中\n😀")
        XCTAssertEqual(down.selectedRanges, [range(4, 2)])
    }

    // MARK: 复制 / 删除

    func testDuplicateLine() throws {
        let text = "a\nb"
        let result = try XCTUnwrap(LineProcessing.duplicateLines(text, selectedRanges: caret(1)))
        XCTAssertEqual(result.applied(to: text), "a\na\nb")
        XCTAssertEqual(result.selectedRanges, caret(3))
    }

    func testDuplicateMultipleSelections() throws {
        let text = "a\nb\nc"
        let result = try XCTUnwrap(LineProcessing.duplicateLines(text, selectedRanges: [range(0, 0), range(4, 0)]))
        XCTAssertEqual(result.applied(to: text), "a\na\nb\nc\nc")
        XCTAssertEqual(result.selectedRanges, [range(2, 0), range(8, 0)])
    }

    func testDeleteLine() throws {
        let text = "a\nb\nc"
        let middle = try XCTUnwrap(LineProcessing.deleteLines(text, selectedRanges: caret(3)))
        XCTAssertEqual(middle.applied(to: text), "a\nc")
        XCTAssertEqual(middle.selectedRanges, caret(2))
        let last = try XCTUnwrap(LineProcessing.deleteLines(text, selectedRanges: caret(5)))
        XCTAssertEqual(last.applied(to: text), "a\nb")
        XCTAssertEqual(last.selectedRanges, caret(2))
        let only = try XCTUnwrap(LineProcessing.deleteLines("x", selectedRanges: caret(1)))
        XCTAssertEqual(only.applied(to: "x"), "")
        XCTAssertEqual(only.selectedRanges, caret(0))
    }

    func testDeleteSelectedLinesAndMultipleCarets() throws {
        let text = "1\n2\n3\n4\n"
        let block = try XCTUnwrap(LineProcessing.deleteLines(text, selectedRanges: [range(2, 3)]))
        XCTAssertEqual(block.applied(to: text), "1\n4\n")
        let carets = try XCTUnwrap(LineProcessing.deleteLines(text, selectedRanges: [range(0, 0), range(4, 0)]))
        XCTAssertEqual(carets.applied(to: text), "2\n4\n")
        XCTAssertEqual(carets.selectedRanges, [range(0, 0), range(2, 0)])
    }

    // MARK: 合并

    func testJoinWithNextLine() throws {
        let text = "  foo  \n   bar\nbaz"
        let result = try XCTUnwrap(LineProcessing.joinLines(text, selectedRanges: caret(3)))
        XCTAssertEqual(result.applied(to: text), "  foo bar\nbaz")
        XCTAssertEqual(result.selectedRanges, caret(5))
    }

    func testJoinSelectedLines() throws {
        let text = "a\n  b\n\nc \nd"
        let result = try XCTUnwrap(LineProcessing.joinLines(text, selectedRanges: [range(0, 9)]))
        XCTAssertEqual(result.applied(to: text), "a b c\nd")
        XCTAssertEqual(result.selectedRanges, [range(0, 5)])
    }

    func testJoinOnLastLineReturnsNil() {
        XCTAssertNil(LineProcessing.joinLines("a\nb", selectedRanges: caret(3)))
    }

    // MARK: 大小写

    func testCaseConversionOnSelection() throws {
        let text = "hello world"
        let upper = try XCTUnwrap(LineProcessing.changeCase(text, selectedRanges: [range(0, 5)], to: .upper))
        XCTAssertEqual(upper.applied(to: text), "HELLO world")
        XCTAssertEqual(upper.selectedRanges, [range(0, 5)])
    }

    func testCaseConversionWholeText() throws {
        let text = "Abc 中文"
        let lower = try XCTUnwrap(LineProcessing.changeCase(text, selectedRanges: caret(2), to: .lower))
        XCTAssertEqual(lower.applied(to: text), "abc 中文")
        XCTAssertEqual(lower.selectedRanges, caret(2))
    }

    func testNamingStyles() {
        XCTAssertEqual(LineProcessing.convert("user_name HTTPServer foo-bar", to: .camel), "userName httpServer fooBar")
        XCTAssertEqual(LineProcessing.convert("userName HTTPServer foo-bar", to: .snake), "user_name http_server foo_bar")
        XCTAssertEqual(LineProcessing.convert("userName version2Count", to: .kebab), "user-name version2-count")
        XCTAssertEqual(LineProcessing.convert("hello world", to: .capitalized), "Hello World")
        XCTAssertEqual(LineProcessing.identifierWords("parseHTMLDocument"), ["parse", "HTML", "Document"])
    }

    func testUppercaseChangesLength() throws {
        let text = "straße"
        let result = try XCTUnwrap(LineProcessing.changeCase(text, selectedRanges: [range(0, 6)], to: .upper))
        XCTAssertEqual(result.applied(to: text), "STRASSE")
        XCTAssertEqual(result.selectedRanges, [range(0, 7)])
    }

    // MARK: 空文本

    func testEmptyText() {
        XCTAssertNil(LineProcessing.sortLines("", selectedRanges: caret(0)))
        XCTAssertNil(LineProcessing.deleteLines("", selectedRanges: caret(0)))
        XCTAssertNil(LineProcessing.moveLinesUp("", selectedRanges: caret(0)))
    }
}
