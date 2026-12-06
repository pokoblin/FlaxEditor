import XCTest
@testable import EditorCore

final class FuzzyMatchTests: XCTestCase {
    func testFileNameMatchBeatsPathMatch() throws {
        let name = try XCTUnwrap(FuzzyMatch.score(query: "evc", path: "Editor/EditorViewController.swift"))
        let path = try XCTUnwrap(FuzzyMatch.score(query: "evc", path: "Editor/Views/cache.txt"))
        XCTAssertGreaterThan(name.score, path.score)
        XCTAssertEqual(name.indices, [7, 13, 17])
    }

    func testNoMatch() {
        XCTAssertNil(FuzzyMatch.score(query: "xyz", path: "README.md"))
    }

    func testChineseSubsequence() throws {
        let result = try XCTUnwrap(FuzzyMatch.match(Array("排序"), in: Array("文本 › 排序 › 升序")))
        XCTAssertEqual(result.indices.count, 2)
    }
}
