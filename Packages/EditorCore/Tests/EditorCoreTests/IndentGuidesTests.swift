import XCTest
@testable import EditorCore

final class IndentGuidesTests: XCTestCase {
    private func lines(_ text: NSString) -> [NSRange] {
        var result: [NSRange] = []
        var location = 0
        while location < text.length {
            let line = text.lineRange(for: NSRange(location: location, length: 0))
            result.append(line)
            location = NSMaxRange(line)
        }
        return result
    }

    func testIndentColumns() {
        let text = "    a\n\tb\n  \t c\n   \n" as NSString
        let ranges = lines(text)
        XCTAssertEqual(IndentGuides.indentColumns(of: ranges[0], in: text, tabWidth: 4), 4)
        XCTAssertEqual(IndentGuides.indentColumns(of: ranges[1], in: text, tabWidth: 4), 4)
        XCTAssertEqual(IndentGuides.indentColumns(of: ranges[2], in: text, tabWidth: 4), 5, "制表符对齐到下一个 4 列再加一个空格")
        XCTAssertNil(IndentGuides.indentColumns(of: ranges[3], in: text, tabWidth: 4), "全是空白算空行")
    }

    func testLevelsWithBlankLines() {
        let text = """
        func a() {
            if x {
                foo()

                bar()
            }

            baz()
        }

        func b() {}
        """ as NSString
        let levels = IndentGuides.levels(in: text, lines: lines(text), indentWidth: 4, tabWidth: 4)
        XCTAssertEqual(levels, [0, 1, 2, 2, 2, 1, 1, 1, 0, 0, 0])
    }

    func testBlankBetweenDifferentDepths() {
        let text = "a {\n\n    b\n        c\n\n}\n" as NSString
        let levels = IndentGuides.levels(in: text, lines: lines(text), indentWidth: 4, tabWidth: 4)
        // 第 2 行：上 0 下 1 → 1；第 5 行：上 2 下 0 → 1
        XCTAssertEqual(levels, [0, 1, 1, 2, 1, 0])
    }

    func testPartialIndentAndTabs() {
        let text = "  two\n\tone\n\t\ttwo\n" as NSString
        XCTAssertEqual(IndentGuides.levels(in: text, lines: lines(text), indentWidth: 4, tabWidth: 4), [1, 1, 2])
        XCTAssertEqual(IndentGuides.levels(in: text, lines: lines(text), indentWidth: 2, tabWidth: 2), [1, 1, 2])
    }

    func testBlankLinesAtEdgeLookOutside() {
        let text = "x {\n        deep\n\n\n        deep\n}\n" as NSString
        let all = lines(text)
        // 只给出中间两个空行，要去区间外找上下文
        let levels = IndentGuides.levels(in: text, lines: Array(all[2...3]), indentWidth: 4, tabWidth: 4)
        XCTAssertEqual(levels, [2, 2])
    }

    func testActiveGuide() {
        let levels = [0, 1, 2, 2, 2, 1, 1, 0]
        let inner = IndentGuides.activeGuide(levels: levels, caretLine: 3)
        XCTAssertEqual(inner?.guide, 1)
        XCTAssertEqual(inner?.lines, 2...4)
        // 光标在块开头那行：取块内那一级
        let opener = IndentGuides.activeGuide(levels: levels, caretLine: 1)
        XCTAssertEqual(opener?.guide, 1)
        XCTAssertEqual(opener?.lines, 2...4)
        let outer = IndentGuides.activeGuide(levels: levels, caretLine: 6)
        XCTAssertEqual(outer?.guide, 0)
        XCTAssertEqual(outer?.lines, 1...6)
        XCTAssertNil(IndentGuides.activeGuide(levels: levels, caretLine: 7))
    }

    func testLargeFilePerformance() {
        let line = "        let value = compute(input)\n"
        let text = String(repeating: "func f() {\n" + line + "\n" + line + "}\n", count: 2000) as NSString
        let ranges = Array(lines(text).prefix(80))
        measure {
            _ = IndentGuides.levels(in: text, lines: ranges, indentWidth: 4, tabWidth: 4)
        }
    }

    func testZeroTabWidthDoesNotCrash() {
        let text = "\t\tx\n  y" as NSString
        XCTAssertEqual(IndentGuides.indentColumns(of: NSRange(location: 0, length: 4), in: text, tabWidth: 0), 2)
        XCTAssertEqual(IndentGuides.levels(in: text, lines: [NSRange(location: 0, length: 4), NSRange(location: 4, length: 3)],
                                           indentWidth: 0, tabWidth: 0), [2, 2])
    }
}
