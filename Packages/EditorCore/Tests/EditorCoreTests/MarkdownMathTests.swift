import XCTest
@testable import EditorCore

final class MarkdownMathTests: XCTestCase {
    func testInlineAndDollarsInProse() {
        let (text, formulas) = MarkdownMath.extract("Area $a_1 * b_2$ costs $5 and $10, `$x$` stays, \\$y$")
        XCTAssertEqual(formulas, [MarkdownMath.Formula(tex: "a_1 * b_2", display: false)])
        XCTAssertFalse(text.contains("a_1"))
        XCTAssertTrue(text.contains("$5 and $10"))
        XCTAssertTrue(text.contains("`$x$`"))
    }

    func testDisplayBlockKeepsLineCount() {
        let source = "intro\n\n$$\nx^2 + y_1\n$$\n\nafter"
        let (text, formulas) = MarkdownMath.extract(source)
        XCTAssertEqual(formulas, [MarkdownMath.Formula(tex: "x^2 + y_1", display: true)])
        XCTAssertEqual(text.split(separator: "\n", omittingEmptySubsequences: false).count,
                       source.split(separator: "\n", omittingEmptySubsequences: false).count)
    }

    func testFencedCodeUntouched() {
        let (_, formulas) = MarkdownMath.extract("```sh\necho $HOME $x$\n```\n$y$")
        XCTAssertEqual(formulas.map(\.tex), ["y"])
    }

    func testRendererOutputsMathAndMermaid() {
        let renderer = MarkdownHTMLRenderer()
        let html = renderer.render("Inline $a_b$ here\n\n$$\n\\frac{1}{2}\n$$\n\n```mermaid\ngraph TD; A-->B\n```\n\n```math\nE=mc^2\n```").bodyHTML
        XCTAssertTrue(html.contains("<span class=\"math-inline\">a_b</span>"), html)
        XCTAssertTrue(html.contains("<span class=\"math-display\">\\frac{1}{2}</span>"), html)
        XCTAssertTrue(html.contains("<pre class=\"mermaid\""), html)
        XCTAssertTrue(html.contains("A--&gt;B"), html)
        XCTAssertTrue(html.contains("class=\"math-display\"") && html.contains("E=mc^2"), html)
        XCTAssertFalse(html.contains("\u{E002}"))
    }
}
