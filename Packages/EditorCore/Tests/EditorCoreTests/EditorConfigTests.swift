import XCTest
@testable import EditorCore

final class EditorConfigTests: XCTestCase {
    private func assertMatch(_ glob: String, _ matching: [String], not others: [String] = [], line: UInt = #line) {
        let glob = EditorConfigGlob(glob)
        for path in matching { XCTAssertTrue(glob.matches(path), "should match \(path)", line: line) }
        for path in others { XCTAssertFalse(glob.matches(path), "should not match \(path)", line: line) }
    }

    /// files：目录 → .editorconfig 内容
    private func resolve(_ path: String, _ files: [String: String]) -> EditorConfigProperties {
        EditorConfigProperties.resolve(path: path) { files[$0].map(EditorConfigFile.init) }.properties
    }

    // MARK: 解析

    func testParsesSectionsAndComments() {
        let file = EditorConfigFile("\u{FEFF}# comment\r\nROOT = True\r\n; other\r\n[*.swift]\r\n  Indent_Style=space  \r\nnot a pair\r\nempty =\r\n[a[b]c]\r\nx = a = b ; c # d\r\n")
        XCTAssertTrue(file.isRoot)
        XCTAssertEqual(file.sections.map(\.glob), ["*.swift", "a[b]c"])
        XCTAssertEqual(file.sections[0].pairs, [.init(key: "indent_style", value: "space"), .init(key: "empty", value: "")])
        XCTAssertEqual(file.sections[1].pairs, [.init(key: "x", value: "a = b ; c # d")], "行内注释是值的一部分")
    }

    func testRootOnlyCountsInPreamble() {
        XCTAssertFalse(EditorConfigFile("[*]\nroot = true").isRoot)
        XCTAssertFalse(EditorConfigFile("root = yes").isRoot)
        XCTAssertFalse(EditorConfigFile("").isRoot)
        XCTAssertFalse(EditorConfigFile("root = true\nroot = false").isRoot)
    }

    // MARK: 通配符

    func testStarAndDepth() {
        assertMatch("*", ["a", "x/y/z.txt", ".hidden"])
        assertMatch("*.c", ["a.c", "x/y/a.c", ".c"], not: ["a.cc", "a.c/b"])
        assertMatch("a*e.c", ["ae.c", "abcde.c", "x/abe.c"], not: ["a/e.c", "abcd.c"])
        assertMatch("Makefile", ["Makefile", "x/Makefile"], not: ["makefile", "xMakefile", "Makefile.am"])
    }

    func testSlashMakesPatternRelative() {
        for glob in ["sub/*.c", "/sub/*.c"] {
            assertMatch(glob, ["sub/a.c"], not: ["a.c", "x/sub/a.c", "sub/x/a.c"])
        }
        assertMatch("/a.c", ["a.c"], not: ["x/a.c"])
        assertMatch("sub/", [], not: ["sub/a", "sub"])
        assertMatch("{a/b,c}", ["a/b", "c"], not: ["x/c", "x/a/b"])
    }

    func testGlobstar() {
        assertMatch("a**z.c", ["az.c", "abz.c", "a/b/z.c", "x/a/z.c"], not: ["b/z.c"])
        assertMatch("b/**z.c", ["b/z.c", "b/x/yz.c"], not: ["bz.c", "x/b/z.c"])
        assertMatch("c/**/z.c", ["c/z.c", "c/x/z.c", "c/x/y/z.c"], not: ["cz.c", "c/xz.c"])
        assertMatch("**/z.c", ["z.c", "x/z.c", "x/y/z.c"], not: ["az.c"])
        assertMatch("d/**", ["d/a", "d/a/b"], not: ["d", "x/d/a"])
    }

    func testQuestionMark() {
        assertMatch("a?c", ["abc", "a中c", "a👍🏽c"], not: ["ac", "abbc", "a/c"])
    }

    func testBrackets() {
        assertMatch("[ab].x", ["a.x", "b.x"], not: ["c.x", "ab.x"])
        assertMatch("[!ab].x", ["c.x"], not: ["a.x", ".x"])
        assertMatch("[d-g].x", ["d.x", "f.x", "g.x"], not: ["c.x", "h.x", "-.x"])
        assertMatch("[!d-g].x", ["c.x", "-.x"], not: ["e.x"])
        assertMatch("[-a].x", ["-.x", "a.x"], not: ["b.x"])
        assertMatch("[ab*c{1..2}].x", ["*.x", "{.x", "1.x", "..x"], not: ["3.x", "aa.x"])
        assertMatch(#"[a\]].x"#, ["].x", "a.x"], not: [#"\.x"#])
        assertMatch("[abc", ["[abc"], not: ["a"])
        assertMatch("ab[/c", ["ab[/c"])
        assertMatch("ab[e/]cd.i", ["ab[e/]cd.i"], not: ["ab/cd.i", "abecd.i"])
        assertMatch("[]x", ["[]x"])
    }

    func testBraces() {
        assertMatch("*.{py,js,html}", ["a.py", "x/a.js", "a.html"], not: ["a.pyc", "a."])
        assertMatch("{single}.b", ["{single}.b"], not: ["single.b"])
        assertMatch("{}.c", ["{}.c"], not: [".c"])
        assertMatch("a{b,c,}.d", ["ab.d", "ac.d", "a.d"], not: ["a,.d"])
        assertMatch("{word,{also},this}.g", ["word.g", "{also}.g", "this.g"], not: ["also.g", "word,this.g"])
        assertMatch("{a{b,c{d,e}},f}.x", ["ab.x", "acd.x", "ace.x", "f.x"], not: ["a.x", "ac.x", "d.x"])
        assertMatch("{.f", ["{.f"])
        assertMatch("a}.f", ["a}.f"])
        assertMatch("{a,b", ["{a,b"], not: ["a", "b"])
        assertMatch("{*.a,[xy]?}", ["q.a", "x1", "y2"], not: ["z1", "x"])
        assertMatch("{[a,b],c}.x", ["a.x", ",.x", "c.x"])
    }

    func testNumberRanges() {
        assertMatch("{3..120}", ["3", "15", "60", "120", "x/7"], not: ["1", "2", "121", "060", "5a", "a5", "-5"])
        assertMatch("f{-2..2}.c", ["f-2.c", "f0.c", "f2.c", "f+1.c"], not: ["f-3.c", "f3.c", "f.c"])
        assertMatch("{3..1}", ["{3..1}"], not: ["2", "3"])
        assertMatch("{-4..-5}", ["{-4..-5}"], not: ["-4"])
        assertMatch("{a..c}", ["{a..c}"], not: ["b"])
        assertMatch("{x,{1..3}}.c", ["x.c", "2.c"], not: ["4.c"])
        assertMatch("{1..99999999999999999999}", ["{1..99999999999999999999}"], not: ["5"])
    }

    func testEscapes() {
        assertMatch(#"a\*b"#, ["a*b"], not: ["axb"])
        assertMatch(#"\{a,b}"#, ["{a,b}"], not: ["a"])
        assertMatch(#"{a\,b,c}"#, ["a,b", "c"], not: ["a"])
        assertMatch(#"\[a]\?"#, ["[a]?"], not: ["ax"])
        assertMatch(#"a\\b"#, [#"a\b"#])
    }

    /// 回溯实现会在这里卡死
    func testPathologicalPatternIsFast() {
        let name = String(repeating: "a", count: 200)
        let start = Date()
        assertMatch(String(repeating: "*a", count: 80) + "b", [], not: [name])
        assertMatch(String(repeating: "{a,a,*}", count: 60) + "b", [], not: [name])
        assertMatch(String(repeating: "{", count: 1000) + "a" + String(repeating: "}", count: 1000), [], not: [name])
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    // MARK: 合并

    func testNearestFileAndLaterSectionWin() {
        let files = [
            "/p": "[*]\nindent_size = 2\nindent_style = tab\nend_of_line = lf",
            "/p/a": "[*]\nindent_size = 4\n[*.c]\nindent_size = 8\n[*.h]\nindent_size = 6",
        ]
        let properties = resolve("/p/a/x.c", files)
        XCTAssertEqual(properties.indentSize, .columns(8))
        XCTAssertEqual(properties.indentStyle, .tabs)
        XCTAssertEqual(properties.endOfLine, .lf)
        XCTAssertEqual(properties.sources, ["/p/a", "/p"])
        XCTAssertEqual(resolve("/p/x.c", files).sources, ["/p"])
        XCTAssertEqual(resolve("/p/x.c", files).indentSize, .columns(2))
    }

    func testRootStopsTheSearch() {
        let files = ["/": "[*]\ntab_width = 3", "/p": "root = true\n[*]\nindent_style = space", "/p/a": "[*.c]\ncharset = latin1"]
        let result = EditorConfigProperties.resolve(path: "/p/a/x.c") { files[$0].map(EditorConfigFile.init) }
        XCTAssertNil(result.properties.tabWidth)
        XCTAssertEqual(result.properties.indentStyle, .spaces)
        XCTAssertEqual(result.directories, ["/p/a", "/p"])
        XCTAssertEqual(resolve("/q/x", files).tabWidth, 3, "一直找到根目录")
    }

    func testSectionsAreRelativeToTheirFile() {
        let files = ["/p": "[src/*.c]\ntab_width = 3\n[x.c]\ntab_width = 5"]
        XCTAssertEqual(resolve("/p/src/a.c", files).tabWidth, 3)
        XCTAssertEqual(resolve("/p/lib/src/a.c", files).tabWidth, nil)
        XCTAssertEqual(resolve("/p/lib/x.c", files).tabWidth, 5)
        XCTAssertEqual(resolve("/x.c", ["/": "[/x.c]\ntab_width = 7"]).tabWidth, 7)
    }

    func testUnset() {
        let files = ["/p": "[*]\nindent_size = 2\nindent_style = tab", "/p/a": "[*]\nindent_size = UNSET"]
        XCTAssertNil(resolve("/p/a/x", files).indentSize)
        XCTAssertEqual(resolve("/p/a/x", files).indentStyle, .tabs)
        XCTAssertEqual(resolve("/p/a/x", files).sources, ["/p"], "只写了 unset 的文件不算来源")
        XCTAssertNil(resolve("/p/x", ["/p": "[*]\ntab_width = 2\n[x]\ntab_width = unset"]).tabWidth)
    }

    func testValues() {
        let all = resolve("/x", ["/": "[*]\nINDENT_STYLE = Tab\nindent_size = TAB\ntab_width = 8\nend_of_line = CRLF\ncharset = UTF-8-BOM\ntrim_trailing_whitespace = True\ninsert_final_newline = FALSE\nspelling_language = en"])
        XCTAssertEqual(all.indentStyle, .tabs)
        XCTAssertEqual(all.indentSize, .tab)
        XCTAssertEqual(all.tabWidth, 8)
        XCTAssertEqual(all.endOfLine, .crlf)
        XCTAssertEqual(all.charset, .utf8BOM)
        XCTAssertEqual(all.trimTrailingWhitespace, true)
        XCTAssertEqual(all.insertFinalNewline, false)

        let invalid = resolve("/x", ["/": "[*]\nindent_style = both\nindent_size = 0\ntab_width = -2\nend_of_line = nl\ncharset = gbk\ntrim_trailing_whitespace = yes\ninsert_final_newline =\nindent_size = 2 ; two"])
        XCTAssertTrue(invalid.isEmpty)
        XCTAssertEqual(invalid, EditorConfigProperties())
        XCTAssertEqual(resolve("/x", ["/": "[*]\ntab_width = 100000"]).tabWidth, 32)
    }

    // MARK: 缩进

    private func indent(_ config: String, detected: IndentStyle? = nil, spaces: Bool = true) -> IndentSettings {
        IndentSettings(config: resolve("/x", ["/": "[*]\n" + config]), detected: detected, tabWidth: 4, insertsSpaces: spaces)
    }

    func testIndentPriority() {
        XCTAssertEqual(indent("").unit, "    ")
        XCTAssertEqual(indent("", spaces: false).unit, "\t")
        XCTAssertEqual(indent("", detected: .tabs).unit, "\t", "识别结果优先于全局设置")
        XCTAssertEqual(indent("indent_style = space", detected: .tabs).unit, "    ", ".editorconfig 优先于识别结果")
        XCTAssertEqual(indent("indent_size = 2", detected: .tabs).unit, "\t", "没写 indent_style 时仍按识别结果")
        XCTAssertEqual(indent("indent_size = 2", detected: .tabs).tabWidth, 2)
    }

    func testIndentWidths() {
        let two = indent("indent_style = space\nindent_size = 2\ntab_width = 8")
        XCTAssertEqual([two.tabWidth, two.indentWidth], [8, 2])
        XCTAssertEqual(two.unit, "  ")
        XCTAssertEqual(indent("indent_style = tab\nindent_size = 8").tabWidth, 8)
        XCTAssertEqual(indent("indent_style = space\nindent_size = tab\ntab_width = 3").unit, "   ")
        XCTAssertEqual(indent("indent_style = space\nindent_size = tab").unit, "    ", "没写 tab_width 时用全局宽度")
    }
}
