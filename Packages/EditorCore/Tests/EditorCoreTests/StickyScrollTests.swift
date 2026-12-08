import XCTest
@testable import EditorCore

final class StickyScrollTests: XCTestCase {
    private let swift = """
    struct A {
        let x = 1
        func f() {
            if x > 0 {
                print(x)
                print(x)
            }
        }
    }
    """

    private func setup(_ text: String, syntax: String) -> (NSString, [StickyScroll.Block], LineIndex) {
        let string = text as NSString
        let definition = SyntaxDefinitions.named(syntax)!
        let tokens = definition.tokenize(text, in: NSRange(location: 0, length: string.length))
        let outline = definition.outline(text, tokens: tokens)
        var regions = Folding.regions(in: string, skipping: SyntaxDefinition.protectedRanges(tokens))
        let headings = outline.filter { $0.kind == "heading" }.map { (location: $0.range.location, level: $0.level) }
        if !headings.isEmpty { regions = Folding.merge(regions, preferring: Folding.sections(in: string, headings: headings)) }
        return (string, StickyScroll.blocks(regions: regions, outline: outline, in: string), LineIndex(string: string))
    }

    private func titles(_ blocks: [StickyScroll.Block], _ text: NSString) -> [String] {
        blocks.map { text.substring(with: text.lineRange(for: NSRange(location: $0.lineStart, length: 0))).trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    func testOnlyOutlineBlocksStick() {
        let (text, blocks, lines) = setup(swift, syntax: "Swift")
        // print(x) 所在第 5 行：if 块不算（不在大纲里）
        let chain = StickyScroll.chain(at: lines.start(ofLine: 4), in: blocks)
        XCTAssertEqual(titles(chain, text), ["struct A {", "func f() {"])
    }

    func testHeadersGrowWhileLinesBelowAreInside() {
        let (text, blocks, lines) = setup(swift, syntax: "Swift")
        // 顶端是第 3 行（func f）：固定 struct A，第 2 行看到的是 if，再加 func f
        let shown = StickyScroll.headers(blocks: blocks, maxCount: 5) { n in
            let line = 2 + n
            return line < lines.count ? lines.start(ofLine: line) : nil
        }
        XCTAssertEqual(titles(shown, text), ["struct A {", "func f() {"])
        // 快滚到 func f 收尾处：内层不再固定，再往下外层也不固定
        func visible(top: Int) -> [String] {
            titles(StickyScroll.headers(blocks: blocks, maxCount: 5) { n in
                top + n < lines.count ? lines.start(ofLine: top + n) : nil
            }, text)
        }
        XCTAssertEqual(visible(top: 6), ["struct A {"])
        XCTAssertEqual(visible(top: 7), [])
    }

    func testMarkdownHeadings() {
        let markdown = "# Title\n\nintro\n\n## Part\n\ntext\nmore\n\n## Next\n\nend\n"
        let (text, blocks, lines) = setup(markdown, syntax: "Markdown")
        XCTAssertEqual(titles(StickyScroll.chain(at: lines.start(ofLine: 6), in: blocks), text), ["# Title", "## Part"])
        XCTAssertEqual(titles(StickyScroll.chain(at: lines.start(ofLine: 11), in: blocks), text), ["# Title", "## Next"])
    }

    func testAllmanBraceShowsLineAbove() {
        let code = "void f()\n{\n    a();\n    b();\n}\n"
        let (text, blocks, lines) = setup(code, syntax: "C")
        XCTAssertEqual(titles(StickyScroll.chain(at: lines.start(ofLine: 3), in: blocks), text), ["void f()"])
    }
}
