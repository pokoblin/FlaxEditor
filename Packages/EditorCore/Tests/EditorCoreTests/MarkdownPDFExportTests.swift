import XCTest
@testable import EditorCore

final class MarkdownPDFExportTests: XCTestCase {
    func testOutlineParentsNestByLevel() {
        // h1, h2, h3, h2, h1, h3（跳级挂到最近的上级）, h2
        XCTAssertEqual(MarkdownPDFExport.outlineParents(levels: [1, 2, 3, 2, 1, 3, 2]), [nil, 0, 1, 0, nil, 4, 4])
        XCTAssertEqual(MarkdownPDFExport.outlineParents(levels: [2, 2, 1]), [nil, nil, nil])
        XCTAssertEqual(MarkdownPDFExport.outlineParents(levels: []), [])
    }

    func testLocateHeadingsInOrderAcrossPages() {
        let pages = ["Intro\nbody text Setup", "more\nSetup\nUsage of it", "Usage"]
        let found = MarkdownPDFExport.locateHeadings(["Intro", "Setup", "Usage", "Usage"], inPages: pages)
        XCTAssertEqual(found.map { $0?.page }, [0, 0, 1, 2])
        XCTAssertEqual(found[1]?.range, NSRange(location: 16, length: 5))
        XCTAssertEqual(found[3]?.range, NSRange(location: 0, length: 5))
    }

    func testLocateHeadingsIgnoresWrapsAndCompatibilityForms() {
        // PDF 抽出的文字：折行处有换行，“一”变成康熙部首“⼀”
        let pages = ["前言\n第⼀章 很长的标题\n折行之后"]
        let found = MarkdownPDFExport.locateHeadings(["第一章 很长的标题折行之后"], inPages: pages)
        let text = pages[0] as NSString
        XCTAssertEqual(found.first??.page, 0)
        XCTAssertEqual((found.first??.range).map { text.substring(with: $0) }, "第⼀章 很长的标题\n折行之后")
    }

    func testMissingHeadingDoesNotStopLaterOnes() {
        let found = MarkdownPDFExport.locateHeadings(["A", "Missing", "", "B"], inPages: ["A x", "B"])
        XCTAssertEqual(found.map { $0?.page }, [0, nil, nil, 1])
    }

    func testFontSizeFollowsPreviewZoom() {
        XCTAssertEqual(MarkdownPDFExport.fontSize(forZoom: 1), 11)
        XCTAssertEqual(MarkdownPDFExport.fontSize(forZoom: 1.25), 14)
        XCTAssertEqual(MarkdownPDFExport.fontSize(forZoom: 0.9), 10)
        XCTAssertEqual(MarkdownPDFExport.fontSize(forZoom: 1.1), 12)
        XCTAssertEqual(MarkdownPDFExport.fontSize(forZoom: 5), 22)
    }

    func testPrintCSSUsesChosenFontsAndSize() {
        let css = MarkdownPDFExport.printCSS(bodyFont: "Songti \"SC\"", codeFont: nil, fontSize: 10.5, contentHeight: 740)
        XCTAssertTrue(css.contains("--font-size: 10.5pt"))
        XCTAssertTrue(css.contains("font-family: \"Songti SC\", -apple-system"))
        XCTAssertTrue(css.contains("--code-font: ui-monospace"))
        XCTAssertTrue(css.contains("max-height: 736pt"))
        XCTAssertTrue(MarkdownPDFExport.printCSS(bodyFont: nil, codeFont: "Menlo", fontSize: 11, contentHeight: 700)
            .contains("--font-size: 11pt; --code-font: \"Menlo\", ui-monospace"))
    }
}
