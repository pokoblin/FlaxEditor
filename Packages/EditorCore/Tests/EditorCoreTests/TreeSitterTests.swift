import XCTest
import SwiftTreeSitter
@testable import EditorCore
import EditorGrammars

final class TreeSitterTests: XCTestCase {
    override class func setUp() { EditorGrammars.enable() }

    // MARK: 编辑换算

    func testPointCountsUTF16AndNewlines() {
        let text = "ab\n中文😀x\ny" as NSString
        XCTAssertEqual(TreeSitterEdit.point(at: 0, in: text), Point(row: 0, column: 0))
        XCTAssertEqual(TreeSitterEdit.point(at: 2, in: text), Point(row: 0, column: 4))
        XCTAssertEqual(TreeSitterEdit.point(at: 3, in: text), Point(row: 1, column: 0))
        // 「中文」各 1 个 UTF-16 单位，😀 是 2 个，所以 x 前面是 4 个单位 = 8 字节
        XCTAssertEqual(TreeSitterEdit.point(at: 7, in: text), Point(row: 1, column: 8))
        XCTAssertEqual(TreeSitterEdit.point(at: 9, in: text), Point(row: 2, column: 0))
        XCTAssertEqual(TreeSitterEdit.point(at: 10, in: text), Point(row: 2, column: 2))
    }

    func testInputEditForInsertion() {
        let old = "let a = 1\nlet b = 2\n" as NSString
        let new = "let a = 1\nlet 中文😀b = 2\n" as NSString
        // 在第 2 行的 b 前插入「中文😀」（4 个 UTF-16 单位）
        let edit = TreeSitterEdit.inputEdit(oldText: old, newText: new, editedRange: NSRange(location: 14, length: 4), changeInLength: 4)
        XCTAssertEqual(edit.startByte, 28)
        XCTAssertEqual(edit.oldEndByte, 28)
        XCTAssertEqual(edit.newEndByte, 36)
        XCTAssertEqual(edit.startPoint, Point(row: 1, column: 8))
        XCTAssertEqual(edit.oldEndPoint, Point(row: 1, column: 8))
        XCTAssertEqual(edit.newEndPoint, Point(row: 1, column: 16))
    }

    func testInputEditForMultilineReplacement() {
        let old = "a\nbb\nccc\nd" as NSString
        // 把「b\ncc」换成「😀」
        let new = "a\nb😀c\nd" as NSString
        let edit = TreeSitterEdit.inputEdit(oldText: old, newText: new, editedRange: NSRange(location: 3, length: 2), changeInLength: -2)
        XCTAssertEqual(edit.startByte, 6)
        XCTAssertEqual(edit.oldEndByte, 14)
        XCTAssertEqual(edit.newEndByte, 10)
        XCTAssertEqual(edit.startPoint, Point(row: 1, column: 2))
        XCTAssertEqual(edit.oldEndPoint, Point(row: 2, column: 4))
        XCTAssertEqual(edit.newEndPoint, Point(row: 1, column: 6))
    }

    func testInputEditForDeletionAcrossLines() {
        let old = "一\n二\n三" as NSString
        let new = "一三" as NSString
        let edit = TreeSitterEdit.inputEdit(oldText: old, newText: new, editedRange: NSRange(location: 1, length: 0), changeInLength: -3)
        XCTAssertEqual(edit.startPoint, Point(row: 0, column: 2))
        XCTAssertEqual(edit.oldEndPoint, Point(row: 2, column: 0))
        XCTAssertEqual(edit.newEndPoint, Point(row: 0, column: 2))
        XCTAssertEqual(edit.oldEndByte, 8)
    }

    // MARK: 语法与映射

    func testAllGrammarsAndQueriesLoad() {
        for name in TreeSitterGrammars.names {
            XCTAssertNotNil(TreeSitterGrammars.configuration(named: name), "\(name): \(TreeSitterGrammars.failure(for: name) ?? "")")
        }
    }

    func testDefinitionsPointToKnownGrammars() {
        for entry in SyntaxDefinitions.load(directory: SyntaxDefinitions.builtInDirectory!, source: { _ in .builtIn }) {
            guard let spec = entry.definition?.treeSitter else { continue }
            for grammar in [spec.grammar] + spec.extensions.values.filter({ !$0.isEmpty }) {
                XCTAssertTrue(TreeSitterGrammars.names.contains(grammar), "\(entry.name): \(grammar)")
            }
        }
        let typescript = SyntaxDefinitions.named("TypeScript")!.treeSitter!
        XCTAssertEqual(typescript.grammar(forExtension: "TSX"), "tsx")
        XCTAssertEqual(typescript.grammar(forExtension: "ts"), "typescript")
        XCTAssertNil(SyntaxDefinitions.named("CSS")!.treeSitter!.grammar(forExtension: "scss"))
    }

    func testCaptureMapping() {
        XCTAssertEqual(TreeSitterGrammars.kind(forCapture: "function.method.call"), .function)
        XCTAssertEqual(TreeSitterGrammars.kind(forCapture: "keyword.conditional"), .keyword)
        XCTAssertEqual(TreeSitterGrammars.kind(forCapture: "punctuation.bracket"), .punctuation)
        XCTAssertEqual(TreeSitterGrammars.kind(forCapture: "string.escape"), .character)
        XCTAssertEqual(TreeSitterGrammars.kind(forCapture: "constant.builtin"), .value)
        XCTAssertEqual(TreeSitterGrammars.kind(forCapture: "variable.member"), .property)
        XCTAssertNil(TreeSitterGrammars.kind(forCapture: "variable"))
        XCTAssertNil(TreeSitterGrammars.kind(forCapture: "variable.parameter"))
        XCTAssertNil(TreeSitterGrammars.kind(forCapture: "spell"))
        XCTAssertEqual(TreeSitterGrammars.canonicalName("JS"), "javascript")
        XCTAssertEqual(TreeSitterGrammars.canonicalName("c++"), "cpp")
    }

    // MARK: 高亮快照

    static func snapshot(_ grammar: String, _ source: String) -> String {
        guard let session = TreeSitterHighlightSession(grammar: grammar) else { return "无法创建 \(grammar)" }
        let text = source as NSString
        session.replace(with: text)
        return session.tokens(in: NSRange(location: 0, length: text.length)).map { token in
            "\(token.kind.rawValue) \(text.substring(with: token.range).replacingOccurrences(of: "\n", with: "⏎"))"
        }.joined(separator: "\n")
    }

    private func check(_ grammar: String, _ source: String, contains expected: [String],
                       file: StaticString = #filePath, line: UInt = #line) {
        let lines = Set(Self.snapshot(grammar, source).components(separatedBy: "\n"))
        for item in expected where !lines.contains(item) {
            XCTFail("\(grammar) 缺少「\(item)」，实际：\n\(Self.snapshot(grammar, source))", file: file, line: line)
        }
    }

    func testSwift() {
        check("swift", """
        @MainActor final class View: NSView {
            // 注释
            let name = "a\\(b)"
            func f(_ x: Int) -> Bool { return x.isEmpty || true }
        }
        """, contains: ["attribute @MainActor", "keyword class", "type View", "comment // 注释",
                        "keyword let", "string \"a", "keyword func", "function f", "type Int", "keyword return",
                        "property isEmpty", "value true", "operator ||"])
    }

    func testPython() {
        check("python", """
        @decorator
        def f(x: int = 3) -> None:
            \"\"\"doc\"\"\"
            return self.value + len(x)  # c
        """, contains: ["keyword def", "function f", "type int", "number 3", "value None", "string \"\"\"doc\"\"\"",
                        "keyword return", "property value", "function len", "comment # c"])
    }

    func testJavaScript() {
        check("javascript", """
        import { a } from "m";
        const x = (y) => y?.z ?? null; // c
        class A extends B { m() { return this.#p; } }
        const el = <div className="a">{x}</div>;
        """, contains: ["keyword import", "string \"m\"", "keyword const", "operator =>", "property z", "value null",
                        "comment // c", "keyword class", "type A", "function m", "value this", "variable div",
                        "attribute className"])
    }

    func testTypeScriptAndTSX() {
        check("typescript", """
        interface P { name?: string }
        export function f<T>(p: P): T[] { return [] as T[]; }
        """, contains: ["keyword interface", "type P", "property name", "type string", "keyword export",
                        "function f", "type T", "keyword as"])
        check("tsx", "const a = <Box size={1} />;", contains: ["keyword const", "type Box", "attribute size", "number 1"])
    }

    func testJSON() {
        check("json", #"{"k": [1, true, null, "s"]}"#,
              contains: ["property \"k\"", "number 1", "value true", "value null", "string \"s\""])
    }

    func testGo() {
        check("go", """
        package main
        import "fmt"
        func main() { s := []int{1}; fmt.Println(len(s)) } // c
        """, contains: ["keyword package", "keyword import", "string \"fmt\"", "keyword func", "function main",
                        "type int", "function Println", "function len", "comment // c"])
    }

    func testRust() {
        check("rust", """
        #[derive(Debug)]
        fn f<'a>(x: &'a str) -> Option<u32> { let c = 'z'; println!("{}", 1); Some(1u32) }
        """, contains: ["keyword fn", "function f", "type str", "type Option", "keyword let", "string 'z'",
                        "function println!", "function Some"])
    }

    func testScala() {
        check("scala", """
        @main case class P(n: Int) extends Base { def f(x: Int): String = if x > 0 then s"v=$n" else null } // c
        object O { private final val x = 1.5 }
        """, contains: ["keyword case", "keyword class", "type P", "keyword extends", "type Base", "keyword def",
                        "function f", "type String", "keyword if", "operator >", "number 0", "keyword then",
                        "function s", "value null", "comment // c", "keyword object", "type O", "keyword private",
                        "keyword final", "keyword val", "number 1.5"])
        XCTAssertEqual(TreeSitterGrammars.canonicalName("sbt"), "scala")
    }

    func testCAndCpp() {
        check("c", """
        #include <stdio.h>
        int main(void) { printf("%d\\n", 42); return 0; } /* c */
        """, contains: ["keyword #include", "string <stdio.h>", "type int", "function main", "function printf",
                        "number 42", "keyword return", "comment /* c */"])
        check("cpp", """
        namespace n { template <typename T> class A { public: virtual void f() const override; }; }
        auto p = std::make_unique<int>(nullptr);
        """, contains: ["keyword namespace", "keyword template", "keyword class", "type A", "keyword virtual",
                        "function f", "type auto", "constant nullptr"])
    }

    func testBash() {
        check("bash", """
        #!/bin/sh
        for f in *.txt; do echo "$f ${HOME}"; done # c
        """, contains: ["comment #!/bin/sh", "keyword for", "keyword do", "function echo", "comment # c"])
    }

    func testMarkdownWithInlineAndCodeInjection() {
        check("markdown", """
        # Title

        Some *em* and `code` and [link](https://x.y).

        ```swift
        let a = 1
        ```
        """, contains: ["punctuation #", "keyword Title", "variable em", "string code", "type link",
                        "character https://x.y", "keyword let", "number 1"])
        // 代码块里没有 capture 的部分不沿用外层的字符串颜色（@none）
        let lines = Self.snapshot("markdown", "```swift\nlet a = 1\n```\n").components(separatedBy: "\n")
        XCTAssertFalse(lines.contains { $0.hasPrefix("string") && $0.contains("a") }, lines.joined(separator: "\n"))
    }

    func testHTMLWithScriptAndStyle() {
        check("html", """
        <!-- c --><div class="a"><script>let x = 1;</script><style>p { color: red; }</style></div>
        """, contains: ["comment <!-- c -->", "variable div", "attribute class", "string \"a\"",
                        "keyword let", "number 1", "property color"])
    }

    func testCSSAndYAML() {
        check("css", "@media screen { .a > #b:hover { color: #fff !important; } }",
              contains: ["keyword @media", "property color", "keyword !important"])
        check("yaml", """
        name: "app" # c
        list:
          - key: 1.5
            on: true
        """, contains: ["property name", "string \"app\"", "comment # c", "number 1.5", "value true"])
    }

    // MARK: 增量

    func testIncrementalEditsMatchFullParse() {
        let session = TreeSitterHighlightSession(grammar: "swift")!
        var text = "struct S {\n    let a = 1\n}\n" as NSString
        session.replace(with: text)
        let edits: [(NSRange, String)] = [
            (NSRange(location: 21, length: 0), "\"中文😀 // \""),   // 在值前插入字符串
            (NSRange(location: 0, length: 0), "// 注释\n"),
            (NSRange(location: 6, length: 0), "/* "),            // 开一个块注释，后面的全变注释
            (NSRange(location: 6, length: 3), ""),               // 再删掉
        ]
        for (range, replacement) in edits {
            let mutable = text.mutableCopy() as! NSMutableString
            mutable.replaceCharacters(in: range, with: replacement)
            let newText = mutable.copy() as! NSString
            let edited = NSRange(location: range.location, length: (replacement as NSString).length)
            session.edit(newText: newText, editedRange: edited, changeInLength: edited.length - range.length)
            text = newText
            let fresh = TreeSitterHighlightSession(grammar: "swift")!
            fresh.replace(with: text)
            let all = NSRange(location: 0, length: text.length)
            XCTAssertEqual(session.tokens(in: all), fresh.tokens(in: all), "after inserting \(replacement)")
        }
    }

    func testTokensInPartialRangeAreClipped() {
        let session = TreeSitterHighlightSession(grammar: "python")!
        let text = "x = \"hello world\"\n" as NSString
        session.replace(with: text)
        let tokens = session.tokens(in: NSRange(location: 6, length: 4))
        XCTAssertEqual(tokens, [SyntaxToken(range: NSRange(location: 6, length: 4), kind: .string)])
    }

    // MARK: 性能

    /// 1MB 首次解析与单次按键的增量重解析耗时，对比正则引擎（结果打印到测试输出）
    func testPerformanceOneMegabyte() {
        for (name, grammar, sample) in [("Swift", "swift", SyntaxSamples.sources[0].1), ("JavaScript", "javascript", SyntaxSamples.sources[2].1)] {
            var source = ""
            while source.utf8.count < 1_000_000 { source += sample + "\n" }
            let text = source as NSString
            let definition = SyntaxDefinitions.named(name)!
            var start = Date()
            _ = definition.tokenize(source)
            let regexMs = Date().timeIntervalSince(start) * 1000

            let session = TreeSitterHighlightSession(grammar: grammar)!
            start = Date()
            session.replace(with: text)
            let parseMs = Date().timeIntervalSince(start) * 1000

            let visible = NSRange(location: text.length / 2, length: 8_000)
            start = Date()
            let tokens = session.tokens(in: visible)
            let queryMs = Date().timeIntervalSince(start) * 1000

            // 中间插入一个字符
            let mutable = text.mutableCopy() as! NSMutableString
            mutable.insert("x", at: text.length / 2)
            start = Date()
            session.edit(newText: mutable.copy() as! NSString, editedRange: NSRange(location: text.length / 2, length: 1), changeInLength: 1)
            let editMs = Date().timeIntervalSince(start) * 1000
            start = Date()
            _ = session.tokens(in: visible)
            let requeryMs = Date().timeIntervalSince(start) * 1000
            print(String(format: "PERF tree-sitter %@ %d bytes: regex full %.0f ms; first parse %.0f ms; query 8k chars %.1f ms (%d tokens); keystroke reparse %.1f ms + query %.1f ms",
                         name, source.utf8.count, regexMs, parseMs, queryMs, tokens.count, editMs, requeryMs))
            XCTAssertFalse(tokens.isEmpty)
        }
    }
}
