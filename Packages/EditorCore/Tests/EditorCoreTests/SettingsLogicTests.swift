import XCTest
@testable import EditorCore

final class SettingsLogicTests: XCTestCase {
    // MARK: 不可见字符

    func testHiddenCharacterScan() {
        let text = "a\u{200B}- b\u{00A0}c\u{FEFF}\u{00AD}\t\n\u{200D}\u{2066}x" as NSString
        XCTAssertEqual(HiddenCharacter.scan(text, in: NSRange(location: 0, length: text.length)), [1, 5, 7, 8, 12])
        XCTAssertEqual(HiddenCharacter.scan(text, in: NSRange(location: 2, length: 4)), [5])
        XCTAssertTrue(HiddenCharacter.scan(text, in: NSRange(location: 50, length: 2)).isEmpty)
    }

    func testInvisibleScan() {
        let text = "a b\tc\u{3000}\n\u{A0}" as NSString
        let found = Invisible.scan(text, in: NSRange(location: 0, length: text.length))
        XCTAssertEqual(found.map(\.location), [1, 3, 5, 6, 7])
        XCTAssertEqual(found.map(\.kind), [.space, .tab, .ideographicSpace, .newline, .noBreakSpace])
        XCTAssertEqual(Invisible.scan(text, in: NSRange(location: 2, length: 2)).map(\.location), [3])
        XCTAssertTrue(Invisible.scan(text, in: NSRange(location: 50, length: 2)).isEmpty)
    }

    // MARK: 保存前处理

    private func clean(_ text: String, trim: Bool = true, newline: Bool = true) -> String {
        SaveCleanup.apply(SaveCleanup.replacements(in: text as NSString, trimTrailingWhitespace: trim, ensureFinalNewline: newline), to: text)
    }

    func testTrimTrailingWhitespace() {
        XCTAssertEqual(clean("a  \nb\t\n  c \n", newline: false), "a\nb\n  c\n")
        XCTAssertEqual(clean("   \n\t\n", newline: false), "\n\n")
        XCTAssertEqual(clean("a b", newline: false), "a b")
        XCTAssertEqual(clean("x  ", newline: false), "x")
    }

    func testTrimKeepsMarkdownHardBreaks() {
        func markdown(_ text: String) -> String {
            SaveCleanup.apply(SaveCleanup.replacements(in: text as NSString, trimTrailingWhitespace: true, ensureFinalNewline: false,
                                                       preserveMarkdownHardBreaks: true), to: text)
        }
        // 两个以上空格结尾的非空行保留；一个空格、制表符结尾、空白行照常删
        XCTAssertEqual(markdown("line one  \nline two   \nsingle \ntab\t\n   \nend  "), "line one  \nline two   \nsingle\ntab\n\nend  ")
        // 默认不保留
        XCTAssertEqual(clean("line one  \nb", newline: false), "line one\nb")
    }

    func testEnsureFinalNewline() {
        XCTAssertEqual(clean("a", trim: false), "a\n")
        XCTAssertEqual(clean("a\n", trim: false), "a\n")
        XCTAssertEqual(clean("", trim: false), "")
        XCTAssertEqual(clean("a  ", trim: false), "a  \n")
    }

    func testTrimAndNewlineTogether() {
        XCTAssertEqual(clean("a  "), "a\n")
        // 末行只有空白：删掉后已经以换行结尾，不再多加一行
        XCTAssertEqual(clean("a\n  "), "a\n")
        XCTAssertEqual(clean("a \nb"), "a\nb\n")
        XCTAssertTrue(SaveCleanup.replacements(in: "ok\n", trimTrailingWhitespace: true, ensureFinalNewline: true).isEmpty)
    }

    // MARK: 缩进识别

    func testIndentationDetect() {
        XCTAssertEqual(Indentation.detect("a\n\tb\n\tc\n  d"), .tabs)
        XCTAssertEqual(Indentation.detect("a\n    b\n  c\n\td"), .spaces)
        XCTAssertNil(Indentation.detect("a\nb\n * c"))
        XCTAssertEqual(Indentation.detect("a\r\n\tb\r\n  c\r\n\td"), .tabs)
    }

    func testIndentationDetectAcrossChunksAndLimit() {
        // 行首两个空格正好跨过 16K 的读取分块
        let filler = String(repeating: "x", count: 16_382) + "\n"
        XCTAssertEqual(Indentation.detect((filler + "  a\n") as NSString), .spaces)
        // 缩进行在扫描范围之外时不算
        let long = String(repeating: "word\n", count: 1_000) + "\tb\n"
        XCTAssertNil(Indentation.detect(long as NSString, maxLength: 1_000))
        XCTAssertEqual(Indentation.detect(long as NSString), .tabs)
    }

    // MARK: 主题文件

    func testHexColor() {
        let color = HexColor("#FF8000")!
        XCTAssertEqual(color.red, 1)
        XCTAssertEqual(color.green, 128.0 / 255, accuracy: 0.0001)
        XCTAssertEqual(color.alpha, 1)
        XCTAssertEqual(color.string, "#FF8000")
        XCTAssertEqual(HexColor("#00000080")!.alpha, 128.0 / 255, accuracy: 0.0001)
        XCTAssertEqual(HexColor("#00000080")!.string, "#00000080")
        XCTAssertEqual(HexColor("fff")!.string, "#FFFFFF")
        XCTAssertNil(HexColor("#12345"))
        XCTAssertNil(HexColor("zzzzzz"))
        XCTAssertLessThan(HexColor("#1E1F22")!.luminance, 0.5)
    }

    func testThemeFileRoundTrip() throws {
        let theme = ThemeFile(name: "Test", appearance: "dark", colors: ["background": "#000000", "keyword": "#FF00FF"])
        XCTAssertEqual(try ThemeFile.decode(theme.encoded()), theme)
        XCTAssertThrowsError(try ThemeFile.decode(Data("{}".utf8)))
        XCTAssertEqual(ThemeFile.fileName(for: "a/b: c"), "a-b- c.json")
        XCTAssertTrue(ThemeFile.allKeys.contains("keyword"))
        XCTAssertTrue(ThemeFile.allKeys.contains("background"))
    }

    // MARK: 用户语法定义

    func testUserSyntaxOverridesAndErrors() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("syntax-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: directory)
            SyntaxDefinitions.reload(userDirectory: nil, extensionOverrides: [:])
        }
        let builtInCount = SyntaxDefinitions.all.count
        try #"{"name": "Toy", "extensions": ["toy"], "keywords": [{"words": ["zap"]}]}"#.write(to: directory.appendingPathComponent("Toy.json"), atomically: true, encoding: .utf8)
        try #"{"name": "Swift", "extensions": ["swift", "swiftx"], "keywords": [{"words": ["only"]}]}"#.write(to: directory.appendingPathComponent("Swift.json"), atomically: true, encoding: .utf8)
        try #"{"name": "Broken", "keywords": [{"regex": "("}]}"#.write(to: directory.appendingPathComponent("Broken.json"), atomically: true, encoding: .utf8)
        try "{ not json".write(to: directory.appendingPathComponent("Bad.json"), atomically: true, encoding: .utf8)

        SyntaxDefinitions.reload(userDirectory: directory, extensionOverrides: ["*.conf": "Toy", ".TOYX": "Toy", "Jenkinsfile": "Toy"])
        XCTAssertEqual(SyntaxDefinitions.all.count, builtInCount + 1)
        XCTAssertEqual(SyntaxDefinitions.detect(fileName: "a.toy", firstLine: nil)?.name, "Toy")
        XCTAssertEqual(SyntaxDefinitions.detect(fileName: "a.swiftx", firstLine: nil)?.name, "Swift")
        let swift = SyntaxDefinitions.named("Swift")!
        XCTAssertEqual(swift.tokenize("only if").map(\.range), [NSRange(location: 0, length: 4)])
        // 扩展名映射
        XCTAssertEqual(SyntaxDefinitions.detect(fileName: "nginx.conf", firstLine: nil)?.name, "Toy")
        XCTAssertEqual(SyntaxDefinitions.detect(fileName: "x.toyx", firstLine: nil)?.name, "Toy")
        XCTAssertEqual(SyntaxDefinitions.detect(fileName: "/p/Jenkinsfile", firstLine: nil)?.name, "Toy")
        // 列表：用户覆盖标记、错误条目
        let entries = SyntaxDefinitions.entries
        XCTAssertEqual(entries.first { $0.name == "Swift" }?.overridesBuiltIn, true)
        XCTAssertEqual(entries.filter { $0.name == "Swift" }.count, 1)
        let errors = entries.filter { $0.error != nil }
        XCTAssertEqual(Set(errors.map(\.name)), ["Bad.json", "Broken"])
        XCTAssertTrue(errors.allSatisfy(\.isUser))
        XCTAssertTrue(errors.first { $0.name == "Bad.json" }!.error!.contains("JSON"))

        SyntaxDefinitions.reload(userDirectory: nil, extensionOverrides: [:])
        XCTAssertEqual(SyntaxDefinitions.all.count, builtInCount)
        XCTAssertNil(SyntaxDefinitions.named("Toy"))
        XCTAssertEqual(SyntaxDefinitions.loadErrors, [])
    }

    func testOverrideKeyNormalization() {
        XCTAssertEqual(SyntaxDefinitions.normalizeOverrideKey(" *.MD "), "md")
        XCTAssertEqual(SyntaxDefinitions.normalizeOverrideKey(".h"), "h")
        XCTAssertEqual(SyntaxDefinitions.normalizeOverrideKey("Dockerfile.dev"), "Dockerfile.dev")
    }
}
