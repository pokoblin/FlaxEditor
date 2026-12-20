import XCTest
@testable import EditorCore

final class MultiCursorTests: XCTestCase {
    private func carets(_ locations: Int...) -> [TextSelection] { locations.map { TextSelection(caret: $0) } }

    /// 把编辑应用到文本上
    private func apply(_ edit: MultiCursor.Edit, to text: String) -> String {
        let result = NSMutableString(string: text)
        for replacement in edit.replacements.reversed() {
            result.replaceCharacters(in: replacement.range, with: replacement.string)
        }
        return result as String
    }

    private func heads(_ selections: [TextSelection]) -> [Int] { selections.map(\.head) }

    // MARK: 整理

    func testNormalizeMergesOverlapsAndDuplicates() {
        let merged = MultiCursor.normalize([
            TextSelection(caret: 5), TextSelection(caret: 1), TextSelection(caret: 5),
            TextSelection(anchor: 8, head: 12), TextSelection(caret: 12), TextSelection(anchor: 10, head: 14),
        ])
        XCTAssertEqual(merged.map(\.range), [NSRange(location: 1, length: 0), NSRange(location: 5, length: 0), NSRange(location: 8, length: 6)])
    }

    func testNormalizeKeepsBackwardDirection() {
        let merged = MultiCursor.normalize([TextSelection(anchor: 6, head: 2), TextSelection(caret: 4)])
        XCTAssertEqual(merged, [TextSelection(anchor: 6, head: 2)])
    }

    // MARK: 编辑

    func testInsertAtEveryCaret() {
        let text = "ab\ncd\nef"
        let edit = MultiCursor.insert("X", at: carets(1, 4, 8))
        XCTAssertEqual(apply(edit, to: text), "aXb\ncXd\nefX")
        XCTAssertEqual(heads(edit.selections), [2, 6, 11])
    }

    func testInsertReplacesSelections() {
        let text = "foo bar foo"
        let edit = MultiCursor.insert("qux", at: [TextSelection(range: NSRange(location: 0, length: 3)), TextSelection(range: NSRange(location: 8, length: 3))])
        XCTAssertEqual(apply(edit, to: text), "qux bar qux")
        XCTAssertEqual(heads(edit.selections), [3, 11])
    }

    func testInsertDifferentTextPerCaret() {
        let edit = MultiCursor.insert(["1", "22", "333"], at: carets(0, 2, 4))
        XCTAssertEqual(apply(edit, to: "a\nb\nc"), "1a\n22b\n333c")
        XCTAssertEqual(heads(edit.selections), [1, 5, 10])
    }

    func testInsertCJKAndEmoji() {
        let text = "中文\n文字"
        let edit = MultiCursor.insert("😀", at: carets(1, 4))
        XCTAssertEqual(apply(edit, to: text), "中😀文\n文😀字")
        XCTAssertEqual(heads(edit.selections), [3, 8])
    }

    func testNewlineKeepsEachLinesIndent() {
        let text = "    a\n\tb"
        let edit = MultiCursor.insertNewline(text as NSString, at: carets(5, 8))
        XCTAssertEqual(apply(edit, to: text), "    a\n    \n\tb\n\t")
        XCTAssertEqual(heads(edit.selections), [10, 15])
    }

    func testDeleteBackward() {
        let text = "abc\ndef"
        let edit = MultiCursor.deleteBackward(text as NSString, at: carets(2, 6))!
        XCTAssertEqual(apply(edit, to: text), "ac\ndf")
        XCTAssertEqual(heads(edit.selections), [1, 4])
    }

    func testDeleteBackwardRemovesWholeEmoji() {
        let text = "a👍🏽b\nc😀d"
        let ns = text as NSString
        let first = ns.range(of: "b").location
        let second = ns.range(of: "d").location
        let edit = MultiCursor.deleteBackward(ns, at: carets(first, second))!
        XCTAssertEqual(apply(edit, to: text), "ab\ncd")
        XCTAssertEqual(heads(edit.selections), [1, 4])
    }

    func testDeleteBackwardAtStartIsSkipped() {
        let text = "ab\ncd"
        XCTAssertNil(MultiCursor.deleteBackward(text as NSString, at: carets(0)))
        let edit = MultiCursor.deleteBackward(text as NSString, at: carets(0, 4))!
        XCTAssertEqual(apply(edit, to: text), "ab\nd")
        XCTAssertEqual(heads(edit.selections), [0, 3])
    }

    func testAdjacentCaretsDeleteSameCharacterOnce() {
        // 两个光标删同一处时重叠合并，不会多删
        let edit = MultiCursor.makeEdit(ranges: [NSRange(location: 1, length: 1), NSRange(location: 1, length: 2)], strings: ["", ""])
        XCTAssertEqual(apply(edit, to: "abcd"), "ad")
        XCTAssertEqual(heads(edit.selections), [1])
    }

    func testDeleteForwardAndSelections() {
        let text = "abc def"
        let edit = MultiCursor.deleteForward(text as NSString, at: [TextSelection(caret: 0), TextSelection(range: NSRange(location: 4, length: 2))])!
        XCTAssertEqual(apply(edit, to: text), "bc f")
        XCTAssertEqual(heads(edit.selections), [0, 3])
    }

    func testDeleteWordBackwardAndToLineStart() {
        let text = "let foo = bar\nvar baz"
        let ns = text as NSString
        var edit = MultiCursor.deleteWordBackward(ns, at: carets(7, 21))!
        XCTAssertEqual(apply(edit, to: text), "let  = bar\nvar ")
        edit = MultiCursor.deleteToLineStart(ns, at: carets(7, 14))!
        XCTAssertEqual(apply(edit, to: text), " = barvar baz")
    }

    // MARK: 移动

    func testMoveLeftRightByComposedCharacter() {
        let text = "a😀b" as NSString
        var selections = MultiCursor.move(carets(1), .right, in: text, extending: false)
        XCTAssertEqual(heads(selections), [3])
        selections = MultiCursor.move(selections, .left, in: text, extending: false)
        XCTAssertEqual(heads(selections), [1])
    }

    func testMoveCollapsesSelections() {
        let text = "hello world" as NSString
        let selection = [TextSelection(anchor: 2, head: 5)]
        XCTAssertEqual(MultiCursor.move(selection, .left, in: text, extending: false), carets(2))
        XCTAssertEqual(MultiCursor.move(selection, .right, in: text, extending: false), carets(5))
    }

    func testExtendSelectionKeepsAnchor() {
        let text = "abcdef" as NSString
        let selections = MultiCursor.move([TextSelection(caret: 2)], .right, in: text, extending: true)
        XCTAssertEqual(selections, [TextSelection(anchor: 2, head: 3)])
        let back = MultiCursor.move(selections, .left, in: text, extending: true)
        XCTAssertEqual(MultiCursor.move(back, .left, in: text, extending: true), [TextSelection(anchor: 2, head: 1)])
    }

    func testMovingCaretsMerge() {
        let text = "abc" as NSString
        XCTAssertEqual(MultiCursor.move(carets(0, 1), .left, in: text, extending: false), carets(0))
    }

    func testMoveUpDownKeepsGoalColumn() {
        let text = "abcdef\nab\nabcdef" as NSString
        var selections = MultiCursor.move(carets(5), .down, in: text, extending: false)
        XCTAssertEqual(heads(selections), [9])
        selections = MultiCursor.move(selections, .down, in: text, extending: false)
        XCTAssertEqual(heads(selections), [15])
    }

    func testMoveDownUsesDisplayColumnsForCJK() {
        // 「中文」占 4 列，下一行第 4 列在 "abcd" 之后
        let text = "中文x\nabcdef" as NSString
        let selections = MultiCursor.move(carets(2), .down, in: text, extending: false)
        XCTAssertEqual(heads(selections), [4 + 4])
        let up = MultiCursor.move(carets(4 + 3), .up, in: text, extending: false)
        // 第 3 列落在「文」中间，取它前面
        XCTAssertEqual(heads(up), [1])
    }

    func testMoveUpOnFirstLineGoesToStart() {
        let text = "abc\ndef" as NSString
        XCTAssertEqual(heads(MultiCursor.move(carets(2, 5), .up, in: text, extending: false)), [0, 1])
        XCTAssertEqual(heads(MultiCursor.move(carets(2, 5), .down, in: text, extending: false)), [6, 7])
    }

    func testMoveWordAndLineEnds() {
        let text = "  foo.bar baz\nqux" as NSString
        XCTAssertEqual(heads(MultiCursor.move(carets(0), .wordRight, in: text, extending: false)), [5])
        XCTAssertEqual(heads(MultiCursor.move(carets(9), .wordLeft, in: text, extending: false)), [6])
        XCTAssertEqual(heads(MultiCursor.move(carets(7, 15), .lineEnd, in: text, extending: false)), [13, 17])
        // 行首：先到第一个非空白，再到第 0 列
        let first = MultiCursor.move(carets(7), .lineStart, in: text, extending: false)
        XCTAssertEqual(heads(first), [2])
        XCTAssertEqual(heads(MultiCursor.move(first, .lineStart, in: text, extending: false)), [0])
    }

    // MARK: 添加光标、拆分、列选择

    func testAddCursorBelowAndAbove() {
        let text = "abcd\nab\nabcd" as NSString
        var selections = MultiCursor.addCursor(carets(3), below: true, in: text)
        XCTAssertEqual(heads(selections), [3, 7])
        selections = MultiCursor.addCursor(selections, below: true, in: text)
        // 经过短行后仍按原来的第 3 列
        XCTAssertEqual(heads(selections), [3, 7, 11])
        XCTAssertEqual(MultiCursor.addCursor(selections, below: true, in: text), selections)
        XCTAssertEqual(heads(MultiCursor.addCursor(carets(11), below: false, in: text)), [7, 11])
    }

    func testAddCursorWithTabsAndCJK() {
        let text = "\tx\n中文字" as NSString
        // 制表符宽 4，"x" 在第 4 列；下一行第 4 列在「中文」之后
        let selections = MultiCursor.addCursor(carets(1), below: true, in: text, tabWidth: 4)
        XCTAssertEqual(heads(selections), [1, 5])
    }

    func testSplitIntoLines() {
        let text = "one\ntwo\n\nfour\n" as NSString
        let split = MultiCursor.splitIntoLines([TextSelection(range: NSRange(location: 1, length: 13))], in: text)
        XCTAssertEqual(split.map(\.range), [
            NSRange(location: 1, length: 2), NSRange(location: 4, length: 3),
            NSRange(location: 8, length: 0), NSRange(location: 9, length: 4),
        ])
        // 选区刚好停在下一行行首时不包括那一行
        let toLineStart = MultiCursor.splitIntoLines([TextSelection(range: NSRange(location: 0, length: 4))], in: text)
        XCTAssertEqual(toLineStart.map(\.range), [NSRange(location: 0, length: 3)])
    }

    func testColumnSelection() {
        let text = "abcdef\nab\nabcdef" as NSString
        let selections = MultiCursor.columnSelection(in: text, anchorLine: 2, anchorColumn: 1,
                                                     headLine: 12, headColumn: 4)
        XCTAssertEqual(selections.map(\.range), [
            NSRange(location: 1, length: 3), NSRange(location: 8, length: 1), NSRange(location: 11, length: 3),
        ])
        // 宽度为 0 的列选择：每行一个光标，短行放在行尾
        let carets = MultiCursor.columnSelection(in: text, anchorLine: 16, anchorColumn: 5,
                                                 headLine: 0, headColumn: 5)
        XCTAssertEqual(carets.map(\.range), [
            NSRange(location: 5, length: 0), NSRange(location: 9, length: 0), NSRange(location: 15, length: 0),
        ])
        // 文末是空行时也能选到
        let trailing = MultiCursor.columnSelection(in: "ab\n" as NSString, anchorLine: 0, anchorColumn: 1, headLine: 3, headColumn: 1)
        XCTAssertEqual(trailing.map(\.range), [NSRange(location: 1, length: 0), NSRange(location: 3, length: 0)])
    }

    // MARK: ⌘D

    func testWordRange() {
        let text = "let fooBar = 中文 1" as NSString
        XCTAssertEqual(MultiCursor.wordRange(at: 5, in: text), NSRange(location: 4, length: 6))
        XCTAssertEqual(MultiCursor.wordRange(at: 10, in: text), NSRange(location: 4, length: 6))
        XCTAssertEqual(MultiCursor.wordRange(at: 14, in: text), NSRange(location: 13, length: 2))
        XCTAssertNil(MultiCursor.wordRange(at: 12, in: text))
    }

    func testNextOccurrenceWrapsAndSkipsSelected() {
        let text = "foo food foo\nfoo" as NSString
        let first = NSRange(location: 0, length: 3)
        let second = MultiCursor.nextOccurrence(of: "foo", in: text, after: 3, excluding: [first], wholeWord: true)
        XCTAssertEqual(second, NSRange(location: 9, length: 3))
        let third = MultiCursor.nextOccurrence(of: "foo", in: text, after: 12, excluding: [first, second!], wholeWord: true)
        XCTAssertEqual(third, NSRange(location: 13, length: 3))
        let wrapped = MultiCursor.nextOccurrence(of: "foo", in: text, after: 16, excluding: [first, second!, third!], wholeWord: true)
        XCTAssertNil(wrapped)
        // 不要求整词时 food 里的 foo 也算
        XCTAssertEqual(MultiCursor.nextOccurrence(of: "foo", in: text, after: 3, excluding: [first], wholeWord: false),
                       NSRange(location: 4, length: 3))
        // 绕回开头
        XCTAssertEqual(MultiCursor.nextOccurrence(of: "foo", in: text, after: 13, excluding: [NSRange(location: 13, length: 3)], wholeWord: true),
                       first)
    }

    // MARK: 显示列

    func testDisplayWidth() {
        XCTAssertEqual(MultiCursor.displayWidth(of: "a"), 1)
        XCTAssertEqual(MultiCursor.displayWidth(of: "中"), 2)
        XCTAssertEqual(MultiCursor.displayWidth(of: "ｶ"), 1)
        XCTAssertEqual(MultiCursor.displayWidth(of: "Ａ"), 2)
        XCTAssertEqual(MultiCursor.displayWidth(of: "😀"), 2)
        XCTAssertEqual(MultiCursor.displayWidth(of: "👍🏽"), 2)
        XCTAssertEqual(MultiCursor.displayColumn(of: 3, in: "a\t中b" as NSString, tabWidth: 4), 6)
    }

    // MARK: 区间跟踪

    func testRangeTracking() {
        typealias Change = RangeTracking.Change
        let range = NSRange(location: 10, length: 5)
        // 之前插入：后移
        XCTAssertEqual(RangeTracking.adjust(range, for: [Change(range: NSRange(location: 2, length: 0), newLength: 3)], growsAtEdges: false),
                       NSRange(location: 13, length: 5))
        // 之后编辑：不动
        XCTAssertEqual(RangeTracking.adjust(range, for: [Change(range: NSRange(location: 20, length: 2), newLength: 0)], growsAtEdges: true), range)
        // 内部插入：变长
        XCTAssertEqual(RangeTracking.adjust(range, for: [Change(range: NSRange(location: 12, length: 0), newLength: 2)], growsAtEdges: false),
                       NSRange(location: 10, length: 7))
        // 紧贴两端的插入：正在编辑的区间变长，其他的往后推或不动
        XCTAssertEqual(RangeTracking.adjust(range, for: [Change(range: NSRange(location: 15, length: 0), newLength: 1)], growsAtEdges: true),
                       NSRange(location: 10, length: 6))
        XCTAssertEqual(RangeTracking.adjust(range, for: [Change(range: NSRange(location: 15, length: 0), newLength: 1)], growsAtEdges: false), range)
        XCTAssertEqual(RangeTracking.adjust(range, for: [Change(range: NSRange(location: 10, length: 0), newLength: 1)], growsAtEdges: false),
                       NSRange(location: 11, length: 5))
        // 整个被替换：变成新文本
        XCTAssertEqual(RangeTracking.adjust(range, for: [Change(range: range, newLength: 2)], growsAtEdges: true),
                       NSRange(location: 10, length: 2))
        // 空区间（$1）里输入
        XCTAssertEqual(RangeTracking.adjust(NSRange(location: 4, length: 0), for: [Change(range: NSRange(location: 4, length: 0), newLength: 3)], growsAtEdges: true),
                       NSRange(location: 4, length: 3))
        // 部分重叠
        XCTAssertEqual(RangeTracking.adjust(range, for: [Change(range: NSRange(location: 8, length: 4), newLength: 1)], growsAtEdges: false),
                       NSRange(location: 9, length: 3))
        XCTAssertEqual(RangeTracking.adjust(range, for: [Change(range: NSRange(location: 13, length: 4), newLength: 0)], growsAtEdges: false),
                       NSRange(location: 10, length: 3))
        // 一次编辑多处（镜像占位符），坐标基于编辑前
        XCTAssertEqual(RangeTracking.adjust(range, for: [
            Change(range: NSRange(location: 0, length: 0), newLength: 1),
            Change(range: NSRange(location: 12, length: 0), newLength: 1),
        ], growsAtEdges: true), NSRange(location: 11, length: 6))
    }

    func testSubwordBoundaries() {
        let text = "parseHTMLDocument_v2 = x.y" as NSString
        var forward: [Int] = [], location = 0
        while location < text.length {
            location = MultiCursor.subwordBoundary(text, from: location, forward: true)
            forward.append(location)
        }
        XCTAssertEqual(forward, [5, 9, 17, 19, 20, 22, 24, 25, 26])
        var backward: [Int] = []
        location = text.length
        while location > 0 {
            location = MultiCursor.subwordBoundary(text, from: location, forward: false)
            backward.append(location)
        }
        XCTAssertEqual(backward, [25, 24, 23, 21, 19, 18, 9, 5, 0])
    }

    func testSubwordMoveExtendsSelection() {
        let text = "fooBar" as NSString
        let moved = MultiCursor.move([TextSelection(caret: 0)], .subwordRight, in: text, extending: true)
        XCTAssertEqual(moved.map(\.range), [NSRange(location: 0, length: 3)])
    }

    /// 按词 / 子词来回走一遍，收集所有落点
    private func stops(_ text: NSString, _ step: (NSString, Int, Bool) -> Int) -> (forward: [Int], backward: [Int]) {
        var forward: [Int] = [], backward: [Int] = []
        var location = 0
        while location < text.length { location = step(text, location, true); forward.append(location) }
        while location > 0 { location = step(text, location, false); backward.append(location) }
        return (forward, backward)
    }

    func testWordMovesStepOverComposedCharacters() {
        // ❤️ = U+2764 U+FE0F；🇯🇵 两个区域指示符；👨‍👩‍👧 ZWJ 序列；-́ 是符号 + 组合符号
        let text = "a ❤️ 🇯🇵🇯🇵 👨‍👩‍👧 x-\u{301}y" as NSString
        let valid = Set((0...text.length).filter { $0 == text.length || text.rangeOfComposedCharacterSequence(at: $0).location == $0 })
        for step in [MultiCursor.wordBoundary, MultiCursor.subwordBoundary] as [(NSString, Int, Bool) -> Int] {
            let (forward, backward) = stops(text, step)
            XCTAssertTrue(Set(forward + backward).isSubset(of: valid), "\(forward) \(backward)")
        }
        let words = stops(text, MultiCursor.wordBoundary)
        let heart = text.range(of: "❤️")
        XCTAssertTrue(words.forward.contains(NSMaxRange(heart)))
        XCTAssertTrue(words.backward.contains(heart.location))
    }
}
