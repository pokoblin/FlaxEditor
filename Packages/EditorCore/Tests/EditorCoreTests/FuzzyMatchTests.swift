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

    func testFallsBackWhenBoundaryPreferenceSkipsTooFar() throws {
        // 偏向词首会把 s 配到 `_s`，后面就没有 t 了；应退回普通子序列匹配
        let result = try XCTUnwrap(FuzzyMatch.score(query: "tst", path: "src/test_s.go"))
        XCTAssertEqual(result.indices, [4, 6, 7])
        XCTAssertNotNil(FuzzyMatch.match(Array("tst"), in: Array("test_s.go")))
        // 词首匹配仍然优先，分数更高
        let boundary = try XCTUnwrap(FuzzyMatch.score(query: "ts", path: "test_s.go"))
        XCTAssertEqual(boundary.indices, [0, 5])
    }
}
