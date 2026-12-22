import XCTest
@testable import EditorCore

final class MarkdownImageTests: XCTestCase {
    func testRelativePath() {
        XCTAssertEqual(MarkdownImage.relativePath(from: "/a/b", to: "/a/b/assets/x.png"), "assets/x.png")
        XCTAssertEqual(MarkdownImage.relativePath(from: "/a/b/docs", to: "/a/b/img/x.png"), "../img/x.png")
        XCTAssertEqual(MarkdownImage.relativePath(from: "/a/b", to: "/a/b/x.png"), "x.png")
        XCTAssertEqual(MarkdownImage.relativePath(from: "/a/bc", to: "/a/b/x.png"), "../b/x.png")
    }

    func testLinkEscaping() {
        XCTAssertEqual(MarkdownImage.link(path: "assets/截图 1 (2).png", alt: "a[1]"), "![a\\[1\\]](assets/截图%201%20%282%29.png)")
        XCTAssertEqual(MarkdownImage.destination(for: "50%#a?.png"), "50%25%23a%3F.png")
        // 预览里要能解析回原来的图片
        XCTAssertTrue(MarkdownHTMLRenderer().render("![x](\(MarkdownImage.destination(for: "assets/a (b).png")))").bodyHTML.contains("assets/a%20%28b%29.png"))
    }

    func testUniqueName() {
        let taken: Set = ["a.png", "a-2.png", "b"]
        XCTAssertEqual(MarkdownImage.uniqueName("a.png", exists: taken.contains), "a-3.png")
        XCTAssertEqual(MarkdownImage.uniqueName("b", exists: taken.contains), "b-2")
        XCTAssertEqual(MarkdownImage.uniqueName("c.png", exists: taken.contains), "c.png")
    }
}
