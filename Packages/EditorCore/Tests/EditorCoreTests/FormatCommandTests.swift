import XCTest
@testable import EditorCore

final class FormatCommandTests: XCTestCase {
    private func run(_ template: String, text: String = "", file: String = "/tmp/a.txt", timeout: TimeInterval = 10) -> Result<String, ShellCommand.Failure> {
        let done = expectation(description: template)
        var result: Result<String, ShellCommand.Failure>?
        let shell = FormatCommand.shell(template: template, text: text, file: URL(fileURLWithPath: file), timeout: timeout)
        shell.run { result = $0; done.fulfill() }
        withExtendedLifetime(shell) { wait(for: [done], timeout: 15) }
        return result!
    }

    func testFilePathIsNeverExecuted() throws {
        let marker = NSTemporaryDirectory() + "flax-\(UUID().uuidString)"
        for name in ["a b.txt", "it's.txt", "q\"q.txt", "$(touch \(marker.replacingOccurrences(of: "/", with: ":"))).txt", "`id`;id&&id|id.txt",
                     "*?[a].txt", "$HOME\\n!x.txt", "中文\n换行.txt"] {
            let path = "/tmp/" + name
            for template in ["printf %s {file}", "printf %s \"{file}\"", "printf %s '{file}'", "printf %s \"$(printf %s {file})\"", #"printf %s \"{file}\" | tr -d '"' "#] {
                if template.hasSuffix("' "), name.contains("\"") { continue }
                XCTAssertEqual(try run(template, file: path).get(), path, template)
            }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker))
        XCTAssertEqual(try run("printf %s x{file}y", file: "/tmp/a b").get(), "x/tmp/a by")
        XCTAssertEqual(FormatCommand.expand("cat"), "cat")
    }

    func testWorkingDirectoryIsTheFilesFolder() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("flax 格式 \(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let output = try run("basename \"$PWD\"", file: folder.appendingPathComponent("x.js").path).get()
        XCTAssertEqual(output.precomposedStringWithCanonicalMapping, folder.lastPathComponent.precomposedStringWithCanonicalMapping + "\n")
    }

    func testOnlyExitCodeCounts() {
        XCTAssertEqual(run("cat; echo warning >&2", text: "a\n"), .success("a\n"))
        XCTAssertEqual(run("cat; echo bad >&2; exit 2", text: "a\n"), .failure(.exit(status: 2, stderr: "bad")))
        XCTAssertEqual(run("sleep 5", timeout: 0.3), .failure(.timedOut(0.3)))
    }

    func testTextIsPassedUnchanged() {
        XCTAssertEqual(run("cat", text: "no newline"), .success("no newline"))
        let long = String(repeating: "0123456789 中文\n", count: 60_000)
        XCTAssertEqual(run("cat", text: long), .success(long))
    }

    func testReplacements() {
        XCTAssertEqual(FormatCommand.replacements(for: .success(""), original: "a"), .failure(.emptyOutput))
        XCTAssertEqual(FormatCommand.replacements(for: .success(""), original: ""), .success([]))
        XCTAssertEqual(FormatCommand.replacements(for: .success("a\r\nb\r\n"), original: "a\nb\n"), .success([]), "换行符统一为 LF 再比较")
        XCTAssertEqual(FormatCommand.replacements(for: .failure(.timedOut(3)), original: "a"), .failure(.command(.timedOut(3))))
        XCTAssertEqual(FormatCommand.replacements(for: .success("a\nB\nc\n"), original: "a\nb\nc\n"),
                       .success([TextReplacement(range: NSRange(location: 2, length: 1), string: "B")]))
    }
}

final class LineReplacementTests: XCTestCase {
    private func check(_ old: String, _ new: String, line: UInt = #line) {
        let replacements = LineDiff.replacements(from: old, to: new)
        XCTAssertEqual(Array(SaveCleanup.apply(replacements, to: old).utf16), Array(new.utf16), line: line)
        for (a, b) in zip(replacements, replacements.dropFirst()) {
            XCTAssertLessThanOrEqual(NSMaxRange(a.range), b.range.location, line: line)
        }
    }

    func testOnlyChangedLinesAreTouched() {
        let replacements = LineDiff.replacements(from: "one\n  two\nthree\nfour\n", to: "one\n    two\nthree\nFour\nfive\n")
        XCTAssertEqual(replacements.map(\.range.location), [6, 16])
        XCTAssertEqual(LineDiff.replacements(from: "x", to: "x"), [])
        XCTAssertEqual(LineDiff.replacements(from: "x", to: "x\n"), [TextReplacement(range: NSRange(location: 1, length: 0), string: "\n")])
    }

    func testUnicode() {
        check("a👍b\n", "a👎b\n")
        check("👍", "👎👍")
        check("👍👍\n", "👍\n")
        check("caf\u{E9}\n", "cafe\u{301}\n")
        check("", "a\nb")
        check("a\n\n\nb", "")
    }

    func testRandomTexts() {
        var generator = SystemRandomNumberGenerator()
        let words = ["a", "b", "", "  a", "👍", "👎x", "{", "}", "a b"]
        for _ in 0..<2000 {
            func text() -> String { (0..<Int.random(in: 0...12, using: &generator)).map { _ in words.randomElement()! }.joined(separator: "\n") }
            check(text(), text())
        }
    }

    func testLargeRewriteIsFast() {
        let old = (0..<30_000).map { "  line \($0 % 700)" }.joined(separator: "\n")
        let start = Date()
        check(old, old.replacingOccurrences(of: "  line", with: "\tline"))
        check(old, (0..<25_000).map { "x\($0 % 300)" }.joined(separator: "\n"))
        XCTAssertLessThan(Date().timeIntervalSince(start), 10)
    }

    func testCaretMapping() {
        let old = "if(a){\n  foo( b,c )\n}\nend\n"
        let new = "if (a) {\n    foo(b, c)\n}\nend\n"
        let replacements = LineDiff.replacements(from: old, to: new)
        let mapping = ReplacementMapping(text: old as NSString, replacements: replacements)
        func character(_ needle: String, in text: String) -> Int { (text as NSString).range(of: needle).location }
        for needle in ["a", "foo", "b", "c", "end"] {
            XCTAssertEqual(mapping.map(character(needle, in: old)), character(needle, in: new), needle)
        }
        XCTAssertEqual(mapping.map(0), 0)
        XCTAssertEqual(mapping.map((old as NSString).length), (new as NSString).length)
    }

    /// 格式化改到折叠内部、首行或增加行时，折叠还对着同一块
    func testFoldMapping() {
        func check(_ old: String, _ new: String, _ line: UInt = #line) {
            let text = old as NSString, result = new as NSString
            let mapping = ReplacementMapping(text: text, replacements: LineDiff.replacements(from: old, to: new))
            let before = Folding.regions(in: text), after = Folding.regions(in: result)
            XCTAssertFalse(before.isEmpty, line: line)
            XCTAssertEqual(before.compactMap { mapping.map($0, in: result) }, after, line: line)
        }
        check("f(){\n  let v  =  1;\n}\ng(){\n  x\n}\n", "// head\nf() {\n    let v = 1;\n}\ng() {\n    x;\n}\n")
        check("a:\n  b  c\n  d  \nend\n", "a:\n    b c\n    d\nend\n")
        // 内容没了的块不再折叠
        let old = "a {\n  b\n}\n"
        let mapping = ReplacementMapping(text: old as NSString, replacements: LineDiff.replacements(from: old, to: "a {}\n"))
        XCTAssertEqual(Folding.regions(in: old as NSString).compactMap { mapping.map($0, in: "a {}\n") }, [])
    }
}
