import XCTest
@testable import EditorCore

final class TextSearchReplaceTests: XCTestCase {
    func testReplaceAllWithRegexGroups() throws {
        let options = FindOptions(usesRegex: true, ignoresCase: false)
        let regex = try TextSearch.regex(pattern: "(\\w+)=(\\d+)", options: options)
        let text = "a=1\nb=22\nc=x"
        let items = TextSearch.replacements(in: text, regex: regex, template: TextSearch.template(for: "$2:$1", options: options))
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(TextSearch.apply(items, to: text), "1:a\n22:b\nc=x")
    }

    func testWholeWordAndCase() throws {
        let options = FindOptions(usesRegex: false, ignoresCase: false, wholeWord: true)
        let regex = try TextSearch.regex(pattern: "cat", options: options)
        let text = "cat Cat concat cat."
        let items = TextSearch.replacements(in: text, regex: regex, template: TextSearch.template(for: "$dog", options: options))
        XCTAssertEqual(TextSearch.apply(items, to: text), "$dog Cat concat $dog.")
    }

    func testOnlyAndExcluding() throws {
        let regex = try TextSearch.regex(pattern: "x", options: FindOptions())
        let text = "x x x"
        let template = TextSearch.template(for: "y", options: FindOptions())
        let only = TextSearch.replacements(in: text, regex: regex, template: template,
                                           only: [NSRange(location: 0, length: 1), NSRange(location: 4, length: 1)])
        XCTAssertEqual(TextSearch.apply(only, to: text), "y x y")
        let excluded = TextSearch.replacements(in: text, regex: regex, template: template,
                                               excluding: [NSRange(location: 2, length: 1)])
        XCTAssertEqual(TextSearch.apply(excluded, to: text), "y x y")
    }
}
