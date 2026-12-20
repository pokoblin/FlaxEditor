import XCTest
@testable import EditorCore

final class SnippetTests: XCTestCase {
    private func texts(_ expanded: ExpandedSnippet, _ index: Int) -> [String] {
        let text = expanded.text as NSString
        return expanded.tabStops.first { $0.index == index }!.ranges.map { text.substring(with: $0) }
    }

    func testPlaceholdersAndOrder() {
        let expanded = SnippetParser.expand("for ${2:item} in ${1:items} {$0}")
        XCTAssertEqual(expanded.text, "for item in items {}")
        XCTAssertEqual(expanded.tabStops.map(\.index), [1, 2, 0])
        XCTAssertEqual(texts(expanded, 1), ["items"])
        XCTAssertEqual(texts(expanded, 2), ["item"])
        XCTAssertEqual(expanded.tabStops.last!.ranges, [NSRange(location: 19, length: 0)])
    }

    func testFinalPositionDefaultsToEnd() {
        let expanded = SnippetParser.expand("print($1)")
        XCTAssertEqual(expanded.tabStops.map(\.index), [1, 0])
        XCTAssertEqual(expanded.tabStops[1].ranges, [NSRange(location: 7, length: 0)])
    }

    func testMirroredPlaceholdersShareDefault() {
        let expanded = SnippetParser.expand("for (int $2 = 0; ${2:i} < n; $2++)")
        XCTAssertEqual(expanded.text, "for (int i = 0; i < n; i++)")
        XCTAssertEqual(texts(expanded, 2), ["i", "i", "i"])
    }

    func testNestedPlaceholders() {
        let expanded = SnippetParser.expand("func f() ${1:-> ${2:Void} }{}")
        XCTAssertEqual(expanded.text, "func f() -> Void {}")
        XCTAssertEqual(texts(expanded, 1), ["-> Void "])
        XCTAssertEqual(texts(expanded, 2), ["Void"])
    }

    func testIndentationOfContinuationLines() {
        let expanded = SnippetParser.expand("if x {\n\t$0\n}", indent: "    ", indentUnit: "  ")
        XCTAssertEqual(expanded.text, "if x {\n      \n    }")
        XCTAssertEqual(expanded.tabStops.last!.ranges, [NSRange(location: 13, length: 0)])
    }

    func testVariables() {
        let variables = ["SELECTION": "a\nb", "FILENAME": "main.swift"]
        let expanded = SnippetParser.expand("// ${FILENAME}\n${1:${SELECTION}} $CLIPBOARD|${CLIPBOARD:none}",
                                            indent: "\t", variables: variables)
        XCTAssertEqual(expanded.text, "// main.swift\n\ta\n\tb |none")
        XCTAssertEqual(texts(expanded, 1), ["a\n\tb"])
        // 选区里的制表符不换成缩进单位
        XCTAssertEqual(SnippetParser.expand("[${TM_SELECTED_TEXT}]", indentUnit: "  ", variables: ["SELECTION": "\tx"]).text, "[\tx]")
    }

    func testEscapesAndLiteralDollars() {
        let expanded = SnippetParser.expand("echo \\$HOME \\} \\\\ $@ ${ $1")
        XCTAssertEqual(expanded.text, "echo $HOME } \\ $@ ${ ")
        XCTAssertEqual(texts(expanded, 1), [""])
        // 默认文本里转义的 }
        XCTAssertEqual(SnippetParser.expand("${1:a\\}b}").text, "a}b")
    }

    func testOverflowingTabStopNumberIsLiteral() {
        let huge = "99999999999999999999"
        XCTAssertEqual(SnippetParser.expand("a $\(huge) b").text, "a $\(huge) b")
        XCTAssertEqual(SnippetParser.expand("a ${\(huge)} b").text, "a ${\(huge)} b")
        XCTAssertEqual(SnippetParser.expand("${\(huge):x}$1").text, "${\(huge):x}")
    }

    func testUnclosedPlaceholderIsLiteral() {
        XCTAssertEqual(SnippetParser.expand("${1:abc").text, "${1:abc")
        XCTAssertEqual(SnippetParser.expand("${1x}").text, "${1x}")
    }

    func testUTF16Offsets() {
        let expanded = SnippetParser.expand("😀${1:中文}")
        XCTAssertEqual(expanded.tabStops[0].ranges, [NSRange(location: 2, length: 2)])
    }

    // MARK: 片段文件

    func testDecodeFormats() throws {
        let json = """
        {"scope": "Swift", "snippets": [
          {"name": "a", "prefix": "aa", "body": ["x", "y"]},
          {"prefix": "bb", "scope": ["Python", "Go"], "body": "z"},
          {"prefix": "cc", "scope": "C, C++", "body": "w"}
        ]}
        """
        let snippets = try SnippetLibrary.decode(Data(json.utf8))
        XCTAssertEqual(snippets, [
            Snippet(name: "a", prefix: "aa", scope: ["Swift"], body: "x\ny"),
            Snippet(name: "bb", prefix: "bb", scope: ["Python", "Go"], body: "z"),
            Snippet(name: "cc", prefix: "cc", scope: ["C", "C++"], body: "w"),
        ])
        let list = try SnippetLibrary.decode(Data(#"[{"prefix": "p", "body": "q"}]"#.utf8))
        XCTAssertEqual(list, [Snippet(name: "p", prefix: "p", scope: nil, body: "q")])
    }

    func testMatchPrefix() {
        let library = SnippetLibrary(snippets: [
            Snippet(name: "for", prefix: "for", scope: ["Swift"], body: ""),
            Snippet(name: "forin", prefix: "forin", scope: ["Swift"], body: ""),
            Snippet(name: "date", prefix: "date", body: ""),
            Snippet(name: "py", prefix: "for", scope: ["Python"], body: "py"),
            Snippet(name: "arrow", prefix: "->", body: ""),
        ])
        XCTAssertEqual(library.match(textBeforeCaret: "    for", language: "Swift")?.name, "for")
        XCTAssertEqual(library.match(textBeforeCaret: "forin", language: "swift")?.name, "forin")
        XCTAssertNil(library.match(textBeforeCaret: "xfor", language: "Swift"))
        XCTAssertEqual(library.match(textBeforeCaret: "(for", language: "Swift")?.name, "for")
        XCTAssertEqual(library.match(textBeforeCaret: "for", language: "Python")?.name, "py")
        XCTAssertNil(library.match(textBeforeCaret: "for", language: nil))
        XCTAssertEqual(library.match(textBeforeCaret: "date", language: nil)?.name, "date")
        XCTAssertEqual(library.match(textBeforeCaret: "a->", language: nil)?.name, "arrow")
        XCTAssertEqual(library.snippets(for: "Swift").map(\.name), ["for", "forin", "arrow", "date"])
    }

    func testUserDirectoryOverridesBuiltIn() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data(#"{"scope": "Swift", "snippets": [{"name": "mine", "prefix": "guard", "body": "g"}]}"#.utf8)
            .write(to: directory.appendingPathComponent("mine.json"))
        try Data("not json".utf8).write(to: directory.appendingPathComponent("broken.json"))

        let library = SnippetLibrary.load(directories: [SnippetLibrary.builtInDirectory!, directory])
        XCTAssertEqual(library.match(textBeforeCaret: "guard", language: "Swift")?.name, "mine")
        XCTAssertEqual(library.errors.count, 1)
        XCTAssertTrue(library.errors[0].hasPrefix("broken.json"))
    }

    func testBuiltInSnippetsLoadAndExpand() {
        let library = SnippetLibrary.load(directories: [SnippetLibrary.builtInDirectory!])
        XCTAssertEqual(library.errors, [])
        XCTAssertGreaterThan(library.snippets.count, 40)
        let languages = Set(SyntaxDefinitions.all.map(\.name))
        for snippet in library.snippets {
            for language in snippet.scope ?? [] {
                XCTAssertTrue(languages.contains(language), "\(snippet.name) 的语言 \(language) 不存在")
            }
            let expanded = SnippetParser.expand(snippet.body, indent: "  ", variables: ["SELECTION": "sel", "DATE": "d", "TIME": "t"])
            XCTAssertFalse(expanded.text.contains("${"), "\(snippet.name) 展开后还有未解析的占位符：\(expanded.text)")
            XCTAssertEqual(expanded.tabStops.last?.index, 0)
            for stop in expanded.tabStops {
                for range in stop.ranges { XCTAssertLessThanOrEqual(NSMaxRange(range), (expanded.text as NSString).length) }
            }
        }
        XCTAssertNotNil(library.match(textBeforeCaret: "guard", language: "Swift"))
        XCTAssertNotNil(library.match(textBeforeCaret: "main", language: "Python"))
        XCTAssertNotNil(library.match(textBeforeCaret: "table", language: "Markdown"))
    }

    // MARK: 跳转会话

    func testSessionFollowsEditsAndMirrors() {
        // 片段插在文档第 10 个字符处
        let expanded = SnippetParser.expand("for (int ${1:i} = 0; $1 < ${2:n}; $1++) {$0}")
        var session = SnippetSession(expanded: expanded, offset: 10)
        XCTAssertTrue(session.hasPlaceholders)
        XCTAssertEqual(session.currentRanges, [NSRange(location: 19, length: 1), NSRange(location: 26, length: 1), NSRange(location: 33, length: 1)])

        // 三处同时把 i 换成 idx（多光标一次编辑）
        session.adjust(for: session.currentRanges.map { RangeTracking.Change(range: $0, newLength: 3) })
        XCTAssertEqual(session.currentRanges, [NSRange(location: 19, length: 3), NSRange(location: 28, length: 3), NSRange(location: 37, length: 3)])
        XCTAssertTrue(session.advance())
        // n 在第二个 idx 之后，被推后 4
        XCTAssertEqual(session.currentRanges, [NSRange(location: 34, length: 1)])
        XCTAssertTrue(session.contains(NSRange(location: 35, length: 0)))
        XCTAssertFalse(session.contains(NSRange(location: 36, length: 0)))
        XCTAssertTrue(session.advance())
        XCTAssertTrue(session.isAtEnd)
        XCTAssertFalse(session.advance())
        XCTAssertTrue(session.advance(backward: true))
        XCTAssertEqual(session.currentRanges, [NSRange(location: 34, length: 1)])
    }

    func testSessionTypingIntoEmptyPlaceholder() {
        var session = SnippetSession(expanded: SnippetParser.expand("f($1, $2)"), offset: 0)
        // 在空的 $1 里输入 "ab"，$2 被推后
        session.adjust(for: [RangeTracking.Change(range: NSRange(location: 2, length: 0), newLength: 2)])
        XCTAssertEqual(session.currentRanges, [NSRange(location: 2, length: 2)])
        _ = session.advance()
        XCTAssertEqual(session.currentRanges, [NSRange(location: 6, length: 0)])
    }
}
