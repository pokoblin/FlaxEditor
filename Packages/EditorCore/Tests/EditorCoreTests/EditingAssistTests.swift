import XCTest
@testable import EditorCore

final class EditingAssistTests: XCTestCase {
    private let rules = EditingRules.standard
    private var python: EditingRules { SyntaxDefinitions.named("Python")!.editing }

    private func carets(_ locations: Int...) -> [TextSelection] { locations.map { TextSelection(caret: $0) } }

    private func apply(_ edit: MultiCursor.Edit?, to text: String) -> (String, [NSRange]) {
        guard let edit else { return (text, []) }
        let result = NSMutableString(string: text)
        for replacement in edit.replacements.reversed() {
            result.replaceCharacters(in: replacement.range, with: replacement.string)
        }
        return (result as String, edit.selections.map(\.range))
    }

    private func type(_ char: String, _ text: String, _ selections: [TextSelection], rules: EditingRules? = nil, unit: String = "    ") -> (String, [NSRange])? {
        guard let edit = TypingAssist.insert(char, in: text as NSString, at: selections, rules: rules ?? self.rules,
                                             autoPair: true, indentUnit: unit) else { return nil }
        return apply(edit, to: text)
    }

    // MARK: 自动补全

    func testOpeningBracketInsertsPair() {
        let (text, selections) = type("(", "foo", carets(3))!
        XCTAssertEqual(text, "foo()")
        XCTAssertEqual(selections, [NSRange(location: 4, length: 0)])
    }

    func testNoPairBeforeWord() {
        XCTAssertNil(type("(", "foo bar", carets(4)))
        // 右边是右括号、空白、逗号时补
        XCTAssertEqual(type("[", "f(, x)", carets(2))?.0, "f([], x)")
        XCTAssertEqual(type("{", "f()", carets(2))?.0, "f({})")
    }

    func testQuotes() {
        XCTAssertEqual(type("\"", "x = ", carets(4))?.0, "x = \"\"")
        // 词后面（如 don't）、词前面、转义后不补
        XCTAssertNil(type("'", "don", carets(3)))
        XCTAssertNil(type("\"", "x = abc", carets(4)))
        XCTAssertNil(type("\"", "\"a\\", carets(3)))
    }

    func testSkipClosingCharacter() {
        let (text, selections) = type(")", "foo()", carets(4))!
        XCTAssertEqual(text, "foo()")
        XCTAssertEqual(selections, [NSRange(location: 5, length: 0)])
        let (quoted, quoteSelection) = type("\"", "\"abc\"", carets(4))!
        XCTAssertEqual(quoted, "\"abc\"")
        XCTAssertEqual(quoteSelection, [NSRange(location: 5, length: 0)])
    }

    func testWrapSelection() {
        let (text, selections) = type("(", "a + b", [TextSelection(range: NSRange(location: 0, length: 5))])!
        XCTAssertEqual(text, "(a + b)")
        XCTAssertEqual(selections, [NSRange(location: 1, length: 5)])
        XCTAssertEqual(type("\"", "say hi", [TextSelection(range: NSRange(location: 4, length: 2))])?.0, "say \"hi\"")
    }

    func testSurroundIndependentOfAutoPair() {
        let selection = [TextSelection(range: NSRange(location: 0, length: 2))]
        // 关闭自动补全时仍包住选区；关闭包住时是普通输入
        let edit = TypingAssist.insert("`", in: "hi" as NSString, at: selection, rules: rules, autoPair: false, indentUnit: "\t")
        XCTAssertEqual(apply(edit, to: "hi").0, "`hi`")
        XCTAssertNil(TypingAssist.insert("(", in: "hi" as NSString, at: selection, rules: rules, autoPair: true, surround: false, indentUnit: "\t"))
        // 右括号、普通字符不包
        XCTAssertNil(type(")", "hi", selection))
        XCTAssertNil(type("*", "hi", selection))
    }

    func testMarkdownSurroundTwice() {
        let markdown = SyntaxDefinitions.named("Markdown")!.editing
        let (once, selections) = type("*", "a bold b", [TextSelection(range: NSRange(location: 2, length: 4))], rules: markdown)!
        XCTAssertEqual(once, "a *bold* b")
        let (twice, _) = type("*", once, selections.map { TextSelection(range: $0) }, rules: markdown)!
        XCTAssertEqual(twice, "a **bold** b")
        XCTAssertEqual(type("~", "x", [TextSelection(range: NSRange(location: 0, length: 1))], rules: markdown)?.0, "~x~")
        // 没有选区时 * 不自动补全
        XCTAssertNil(type("*", "a ", carets(2), rules: markdown))
        // 多光标各自包住
        let (multi, _) = type("_", "ab cd", [TextSelection(range: NSRange(location: 0, length: 2)), TextSelection(range: NSRange(location: 3, length: 2))], rules: markdown)!
        XCTAssertEqual(multi, "_ab_ _cd_")
    }

    func testPlainCharacterReturnsNil() {
        XCTAssertNil(type("a", "foo", carets(1)))
        // 关闭自动补全时括号也是普通输入
        XCTAssertNil(TypingAssist.insert("(", in: "x" as NSString, at: carets(1), rules: rules, autoPair: false, indentUnit: "\t"))
    }

    func testMultiCursorPairs() {
        // 一个光标补全、一个光标在词前不补，一次编辑
        let (text, selections) = type("(", "f\nf\ng", carets(1, 3, 4))!
        XCTAssertEqual(text, "f()\nf()\n(g")
        XCTAssertEqual(selections, [NSRange(location: 2, length: 0), NSRange(location: 6, length: 0), NSRange(location: 9, length: 0)])
    }

    func testLanguagePairs() {
        // Swift 没有 '' 配对，Markdown 有 ``
        let swift = SyntaxDefinitions.named("Swift")!.editing
        XCTAssertNil(type("'", "x ", carets(2), rules: swift))
        let markdown = SyntaxDefinitions.named("Markdown")!.editing
        XCTAssertEqual(type("`", "run ", carets(4), rules: markdown)?.0, "run ``")
    }

    func testBackspaceDeletesEmptyPair() {
        let edit = TypingAssist.deleteBackward(in: "f()\n[]x" as NSString, at: carets(2, 5), rules: rules)
        XCTAssertEqual(apply(edit, to: "f()\n[]x").0, "f\nx")
        XCTAssertNil(TypingAssist.deleteBackward(in: "f(a)" as NSString, at: carets(3), rules: rules))
        // 另一个光标照常删一个字符
        let mixed = TypingAssist.deleteBackward(in: "ab\n\"\"" as NSString, at: carets(2, 4), rules: rules)
        XCTAssertEqual(apply(mixed, to: "ab\n\"\"").0, "a\n")
    }

    // MARK: 缩进

    func testClosingBracketOutdents() {
        let (text, selections) = type("}", "if x {\n        ", carets(15))!
        XCTAssertEqual(text, "if x {\n    }")
        XCTAssertEqual(selections, [NSRange(location: 12, length: 0)])
        XCTAssertEqual(type("}", "\t\t", carets(2), unit: "\t")?.0, "\t}")
        // 行首不是只有空白时不减
        XCTAssertNil(type("}", "    x", carets(5)))
    }

    func testPythonDecreasePattern() {
        let text = "if x:\n    pass\n    else"
        let (result, _) = type(":", text, carets((text as NSString).length), rules: python)!
        XCTAssertEqual(result, "if x:\n    pass\nelse:")
        // 已经匹配过的行不再减
        XCTAssertNil(type(" ", "    else:", carets(9), rules: python))
    }

    func testNewlineIncreasesAfterOpener() {
        let edit = SmartIndent.newline(in: "    if x {" as NSString, at: carets(10), rules: rules, indentUnit: "    ")
        XCTAssertEqual(apply(edit, to: "    if x {").0, "    if x {\n        ")
    }

    func testNewlineBetweenPairExpands() {
        let text = "f({})"
        let edit = SmartIndent.newline(in: text as NSString, at: carets(3), rules: rules, indentUnit: "\t")
        let (result, selections) = apply(edit, to: text)
        XCTAssertEqual(result, "f({\n\t\n})")
        XCTAssertEqual(selections, [NSRange(location: 5, length: 0)])
    }

    func testNewlinePython() {
        let edit = SmartIndent.newline(in: "def f():  # x" as NSString, at: carets(13), rules: python, indentUnit: "    ")
        XCTAssertEqual(apply(edit, to: "def f():  # x").0, "def f():  # x\n    ")
        let plain = SmartIndent.newline(in: "  a" as NSString, at: carets(3), rules: python, indentUnit: "    ")
        XCTAssertEqual(apply(plain, to: "  a").0, "  a\n  ")
    }

    func testNewlineWithoutRulesKeepsIndent() {
        let edit = SmartIndent.newline(in: "  a {" as NSString, at: carets(5), rules: nil, indentUnit: "\t")
        XCTAssertEqual(apply(edit, to: "  a {").0, "  a {\n  ")
        let markdown = SyntaxDefinitions.named("Markdown")!.editing
        let md = SmartIndent.newline(in: "- a:" as NSString, at: carets(4), rules: markdown, indentUnit: "\t")
        XCTAssertEqual(apply(md, to: "- a:").0, "- a:\n")
    }

    func testNewlineMultiCursor() {
        let text = "a {\nb"
        let edit = SmartIndent.newline(in: text as NSString, at: carets(3, 5), rules: rules, indentUnit: "  ")
        let (result, selections) = apply(edit, to: text)
        XCTAssertEqual(result, "a {\n  \nb\n")
        XCTAssertEqual(selections, [NSRange(location: 6, length: 0), NSRange(location: 9, length: 0)])
    }

    // MARK: 括号匹配

    func testBracketMatch() {
        let text = "f(a[1], {b}) // )" as NSString
        XCTAssertEqual(BracketMatcher.match(in: text, caret: 2), BracketMatcher.Match(bracket: 1, partner: 11))
        XCTAssertEqual(BracketMatcher.match(in: text, caret: 12), BracketMatcher.Match(bracket: 11, partner: 1))
        XCTAssertEqual(BracketMatcher.match(in: text, caret: 3)?.partner, 5)
        XCTAssertNil(BracketMatcher.match(in: text, caret: 7))
        // 注释里的 ) 跳过；从注释里的括号出发只在注释内找
        let skip = [NSRange(location: 13, length: 4)]
        XCTAssertEqual(BracketMatcher.match(in: text, caret: 17, skipping: skip), BracketMatcher.Match(bracket: 16, partner: nil))
        let unbalanced = "f(\"(\"" as NSString
        XCTAssertEqual(BracketMatcher.match(in: unbalanced, caret: 2, skipping: [NSRange(location: 2, length: 3)])?.partner, nil)
    }

    func testBracketMatchLimit() {
        let text = ("(" + String(repeating: "x", count: 50) + ")") as NSString
        XCTAssertEqual(BracketMatcher.match(in: text, caret: 1, limit: 100)?.partner, 51)
        XCTAssertNil(BracketMatcher.match(in: text, caret: 1, limit: 10)?.partner)
    }

    func testEnclosingPair() {
        let text = "a(b[c d], e)" as NSString
        XCTAssertEqual(BracketMatcher.enclosingPair(of: NSRange(location: 5, length: 0), in: text).map { [$0.open, $0.close] }, [3, 7])
        XCTAssertEqual(BracketMatcher.enclosingPair(of: NSRange(location: 4, length: 3), in: text).map { [$0.open, $0.close] }, [3, 7])
        XCTAssertEqual(BracketMatcher.enclosingPair(of: NSRange(location: 3, length: 5), in: text).map { [$0.open, $0.close] }, [1, 11])
        XCTAssertNil(BracketMatcher.enclosingPair(of: NSRange(location: 0, length: 0), in: text))
    }

    // MARK: 折叠

    func testFoldRegionsBraces() {
        let text = "func a() {\n    x\n    if y {\n        z\n    }\n}\nlet b = [\n  1\n]\n" as NSString
        let regions = Folding.regions(in: text)
        let hidden = regions.map { text.substring(with: $0.range) }
        XCTAssertEqual(hidden, [
            "\n    x\n    if y {\n        z\n    }\n",
            "\n        z\n    ",
            "\n  1\n",
        ])
        XCTAssertEqual(regions.map(\.headerStart), [0, 17, 46])
    }

    func testFoldRegionsIndentation() {
        let text = "def f():\n    a\n\n    b\nc\n  d\n" as NSString
        let regions = Folding.regions(in: text)
        XCTAssertEqual(regions.map { text.substring(with: $0.range) }, ["\n    a\n\n    b", "\n  d"])
        XCTAssertEqual(regions.map(\.headerStart), [0, 22])
    }

    func testFoldRegionsSkipStringsAndInlineBraces() {
        // 字符串里的括号不算；开括号后面还有内容的不算括号块
        let text = "s = \"{\"\nf({\n  a\n}, {b})\n" as NSString
        let skip = [NSRange(location: 4, length: 3)]
        let regions = Folding.regions(in: text, skipping: skip)
        XCTAssertEqual(regions.map { text.substring(with: $0.range) }, ["\n  a\n"])
    }

    func testFoldSectionsByHeadingLevel() {
        let text = "# A\ntext\n\n## B\nb\n\n# C\nc\n\n" as NSString
        let headings = [(location: 2, level: 0), (location: 13, level: 1), (location: 20, level: 0)]
        let regions = Folding.sections(in: text, headings: headings)
        XCTAssertEqual(regions.map { text.substring(with: $0.range) }, ["\ntext\n\n## B\nb", "\nb", "\nc"])
        XCTAssertEqual(regions.map(\.headerStart), [0, 10, 18])
        // 标题下没有内容的不折叠
        XCTAssertEqual(Folding.sections(in: "# A\n\n# B\n", headings: [(0, 0), (5, 0)]), [])
    }

    func testFoldMergePrefersSections() {
        let base = [FoldRegion(headerStart: 0, range: NSRange(location: 3, length: 2)), FoldRegion(headerStart: 9, range: NSRange(location: 12, length: 4))]
        let preferred = [FoldRegion(headerStart: 0, range: NSRange(location: 3, length: 20))]
        XCTAssertEqual(Folding.merge(base, preferring: preferred), [preferred[0], base[1]])
    }

    func testFoldingPerformance() {
        let line = "    func x() {\n        let y = [1, 2]\n    }\n"
        let text = String(repeating: line, count: 25_000) as NSString // 约 1MB
        measure { _ = Folding.regions(in: text) }
    }

    func testFoldingChecksCancellationDuringBracketScan() {
        // 一行很长、没有括号：逐行阶段不检查，括号扫描阶段要定期检查
        let text = String(repeating: "a", count: 300_000) as NSString
        var calls = 0
        _ = Folding.regions(in: text, isCancelled: { calls += 1; return false })
        XCTAssertGreaterThanOrEqual(calls, 4)
        var cancelledAfter = 0
        let regions = Folding.regions(in: ("{\n" + String(repeating: "a", count: 300_000) + "\n}") as NSString,
                                      isCancelled: { cancelledAfter += 1; return cancelledAfter > 1 })
        XCTAssertEqual(regions, [])
    }
}
