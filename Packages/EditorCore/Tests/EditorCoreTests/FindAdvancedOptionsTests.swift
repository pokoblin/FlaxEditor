import XCTest
@testable import EditorCore

final class FindAdvancedOptionsTests: XCTestCase {
    private func count(_ query: String, in text: String, _ options: FindOptions) throws -> Int {
        let regex = try TextSearch.regex(pattern: query, options: options)
        return regex.numberOfMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
    }

    func testCanonicalEquivalenceUnlessLiteral() throws {
        let text = "cafe\u{301} café"
        XCTAssertEqual(try count("café", in: text, FindOptions()), 2)
        XCTAssertEqual(try count("café", in: text, FindOptions(isLiteral: true)), 1)
    }

    func testIgnoreDiacritics() throws {
        let text = "Köln koln Koln ko\u{308}ln"
        XCTAssertEqual(try count("koln", in: text, FindOptions()), 2)
        XCTAssertEqual(try count("koln", in: text, FindOptions(ignoresDiacritics: true)), 4)
        XCTAssertEqual(try count("köln", in: text, FindOptions(ignoresDiacritics: true)), 4)
    }

    func testIgnoreWidth() throws {
        let text = "ＡＢＣ abc ABC"
        XCTAssertEqual(try count("abc", in: text, FindOptions()), 2)
        XCTAssertEqual(try count("abc", in: text, FindOptions(ignoresWidth: true)), 3)
        XCTAssertEqual(try count("ａｂｃ", in: text, FindOptions(ignoresWidth: true)), 3)
    }

    func testAnchorsAndUnicodeBoundaries() throws {
        let text = "a\na"
        XCTAssertEqual(try count("^a$", in: text, FindOptions(usesRegex: true)), 2)
        XCTAssertEqual(try count("^a$", in: text, FindOptions(usesRegex: true, anchorsMatchLines: false)), 0)
        XCTAssertNoThrow(try TextSearch.regex(pattern: "\\bx\\b", options: FindOptions(usesRegex: true, usesUnicodeWordBoundaries: true)))
    }

    func testUnescapeReplacement() throws {
        let text = "a b"
        for (unescapes, expected) in [(true, "a\nb"), (false, "a\\nb")] {
            let options = FindOptions(usesRegex: true, unescapesReplacement: unescapes)
            let regex = try TextSearch.regex(pattern: " ", options: options)
            let items = TextSearch.replacements(in: text, regex: regex, template: TextSearch.template(for: "\\n", options: options))
            XCTAssertEqual(TextSearch.apply(items, to: text), expected)
        }
    }
}
