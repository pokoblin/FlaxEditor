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
