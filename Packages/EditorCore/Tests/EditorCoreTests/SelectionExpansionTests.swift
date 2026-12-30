import XCTest
@testable import EditorCore
import EditorGrammars

final class SelectionExpansionTests: XCTestCase {
    override class func setUp() { EditorGrammars.enable() }

    private func steps(_ text: String, from range: NSRange, syntax: TreeSitterHighlightSession? = nil, count: Int) -> [String] {
        let string = text as NSString
        var current = range
        var results: [String] = []
        for _ in 0..<count {
            let syntaxRanges = syntax?.enclosingNodeRanges(of: current) ?? []
            guard let next = SelectionExpansion.expand(current, in: string, syntaxRanges: syntaxRanges) else { break }
            results.append(string.substring(with: next))
            current = next
        }
        return results
    }

    func testFallbackWordQuotesBracketsLineParagraph() {
        let text = "intro\n\nfoo(bar, \"hello world\")\nnext line\n\nend"
        let caret = (text as NSString).range(of: "world").location + 2
        XCTAssertEqual(steps(text, from: NSRange(location: caret, length: 0), count: 7), [
            "world",
            "hello world",
            "\"hello world\"",
            "bar, \"hello world\"",
            "(bar, \"hello world\")",
            "foo(bar, \"hello world\")",
            "foo(bar, \"hello world\")\nnext line",
        ])
    }

    func testApostropheIsNotAQuote() {
        let text = "say 'don't stop' now"
        let caret = (text as NSString).range(of: "stop").location
        XCTAssertEqual(steps(text, from: NSRange(location: caret, length: 0), count: 2), ["stop", "don't stop"])
    }

    func testWholeDocumentStops() {
        let text = "abc"
        XCTAssertEqual(steps(text, from: NSRange(location: 1, length: 0), count: 5), ["abc"])
    }

    func testTreeSitterNodes() throws {
        let text = "func f() {\n    let x = compute(a + b)\n}\n"
        let session = try XCTUnwrap(TreeSitterHighlightSession(grammar: "swift"))
        session.replace(with: text as NSString)
        let caret = (text as NSString).range(of: "a + b").location
        let result = steps(text, from: NSRange(location: caret, length: 0), syntax: session, count: 4)
        XCTAssertEqual(result.first, "a")
        XCTAssertTrue(result.contains("a + b"), "\(result)")
        XCTAssertTrue(result.contains("compute(a + b)"), "\(result)")
    }

    func testHistoryShrinksBack() {
        var history = SelectionExpansionHistory()
        let a = [NSRange(location: 5, length: 0)], b = [NSRange(location: 3, length: 4)], c = [NSRange(location: 0, length: 10)]
        history.record(from: a, to: b)
        history.record(from: b, to: c)
        XCTAssertEqual(history.shrink(current: c), b)
        XCTAssertEqual(history.shrink(current: b), a)
        XCTAssertNil(history.shrink(current: a))
        // 选区被别的操作改过：不再收缩
        history.record(from: a, to: b)
        XCTAssertNil(history.shrink(current: c))
    }
}
