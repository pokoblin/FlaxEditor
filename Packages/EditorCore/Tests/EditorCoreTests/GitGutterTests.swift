import XCTest
@testable import EditorCore

final class GitGutterTests: XCTestCase {
    private let base = "a\nb\nc\nd\ne\n"

    func testUnchanged() {
        XCTAssertTrue(GitGutter.marks(base: base, current: base).isEmpty)
    }

    func testLineEndingsOnly() {
        XCTAssertTrue(GitGutter.marks(base: base, current: base.replacingOccurrences(of: "\n", with: "\r\n")).isEmpty)
    }

    func testAdded() {
        let marks = GitGutter.marks(base: base, current: "a\nb\nX\nY\nc\nd\ne\n")
        XCTAssertEqual(marks.lines, [2: .added, 3: .added])
        XCTAssertEqual(marks.deletions, [])
    }

    func testModified() {
        let marks = GitGutter.marks(base: base, current: "a\nB\nc\nd\ne\n")
        XCTAssertEqual(marks.lines, [1: .modified])
        XCTAssertEqual(marks.deletions, [])
    }

    func testDeletedInMiddle() {
        let marks = GitGutter.marks(base: base, current: "a\nd\ne\n")
        XCTAssertEqual(marks.lines, [:])
        XCTAssertEqual(marks.deletions, [1])
    }

    func testDeletedAtStartAndEnd() {
        XCTAssertEqual(GitGutter.marks(base: base, current: "c\nd\ne\n").deletions, [0])
        XCTAssertEqual(GitGutter.marks(base: base, current: "a\nb\n").deletions, [2])
    }

    func testReplaceFewerLinesShowsOnlyModified() {
        let marks = GitGutter.marks(base: base, current: "a\nX\ne\n")
        XCTAssertEqual(marks.lines, [1: .modified])
        XCTAssertEqual(marks.deletions, [])
    }

    func testNewAndEmptyFiles() {
        XCTAssertEqual(GitGutter.marks(base: "", current: "x\ny\n").lines, [0: .added, 1: .added])
        XCTAssertEqual(GitGutter.marks(base: "x\n", current: "").deletions, [0])
    }

    func testStrongestKindForFoldedBlock() {
        let marks = GitGutterMarks(lines: [3: .added, 5: .modified], deletions: [8])
        XCTAssertEqual(marks.strongestKind(in: 1...4), .added)
        XCTAssertEqual(marks.strongestKind(in: 1...6), .modified)
        XCTAssertEqual(marks.strongestKind(in: 6...7), .deleted)
        XCTAssertNil(marks.strongestKind(in: 9...12))
    }
}

final class GitHunkTests: XCTestCase {
    private let base = "a\nb\nc\nd\ne\n"

    private func reverted(_ current: String, base: String? = nil, hunk index: Int = 0) -> String {
        let base = base ?? self.base
        let hunk = GitGutter.hunks(base: base, current: current)[index]
        let edit = GitGutter.revert(hunk, base: base, current: current)
        return (current as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
    }

    func testHunkRanges() {
        let hunks = GitGutter.hunks(base: base, current: "a\nX\nc\nd\nNEW\ne\n")
        XCTAssertEqual(hunks, [GitHunk(currentLines: 1..<2, baseLines: 1..<2), GitHunk(currentLines: 4..<5, baseLines: 4..<4)])
        XCTAssertEqual(hunks.map(\.kind), [.modified, .added])
        let deleted = GitGutter.hunks(base: base, current: "a\nd\ne\n")
        XCTAssertEqual(deleted, [GitHunk(currentLines: 1..<1, baseLines: 1..<3)])
        XCTAssertTrue(deleted[0].touches(line: 0))
        XCTAssertTrue(deleted[0].touches(line: 1))
        XCTAssertFalse(deleted[0].touches(line: 2))
    }

    func testRevertEachKind() {
        XCTAssertEqual(reverted("a\nX\nc\nd\ne\n"), base)
        XCTAssertEqual(reverted("a\nb\nNEW\nc\nd\ne\n"), base)
        XCTAssertEqual(reverted("a\nd\ne\n"), base)
        XCTAssertEqual(reverted("a\nb\nc\n"), base)
        XCTAssertEqual(reverted("NEW\na\nb\nc\nd\ne\n"), base)
    }

    func testRevertOnlyOneOfSeveral() {
        let current = "a\nX\nc\nd\nY\n"
        XCTAssertEqual(reverted(current, hunk: 1), "a\nX\nc\nd\ne\n")
        XCTAssertEqual(reverted(current, hunk: 0), "a\nb\nc\nd\nY\n")
    }

    func testRevertKeepsFinalNewlineRules() {
        // 末尾那一处改动：换行跟原文
        XCTAssertEqual(reverted("a\nb\nc\nd\nE", base: base), base)
        XCTAssertEqual(reverted("a\nb\nX\n", base: "a\nb\nc"), "a\nb\nc")
        // 删光了再还原
        XCTAssertEqual(reverted("", base: "x\ny\n"), "x\ny\n")
        // 全是新加的，还原成空
        XCTAssertEqual(reverted("x\ny\n", base: ""), "")
    }

    func testRevertAllAndMinimalEdit() {
        let edit = GitGutter.revertAll(base: base, current: "a\nb\nC\nd\ne\n")
        XCTAssertEqual(edit.range, NSRange(location: 4, length: 1))
        XCTAssertEqual(edit.replacement, "c")
        let emoji = GitGutter.minimalEdit(from: "x😀y", to: "x😃y")
        XCTAssertEqual(emoji.range, NSRange(location: 1, length: 2))
        XCTAssertEqual(emoji.replacement, "😃")
    }

    func testStatusParsing() {
        let output = " M src/a.swift\0?? new.txt\0A  added.swift\0AM both.swift\0R  to.swift\0from.swift\0 D gone.swift\0UU conflict.swift\0?? tmp/\0"
        let files = GitStatusParser.parse(output)
        XCTAssertEqual(files, ["src/a.swift": .modified, "new.txt": .untracked, "added.swift": .added, "both.swift": .modified,
                               "to.swift": .modified, "conflict.swift": .conflicted, "tmp/": .untracked])
        let directories = GitStatusParser.directories(of: ["a/b/c.txt": .untracked, "a/d.txt": .modified, "tmp/": .untracked])
        XCTAssertEqual(directories, ["a/b": .untracked, "a": .modified, "tmp": .untracked])
    }
}
