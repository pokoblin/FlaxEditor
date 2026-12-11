import XCTest
@testable import EditorCore

final class SyntaxHighlightingTests: XCTestCase {
    private func tokens(_ name: String, _ source: String) -> [String] {
        let text = source as NSString
        return SyntaxDefinitions.named(name)!.tokenize(source).map { "\($0.kind.rawValue):\(text.substring(with: $0.range))" }
    }

    func testAllDefinitionsLoad() {
        XCTAssertEqual(SyntaxDefinitions.loadErrors, [])
        XCTAssertGreaterThanOrEqual(SyntaxDefinitions.all.count, 21)
        for definition in SyntaxDefinitions.all {
            XCTAssertTrue(definition.isValid, "\(definition.name)：\(definition.error ?? "")")
        }
        XCTAssertEqual(Set(SyntaxDefinitions.all.map(\.name)).count, SyntaxDefinitions.all.count, "名称重复")
    }

    func testKeywordNeedsWordBoundary() {
        XCTAssertEqual(tokens("Swift", "letter let"), ["keyword:let"])
    }

    func testUnclosedBlockCommentRunsToEnd() {
        XCTAssertEqual(tokens("C", "int a; /* open\nint b;"), ["type:int", "comment:/* open\nint b;"])
    }

    func testSingleLineStringStopsAtLineEnd() {
        XCTAssertEqual(tokens("JavaScript", "\"abc\nlet x"), ["string:\"abc", "keyword:let"])
    }

    func testEscapedQuoteStaysInString() {
        XCTAssertEqual(tokens("C", #"s = "a\"b"; // x"#), [#"string:"a\"b""#, "comment:// x"])
    }

    func testMultilineStringAcrossLines() {
        XCTAssertEqual(tokens("Python", "x = '''a\n# b\n'''\n# c"), ["string:'''a\n# b\n'''", "comment:# c"])
    }

    func testBackreferenceRenumbered() {
        XCTAssertEqual(SyntaxDefinition.renumberBackreferences(#"R"([a-z]*)\(\1\\"#, offset: 4), #"R"([a-z]*)\(\5\\"#)
        XCTAssertEqual(tokens("C++", #"R"ab(x)" )ab" 1"#), [#"string:R"ab(x)" )ab""#, "number:1"])
    }

    func testCustomDefinitionFromJSON() throws {
        let json = #"""
        { "name": "Mini", "extensions": ["mini"], "lineComment": ";",
          "keywords": [{ "words": ["Begin", "end"], "ignoreCase": true }],
          "strings": [{ "begin": "<<", "end": ">>", "multiline": true }] }
        """#
        let definition = try JSONDecoder().decode(SyntaxFile.self, from: Data(json.utf8)).makeDefinition()
        XCTAssertTrue(definition.isValid)
        let source = "BEGIN <<a\n; b>> ; note\nend"
        let text = source as NSString
        XCTAssertEqual(definition.tokenize(source).map { "\($0.kind.rawValue):\(text.substring(with: $0.range))" },
                       ["keyword:BEGIN", "string:<<a\n; b>>", "comment:; note", "keyword:end"])
    }

    func testRuleWithoutPatternThrows() {
        let json = #"{ "name": "Bad", "keywords": [{ "escape": "\\" }] }"#
        XCTAssertThrowsError(try JSONDecoder().decode(SyntaxFile.self, from: Data(json.utf8)).makeDefinition())
    }

    func testInvalidRegexReported() throws {
        let json = #"{ "name": "Bad", "keywords": [{ "regex": "(" }] }"#
        let definition = try JSONDecoder().decode(SyntaxFile.self, from: Data(json.utf8)).makeDefinition()
        XCTAssertFalse(definition.isValid)
    }

    func testTokenizeSubrange() {
        let source = "let a = 1\nlet b = 2"
        let ranges = SyntaxDefinitions.named("Swift")!.tokenize(source, in: NSRange(location: 10, length: 9)).map(\.range)
        XCTAssertEqual(ranges, [NSRange(location: 10, length: 3), NSRange(location: 18, length: 1)])
    }

    func testCancellation() {
        let source = String(repeating: "let x = 1\n", count: 20_000)
        let tokens = SyntaxDefinitions.named("Swift")!.tokenize(source, isCancelled: { true })
        XCTAssertLessThan(tokens.count, 60_000)
    }

    // MARK: 识别

    func testDetectByExtensionAndFileName() {
        XCTAssertEqual(SyntaxDefinitions.detect(fileName: "/a/b/main.swift", firstLine: nil)?.name, "Swift")
        XCTAssertEqual(SyntaxDefinitions.detect(fileName: "README.MD", firstLine: nil)?.name, "Markdown")
        XCTAssertEqual(SyntaxDefinitions.detect(fileName: "Makefile", firstLine: nil)?.name, "Makefile")
        XCTAssertEqual(SyntaxDefinitions.detect(fileName: "Dockerfile", firstLine: nil)?.name, "Dockerfile")
        XCTAssertEqual(SyntaxDefinitions.detect(fileName: "x.h", firstLine: nil)?.name, "C")
        XCTAssertEqual(SyntaxDefinitions.detect(fileName: "x.tsx", firstLine: nil)?.name, "TypeScript")
        XCTAssertNil(SyntaxDefinitions.detect(fileName: "notes.txt", firstLine: nil))
        XCTAssertNil(SyntaxDefinitions.detect(fileName: nil, firstLine: nil))
    }

    func testDetectByShebang() {
        XCTAssertEqual(SyntaxDefinitions.detect(fileName: "run", firstLine: "#!/usr/bin/env python3")?.name, "Python")
        XCTAssertEqual(SyntaxDefinitions.detect(fileName: "run", firstLine: "#!/usr/bin/python3.12 -u")?.name, "Python")
        XCTAssertEqual(SyntaxDefinitions.detect(fileName: nil, firstLine: "#!/bin/bash")?.name, "Shell")
        XCTAssertEqual(SyntaxDefinitions.detect(fileName: nil, firstLine: "#!/usr/bin/env -S node --flag")?.name, "JavaScript")
        XCTAssertNil(SyntaxDefinitions.detect(fileName: nil, firstLine: "#!/usr/bin/env unknown"))
        // 扩展名优先于 shebang
        XCTAssertEqual(SyntaxDefinitions.detect(fileName: "a.sh", firstLine: "#!/usr/bin/env python3")?.name, "Shell")
    }

    // MARK: 性能

    /// 1MB 源码全量解析耗时（结果打印到测试输出）
    func testPerformanceOneMegabyte() {
        for (name, sample) in [("Swift", SyntaxSamples.sources[0].1), ("JavaScript", SyntaxSamples.sources[2].1)] {
            var source = ""
            while source.utf8.count < 1_000_000 { source += sample + "\n" }
            let definition = SyntaxDefinitions.named(name)!
            _ = definition.tokenize(String(source.prefix(1000)))
            let start = Date()
            let tokens = definition.tokenize(source)
            let elapsed = Date().timeIntervalSince(start)
            print("PERF \(name) \(source.utf8.count) bytes, \(tokens.count) tokens, \(Int(elapsed * 1000)) ms")
            let outlineStart = Date()
            let items = definition.outline(source, tokens: tokens)
            print("PERF \(name) outline \(items.count) items, \(Int(Date().timeIntervalSince(outlineStart) * 1000)) ms")
            XCTAssertLessThan(elapsed, 3)
        }
    }

    /// 打字停顿后后台要做的全部工作（分词、大纲、折叠），即改一个字到重新上色的耗时。结果打印到测试输出。
    func testPerformanceEditPipeline() {
        for (name, sample) in [("Swift", SyntaxSamples.sources[0].1), ("JavaScript", SyntaxSamples.sources[2].1)] {
            var source = ""
            while source.utf8.count < 1_000_000 { source += sample + "\n" }
            let definition = SyntaxDefinitions.named(name)!
            let text = source as NSString
            for protectedOnly in [false, true] {
                var start = Date()
                let tokens = definition.tokenize(source, protectedOnly: protectedOnly)
                let tokenizeMs = Date().timeIntervalSince(start) * 1000
                start = Date()
                _ = definition.outline(source, tokens: tokens)
                let outlineMs = Date().timeIntervalSince(start) * 1000
                start = Date()
                _ = Folding.regions(in: text, skipping: SyntaxDefinition.protectedRanges(tokens))
                let foldMs = Date().timeIntervalSince(start) * 1000
                // 中间插入一个字符后的增量分词
                let edited = text.mutableCopy() as! NSMutableString
                let location = (text.length / 2) - (text.length / 2) % 100
                edited.insert("x", at: location)
                start = Date()
                let incremental = definition.retokenize(edited as String, previous: tokens,
                                                        editedRange: NSRange(location: location, length: 1), changeInLength: 1,
                                                        protectedOnly: protectedOnly)
                let incrementalMs = Date().timeIntervalSince(start) * 1000
                print(String(format: "PERF edit pipeline %@ %d bytes%@: tokenize %.0f ms, incremental %.1f ms, outline %.0f ms, folds %.0f ms",
                             name, source.utf8.count, protectedOnly ? " (comments/strings only)" : "",
                             tokenizeMs, incrementalMs, outlineMs, foldMs))
                XCTAssertEqual(incremental?.tokens, definition.tokenize(edited as String, protectedOnly: protectedOnly))
            }
        }
    }
}
