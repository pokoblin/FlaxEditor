import XCTest
@testable import EditorCore

final class OpenRequestTests: XCTestCase {
    func testParse() {
        let fields = ["flaxopen 1", "wait", "/a b/c:d\n.txt", "42", "7", "/e", "", ""]
        let parsed = OpenRequest.parse(Data(fields.map { $0 + "\0" }.joined().utf8))
        XCTAssertEqual(parsed, OpenRequest(waits: true, items: [.init(path: "/a b/c:d\n.txt", line: 42, column: 7), .init(path: "/e")]))
    }

    func testRejectsOtherFiles() {
        for fields in [["hello"], ["flaxopen 1", ""], ["flaxopen 1", "", "relative", "", ""], ["flaxopen 1", "", "/a", ""]] {
            XCTAssertNil(OpenRequest.parse(Data(fields.map { $0 + "\0" }.joined().utf8)), "\(fields)")
        }
        XCTAssertNil(OpenRequest.parse(Data()))
    }
}
