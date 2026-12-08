import XCTest
@testable import EditorCore

final class LineDiffTests: XCTestCase {
    private func rows(_ a: String, _ b: String) -> [LineDiff.Row] {
        LineDiff.rows(old: LineDiff.lines(a), new: LineDiff.lines(b))
    }

    func testIdentical() {
        XCTAssertEqual(rows("a\nb\n", "a\nb\n").map(\.kind), [.same, .same])
    }

    func testChangeInsertDelete() {
        let result = rows("a\nb\nc\nd\n", "a\nB\nc\nx\nd\ne")
        XCTAssertEqual(result.map(\.kind), [.same, .changed, .same, .inserted, .same, .inserted])
        XCTAssertEqual(result[1], LineDiff.Row(kind: .changed, left: 1, right: 1))
        XCTAssertEqual(result[3], LineDiff.Row(kind: .inserted, left: nil, right: 3))
        XCTAssertEqual(result[5], LineDiff.Row(kind: .inserted, left: nil, right: 5))
        XCTAssertEqual(LineDiff.hunks(result), [1..<2, 3..<4, 5..<6])
    }

    func testDeletion() {
        let result = rows("a\nb\nc", "a\nc")
        XCTAssertEqual(result.map(\.kind), [.same, .deleted, .same])
        XCTAssertEqual(result[2], LineDiff.Row(kind: .same, left: 2, right: 1))
    }

    func testUnevenChangeBlock() {
        let result = rows("1\nx\ny\nz\n2", "1\nX\n2")
        XCTAssertEqual(result.map(\.kind), [.same, .changed, .deleted, .deleted, .same])
    }

    func testEmptySides() {
        XCTAssertEqual(rows("", "a\nb").map(\.kind), [.inserted, .inserted])
        XCTAssertEqual(rows("a", "").map(\.kind), [.deleted])
    }

    func testInlineChange() {
        let change = LineDiff.inlineChange(old: "let value = 1", new: "let value = 42")
        XCTAssertEqual(change.old, NSRange(location: 12, length: 1))
        XCTAssertEqual(change.new, NSRange(location: 12, length: 2))
    }
}
