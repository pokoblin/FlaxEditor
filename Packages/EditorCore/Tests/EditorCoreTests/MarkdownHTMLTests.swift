import XCTest
@testable import EditorCore
import EditorGrammars

final class MarkdownHTMLTests: XCTestCase {
    override class func setUp() { EditorGrammars.enable() }

    private func render(_ source: String, highlighter: MarkdownHTMLRenderer.CodeHighlighter? = nil) -> MarkdownPreviewContent {
        MarkdownHTMLRenderer(highlighter: highlighter).render(source)
    }

    func testBlocksCarrySourceLines() {
        let content = render("# Title\n\nFirst paragraph\nstill first.\n\n- a\n- b\n")
        XCTAssertFalse(content.isFlat)
        XCTAssertEqual(content.blocks.map(\.startLine), [0, 2, 5])
        XCTAssertEqual(content.blocks.map(\.endLine), [0, 3, 6])
        XCTAssertEqual(content.blocks[0].html, "<h1 id=\"title\" data-l=\"0\" data-le=\"0\">Title</h1>\n")
        XCTAssertEqual(content.blocks[1].html, "<p data-l=\"0\" data-le=\"1\">First paragraph\nstill first.</p>\n")
        // 块内行号相对块起始行：第二项在块的第 1 行
        XCTAssertTrue(content.blocks[2].html.contains("<li data-l=\"1\" data-le=\"1\">b</li>"), content.blocks[2].html)
    }

    func testIdenticalBlocksRenderIdenticallyWhereverTheyAre() {
        // 增量更新按块的 HTML 比较，所以块前面插入行不应让后面的块变样
        let before = render("para\n\n```swift\nlet a = 1\n```\n")
        let after = render("new\n\npara\n\n```swift\nlet a = 1\n```\n")
        XCTAssertEqual(before.blocks.last?.html, after.blocks.last?.html)
        XCTAssertEqual(after.blocks.last?.startLine, 4)
    }

    func testHTMLBlockMakesContentFlatWithAbsoluteLines() {
        let content = render("intro\n\n<details>\n<summary>More</summary>\n\nhidden **text**\n\n</details>\n")
        XCTAssertTrue(content.isFlat)
        XCTAssertTrue(content.bodyHTML.contains("<p data-l=\"5\" data-le=\"5\">hidden <strong>text</strong></p>"), content.bodyHTML)
        XCTAssertTrue(content.bodyHTML.contains("<details>"))
        XCTAssertFalse(content.bodyHTML.contains("fx-b"))
    }

    func testTightAndLooseLists() {
        let tight = render("- one\n- two\n").bodyHTML
        XCTAssertTrue(tight.contains(">one</li>"), tight)
        let loose = render("- one\n\n- two\n").bodyHTML
        XCTAssertTrue(loose.contains("<p data-l=\"0\" data-le=\"0\">one</p>"), loose)
    }

    func testTaskListOrderedStartAndEscaping() {
        let html = render("3. x < y & z\n4. [x] done\n\n- [ ] todo\n").bodyHTML
        XCTAssertTrue(html.contains("<ol start=\"3\""), html)
        XCTAssertTrue(html.contains("x &lt; y &amp; z"), html)
        XCTAssertTrue(html.contains("class=\"contains-task-list\""), html)
        XCTAssertTrue(html.contains("<input type=\"checkbox\" disabled> todo"), html)
    }

    func testTableAlignmentAndInlines() {
        let html = render("| a | b |\n|:-:|--:|\n| `c` | ~~d~~ |\n").bodyHTML
        XCTAssertTrue(html.contains("<th style=\"text-align: center\">a</th>"), html)
        XCTAssertTrue(html.contains("<td style=\"text-align: right\"><del>d</del></td>"), html)
        XCTAssertTrue(html.contains("<td style=\"text-align: center\"><code>c</code></td>"), html)
        XCTAssertTrue(html.contains("<tr data-l=\"2\" data-le=\"2\">"), html)
    }

    func testLinksImagesAndAutolinks() {
        let html = render("[doc](other.md \"T\") ![alt *x*](<img/a b.png>) see https://example.com/a_(b)). and www.apple.com\n").bodyHTML
        XCTAssertTrue(html.contains("<a href=\"other.md\" title=\"T\">doc</a>"), html)
        XCTAssertTrue(html.contains("<img src=\"img/a b.png\" alt=\"alt x\">"), html)
        XCTAssertTrue(html.contains("<a href=\"https://example.com/a_(b)\">https://example.com/a_(b)</a>)."), html)
        XCTAssertTrue(html.contains("<a href=\"http://www.apple.com\">www.apple.com</a>"), html)
    }

    func testHeadingSlugsAreUniqueAndGitHubLike() {
        var slugger = HeadingSlugger()
        XCTAssertEqual(slugger.slug("Hello, World!"), "hello-world")
        XCTAssertEqual(slugger.slug("Hello, World!"), "hello-world-1")
        XCTAssertEqual(slugger.slug("中文 标题"), "中文-标题")
        XCTAssertEqual(slugger.slug("a_b-c"), "a_b-c")
    }

    func testAlerts() {
        let html = render("> [!WARNING]\n> Be careful\n").bodyHTML
        XCTAssertTrue(html.contains("markdown-alert-warning"), html)
        XCTAssertTrue(html.contains("<p class=\"markdown-alert-title\">Warning</p>"), html)
        XCTAssertTrue(html.contains(">Be careful</p>"), html)
        XCTAssertFalse(html.contains("[!WARNING]"))
        let plain = render("> [!NOPE]\n> text\n").bodyHTML
        XCTAssertTrue(plain.contains("<blockquote"), plain)
    }

    func testCodeBlockUsesHighlighterAndCache() {
        var calls = 0
        let renderer = MarkdownHTMLRenderer { code, language in
            calls += 1
            XCTAssertEqual(language, "swift")
            return [SyntaxToken(range: NSRange(location: 0, length: 3), kind: .keyword)]
        }
        let source = "```swift title=\"x\"\nlet a = \"<b>\"\n```\n"
        let html = renderer.render(source).bodyHTML
        XCTAssertTrue(html.contains("<pre data-l=\"0\" data-le=\"2\"><code class=\"language-swift\"><span class=\"tk-keyword\">let</span> a = \"&lt;b&gt;\"</code></pre>"), html)
        _ = renderer.render("intro\n\n" + source)
        XCTAssertEqual(calls, 1)
    }

    func testTreeSitterCodeBlockHighlighting() throws {
        let tokens = try XCTUnwrap(CodeBlockHighlighting.tokens(code: "let a = 1 // c", language: "swift", usesTreeSitter: true))
        XCTAssertTrue(tokens.contains { $0.kind == .keyword && $0.range == NSRange(location: 0, length: 3) }, "\(tokens)")
        XCTAssertTrue(tokens.contains { $0.kind == .comment }, "\(tokens)")
        // 别名
        XCTAssertNotNil(CodeBlockHighlighting.tokens(code: "const x = 1", language: "js", usesTreeSitter: true))
        XCTAssertNil(CodeBlockHighlighting.tokens(code: "x", language: "no-such-language", usesTreeSitter: true))
    }

    func testThemeCSS() {
        let css = MarkdownPreviewPage.themeCSS(light: ["background": "#FFFFFF", "text": "#000000", "keyword": "#AA00AA"],
                                               dark: nil, codeFont: "Menlo", fontSize: 14)
        XCTAssertTrue(css.contains("color-scheme: light"))
        XCTAssertTrue(css.contains("--tk-keyword: #AA00AA"))
        XCTAssertTrue(css.contains("--code-font: Menlo; --font-size: 14px; --body-font: -apple-system"))
        let serif = MarkdownPreviewPage.themeCSS(light: [:], dark: nil, codeFont: "Menlo", fontSize: 16.5,
                                                 bodyFont: MarkdownPreviewPage.fontFamily("Songti SC", fallback: "serif"))
        XCTAssertTrue(serif.contains("--font-size: 16.5px; --body-font: \"Songti SC\", serif;"), serif)
        let both = MarkdownPreviewPage.themeCSS(light: ["background": "#FFFFFF"], dark: ["background": "#000000"], codeFont: "Menlo", fontSize: 13)
        XCTAssertTrue(both.contains("prefers-color-scheme: dark"))
    }

    func testZoomSteps() {
        XCTAssertEqual(MarkdownPreviewPage.zoom(from: 1, larger: true), 1.1)
        XCTAssertEqual(MarkdownPreviewPage.zoom(from: 1, larger: false), 0.9)
        // 不在级别上的比例（触控板捏合等）走到相邻的级别
        XCTAssertEqual(MarkdownPreviewPage.zoom(from: 1.3, larger: true), 1.5)
        XCTAssertEqual(MarkdownPreviewPage.zoom(from: 1.3, larger: false), 1.25)
        XCTAssertNil(MarkdownPreviewPage.zoom(from: 2, larger: true))
        XCTAssertNil(MarkdownPreviewPage.zoom(from: 0.5, larger: false))
    }

    func testPageBlocksRemoteImagesByDefault() {
        let page = MarkdownPreviewPage.html(body: "", themeCSS: "", allowsRemoteImages: false)
        XCTAssertTrue(page.contains("default-src 'none'; img-src flaxpreview: data:;"), page)
        XCTAssertFalse(page.contains("script-src"))
        let remote = MarkdownPreviewPage.html(body: "", themeCSS: "", allowsRemoteImages: true)
        XCTAssertTrue(remote.contains("img-src flaxpreview: data: https: http:;"))
    }
}
