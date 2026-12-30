import XCTest
@testable import EditorCore

/// 文本里的 | 光标写成 ‸，选区写成 «…»
private func parse(_ marked: String) -> (NSString, TextSelection) {
    let text = marked as NSString
    let caret = text.range(of: "‸")
    if caret.location != NSNotFound { return (text.replacingCharacters(in: caret, with: "") as NSString, TextSelection(caret: caret.location)) }
    let open = text.range(of: "«"), close = text.range(of: "»")
    let plain = marked.replacingOccurrences(of: "«", with: "").replacingOccurrences(of: "»", with: "")
    return (plain as NSString, TextSelection(anchor: open.location, head: close.location - 1))
}

private func show(_ edit: MultiCursor.Edit?, _ text: NSString) -> String? {
    guard let edit else { return nil }
    let result = NSMutableString(string: text)
    for r in edit.replacements.reversed() { result.replaceCharacters(in: r.range, with: r.string) }
    for selection in edit.selections.sorted(by: { $0.range.location > $1.range.location }) {
        if selection.isEmpty { result.insert("‸", at: selection.head); continue }
        result.insert("»", at: NSMaxRange(selection.range))
        result.insert("«", at: selection.range.location)
    }
    return result as String
}

final class MarkdownTableCellTests: XCTestCase {
    private func enter(_ marked: String) -> String? {
        let (text, selection) = parse(marked)
        return show(SmartIndent.newline(in: text, at: [selection], rules: nil, indentUnit: "\t", continuesLists: true, breaksTableCells: true), text)
    }

    func testBreaksInsideCell() {
        XCTAssertEqual(enter("| a | b |\n|---|---|\n| 1‸ | 2 |"), "| a | b |\n|---|---|\n| 1<br>‸ | 2 |")
        XCTAssertEqual(enter("| a‸ | b |\n|---|---|"), "| a<br>‸ | b |\n|---|---|")
        XCTAssertEqual(enter("a | b\n--|--\n1 | 2‸3"), "a | b\n--|--\n1 | 2<br>‸3")
        XCTAssertEqual(enter("| a |\n|---|\n| «12» |"), "| a |\n|---|\n| <br>‸ |")
    }

    func testNewlineAtRowEdges() {
        XCTAssertEqual(enter("| a |\n|---|\n| 1 |‸"), "| a |\n|---|\n| 1 |\n‸")
        XCTAssertEqual(enter("| a |\n|---|\n‸| 1 |"), "| a |\n|---|\n\n‸| 1 |")
        XCTAssertEqual(enter("| a |\n|--‸-|"), "| a |\n|--\n‸-|")
        // 还没写完的行
        XCTAssertEqual(enter("| a | b‸"), "| a | b\n‸")
        XCTAssertEqual(enter("| a | b |\n|---|---|\n| 1 | 2‸"), "| a | b |\n|---|---|\n| 1 | 2\n‸")
    }

    func testNotATable() {
        XCTAssertEqual(enter("x | y‸z"), "x | y\n‸z")
        XCTAssertEqual(enter("```\n| a |\n|---|\n| 1‸ |\n```"), "```\n| a |\n|---|\n| 1\n‸|\n```".replacingOccurrences(of: "\n‸|", with: "\n‸ |"))
        // 跨行选区
        XCTAssertFalse(enter("| a |\n|---|\n| «1 |\n| 2» |")!.contains("<br>"))
    }
}

final class MarkdownPasteTests: XCTestCase {
    private func paste(_ pasted: String, _ marked: String) -> String? {
        let (text, selection) = parse(marked)
        return MarkdownPaste.piece(for: pasted, in: text, at: selection.range).flatMap { show(MultiCursor.makeEdit(pieces: [$0]), text) }
    }

    func testLists() {
        XCTAssertEqual(paste("- a", "- ‸"), "- a‸")
        XCTAssertEqual(paste("* a", "x\n  - ‸"), "x\n  - a‸")
        XCTAssertEqual(paste("- a\n  - b\n- c", "  - ‸"), "  - a\n    - b\n  - c‸")
        XCTAssertEqual(paste("1. a\n2. b\n3. c", "3. ‸"), "3. a\n4. b\n5. c‸")
        XCTAssertEqual(paste("1. a\n2. b", "- ‸"), "1. a\n2. b‸")
        XCTAssertEqual(paste("1. a", "- ‸"), "- a‸")
    }

    func testTasks() {
        XCTAssertEqual(paste("- [x] a", "- [ ] ‸"), "- [x] a‸")
        XCTAssertEqual(paste("- a", "- [ ] ‸"), "- [ ] a‸")
        XCTAssertEqual(paste("- [ ] a", "- ‸"), "- [ ] a‸")
    }

    func testHeadingsAndQuotes() {
        XCTAssertEqual(paste("# Title\ntext", "## ‸"), "## Title\ntext‸")
        XCTAssertEqual(paste("> a\n> b", "> ‸"), "> a\n> b‸")
        XCTAssertEqual(paste("> > a", "> ‸"), "> > a‸")
    }

    func testLeavesOthersAlone() {
        XCTAssertNil(paste("a", "- ‸"))
        XCTAssertNil(paste("- a", "‸"))
        XCTAssertNil(paste("- a", "- b ‸"))
        XCTAssertNil(paste("- a", "text ‸"))
        XCTAssertNil(paste("#tag", "# ‸"))
        XCTAssertNil(paste("a > b", "> ‸"))
        XCTAssertNil(paste("- a", "```\n- ‸\n```"))
    }
}

final class MarkdownFormatTests: XCTestCase {
    private func toggle(_ style: MarkdownFormat.InlineStyle, _ marked: String) -> String? {
        let (text, selection) = parse(marked)
        return show(MarkdownFormat.toggle(style, in: text, at: [selection]), text)
    }

    private func apply(_ style: MarkdownFormat.BlockStyle, _ marked: String) -> String? {
        let (text, selection) = parse(marked)
        return show(MarkdownFormat.apply(style, in: text, at: [selection]), text)
    }

    func testInlineRoundTrip() {
        for style in MarkdownFormat.InlineStyle.allCases {
            let marked = toggle(style, "a «word» b")
            XCTAssertEqual(marked, "a \(style.marker)«word»\(style.marker) b")
            XCTAssertEqual(toggle(style, marked!), "a «word» b")
        }
        XCTAssertEqual(toggle(.bold, "a «**word**» b"), "a «word» b")
    }

    func testBoldAndItalicTogether() {
        XCTAssertEqual(toggle(.italic, "**«a»**"), "***«a»***")
        XCTAssertEqual(toggle(.italic, "***«a»***"), "**«a»**")
        XCTAssertEqual(toggle(.bold, "*«a»*"), "***«a»***")
        XCTAssertEqual(toggle(.bold, "***«a»***"), "*«a»*")
    }

    func testCaret() {
        XCTAssertEqual(toggle(.bold, "wo‸rd"), "**wo‸rd**")
        XCTAssertEqual(toggle(.bold, "**wo‸rd**"), "wo‸rd")
        XCTAssertEqual(toggle(.bold, "a ‸ b"), "a **‸** b")
    }

    func testSpansLinesAndSkipsMarkers() {
        XCTAssertEqual(toggle(.bold, "«- a\n\n- b »"), "- **«a**\n\n- **b»** ")
        XCTAssertEqual(toggle(.bold, "- **«a**\n\n- **b»** "), "- «a\n\n- b» ")
    }

    func testLink() {
        func link(_ marked: String) -> String? {
            let (text, selection) = parse(marked)
            return show(MarkdownFormat.link(in: text, at: [selection]), text)
        }
        XCTAssertEqual(link("«a b»"), "[a b](‸)")
        XCTAssertEqual(link("«https://a.b»"), "[‸](https://a.b)")
        XCTAssertEqual(link("‸"), "[‸]()")
    }

    func testBlocks() {
        XCTAssertEqual(apply(.heading(2), "ti‸tle"), "## ti‸tle")
        XCTAssertEqual(apply(.heading(2), "# ti‸tle"), "## ti‸tle")
        XCTAssertEqual(apply(.heading(2), "## ti‸tle"), "ti‸tle")
        XCTAssertEqual(apply(.heading(0), "### ti‸tle"), "ti‸tle")
        XCTAssertNil(apply(.heading(0), "- it‸em"))
        XCTAssertEqual(apply(.bulletedList, "«a\n\nb»"), "- «a\n\n- b»")
        XCTAssertEqual(apply(.numberedList, "«- a\n- b»"), "1. «a\n2. b»".replacingOccurrences(of: "1. «", with: "«1. "))
        XCTAssertEqual(apply(.taskList, "  - a‸"), "  - [ ] a‸")
        XCTAssertEqual(apply(.quote, "- a‸"), "> - a‸")
        XCTAssertEqual(apply(.quote, "> a‸"), "a‸")
        XCTAssertEqual(apply(.bulletedList, "‸"), "- ‸")
    }
}

final class WikiLinkTests: XCTestCase {
    private let files = ["Notes/Plan.md", "Archive/Plan.md", "Read Me.markdown", "img/plan.png", "日记/今天.md"]

    func testParsing() {
        let text = "see [[Plan#Goals|the plan]] and `[[code]]`" as NSString
        let link = WikiLink.link(in: text, at: 8)
        XCTAssertEqual(link?.target, "Plan")
        XCTAssertEqual(link?.heading, "Goals")
        XCTAssertEqual(link?.title, "the plan")
        XCTAssertEqual(link?.range, NSRange(location: 4, length: 23))
        XCTAssertNil(WikiLink.link(in: text, at: 1))
        XCTAssertNil(WikiLink.link(in: text, at: 36))
        XCTAssertNil(WikiLink.link(in: "[[]]", at: 1))
        XCTAssertNil(WikiLink.link(in: "```\n[[a]]\n```", at: 6))
    }

    func testCompletionRange() {
        XCTAssertEqual(WikiLink.completionRange(in: "a [[pl", at: 6), NSRange(location: 4, length: 2))
        XCTAssertEqual(WikiLink.completionRange(in: "[[]]", at: 2), NSRange(location: 2, length: 0))
        XCTAssertNil(WikiLink.completionRange(in: "[[a]] b", at: 7))
        XCTAssertNil(WikiLink.completionRange(in: "[[a\nb", at: 5))
        XCTAssertNil(WikiLink.completionRange(in: "`[[a", at: 4))
    }

    func testResolve() {
        XCTAssertEqual(WikiLink.resolve("plan", from: "Archive/x.md", files: files), "Archive/Plan.md")
        XCTAssertEqual(WikiLink.resolve("plan", from: "Notes/x.md", files: files), "Notes/Plan.md")
        XCTAssertEqual(WikiLink.resolve("Notes/Plan", from: "Archive/x.md", files: files), "Notes/Plan.md")
        XCTAssertEqual(WikiLink.resolve("plan.png", from: nil, files: files), "img/plan.png")
        XCTAssertEqual(WikiLink.resolve("read me", from: nil, files: files), "Read Me.markdown")
        XCTAssertEqual(WikiLink.resolve("今天", from: nil, files: files), "日记/今天.md")
        XCTAssertNil(WikiLink.resolve("missing", from: nil, files: files))
    }

    func testNameRoundTrips() {
        XCTAssertEqual(WikiLink.name(for: "Read Me.markdown", among: files), "Read Me")
        XCTAssertEqual(WikiLink.name(for: "Notes/Plan.md", among: files), "Notes/Plan")
        for file in files {
            XCTAssertEqual(WikiLink.resolve(WikiLink.name(for: file, among: files), from: "Archive/x.md", files: files), file)
        }
    }

    func testPreview() {
        let html = MarkdownHTMLRenderer().render("go [[a b#c|x<y]] `[[z]]` https://e.com").bodyHTML
        XCTAssertTrue(html.contains(">x&lt;y</a>"), html)
        XCTAssertTrue(html.contains("<code>[[z]]</code>"), html)
        XCTAssertTrue(html.contains("href=\"https://e.com\""), html)
        let href = html.components(separatedBy: "href=\"")[1].components(separatedBy: "\"")[0].replacingOccurrences(of: "&amp;", with: "&")
        let parsed = WikiLink.parse(URL(string: href)!)
        XCTAssertEqual(parsed?.target, "a b")
        XCTAssertEqual(parsed?.heading, "c")
    }

    func testPlusAndAmpersandInNames() {
        let link = WikiLink.link(in: "[[C++ & R]]", at: 3)!
        XCTAssertEqual(WikiLink.parse(URL(string: link.url)!)?.target, "C++ & R")
    }
}

final class ReadingProgressTests: XCTestCase {
    func testSegmentsUseSecondLevelUnderSingleTitle() {
        let progress = ReadingProgress(headings: [(0, 0), (1, 25), (2, 30), (1, 50)], position: 40, length: 100)
        XCTAssertEqual(progress?.segments, [0, 0.5])
        XCTAssertEqual(progress?.fraction, 0.4)
        XCTAssertEqual(progress?.current, 2)
    }

    func testEdges() {
        XCTAssertNil(ReadingProgress(headings: [], position: 0, length: 10))
        XCTAssertNil(ReadingProgress(headings: [(0, 5)], position: 0, length: 10)?.current)
        XCTAssertEqual(ReadingProgress(headings: (0..<40).map { (0, $0) }, position: 0, length: 40)?.segments, [0])
        XCTAssertEqual(ReadingProgress.position(first: 0, last: 50, scrolled: 0), 0)
        XCTAssertEqual(ReadingProgress.position(first: 50, last: 100, scrolled: 1), 100)
    }
}

final class DailySnapshotsTests: XCTestCase {
    private var root: URL!
    private var store: DailySnapshots!
    private let file = URL(fileURLWithPath: "/tmp/a/note.md")
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("DailySnapshotsTests-\(UUID().uuidString)")
        store = DailySnapshots(root: root)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private func date(_ day: Int) -> Date { Calendar.current.date(byAdding: .day, value: day, to: start)! }

    func testOnePerDay() throws {
        try store.record("a", for: file, now: date(0))
        try store.record("b", for: file, now: date(0))
        try store.record("b", for: file, now: date(1)) // 没变，不另存
        try store.record("c", for: file, now: date(2))
        let found = store.snapshots(of: file)
        XCTAssertEqual(try found.map { try String(contentsOf: $0.url, encoding: .utf8) }, ["c", "b"])
        XCTAssertEqual(found[1].day, Calendar.current.startOfDay(for: date(0)))
        XCTAssertTrue(store.snapshots(of: URL(fileURLWithPath: "/tmp/b/note.md")).isEmpty)
    }

    func testPrunesOldOnes() throws {
        for day in 0..<(DailySnapshots.keptDays + 3) { try store.record("\(day)", for: file, now: date(day)) }
        let found = store.snapshots(of: file)
        XCTAssertEqual(found.count, DailySnapshots.keptDays)
        XCTAssertEqual(try String(contentsOf: found.last!.url, encoding: .utf8), "3")
    }

    func testMoveAndLimits() throws {
        let new = URL(fileURLWithPath: "/tmp/a/renamed.md")
        try store.record("", for: file)
        XCTAssertTrue(store.snapshots(of: file).isEmpty)
        try store.record("a", for: file)
        store.move(from: file, to: new)
        XCTAssertTrue(store.snapshots(of: file).isEmpty)
        XCTAssertEqual(store.snapshots(of: new).count, 1)
    }
}

final class MarkdownQuickLookTests: XCTestCase {
    private func page(_ source: String, math: MarkdownQuickLook.MathRenderer? = nil) -> String {
        MarkdownQuickLook.html(source, light: ["background": "#FFFFFF"], dark: ["background": "#101010"], renderMath: math, mathCSS: { "/*math*/" })
    }

    func testRendersTablesInBothAppearances() {
        let html = page("| a | b |\n|---|---|\n| 1 | 2 |")
        XCTAssertTrue(html.contains("<table"))
        XCTAssertTrue(html.contains("prefers-color-scheme: dark"))
        XCTAssertFalse(html.contains("/*math*/"))
    }

    func testRendersMathAndKeepsSourceOnFailure() {
        var seen: [String] = []
        let html = page("$a<b$ and $c$") { tex, display in
            seen.append(tex)
            XCTAssertFalse(display)
            return tex == "c" ? nil : "<b>ok</b>"
        }
        XCTAssertEqual(seen, ["a<b", "c"])
        XCTAssertTrue(html.contains("<span class=\"math-inline\"><b>ok</b></span>"))
        XCTAssertTrue(html.contains("<span class=\"math-inline\">c</span>"))
        XCTAssertTrue(html.contains("/*math*/"))
    }

    func testDropsWhatQuickLookCannotOpen() {
        let html = page("[[Note]] ![photo](a.png)")
        XCTAssertFalse(html.contains("flaxwiki:"))
        XCTAssertFalse(html.contains("<img"))
        XCTAssertTrue(html.contains(">photo</span>"))
    }

    func testHighlightsCodeWithoutTreeSitter() {
        XCTAssertTrue(page("```swift\nlet a = 1\n```").contains("tk-keyword"))
    }
}

final class WikiLinkCompletionTests: XCTestCase {
    func testOffersNotesOnly() {
        let files = ["a/One.md", "Two.txt", "code.swift", "Self.md"]
        XCTAssertEqual(WikiLink.completions(query: "", files: files, from: "Self.md").map(\.candidate.text).sorted(), ["One", "Two.txt"])
        XCTAssertEqual(WikiLink.completions(query: "on", files: files, from: nil).first?.candidate.text, "One")
        XCTAssertEqual(WikiLink.completions(query: "on", files: files, from: nil).first?.candidate.detail, "a")
    }

    func testFindsHeadingsOutsideCode() {
        let text = "```\n# Plan\n```\n## plan ##\n" as NSString
        XCTAssertEqual(WikiLink.headingRange(named: "Plan", in: text).map(text.substring(with:)), "plan")
        XCTAssertNil(WikiLink.headingRange(named: "Other", in: text))
    }
}
