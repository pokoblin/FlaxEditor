import XCTest
@testable import EditorCore

/// 各语言分词快照（样例见 SyntaxSamples）
final class SyntaxSnapshotTests: XCTestCase {
    private func check(_ name: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let definition = SyntaxDefinitions.named(name),
              let source = SyntaxSamples.sources.first(where: { $0.0 == name })?.1 else {
            return XCTFail("缺少 \(name)", file: file, line: line)
        }
        XCTAssertEqual(SyntaxSamples.snapshot(definition, source), expected, file: file, line: line)
    }

    func testSwift() {
        check("Swift", ##"""
        attribute @MainActor
        keyword final
        keyword class
        type View
        type NSView
        comment // 注释 "x"
        keyword let
        string "a // b \"q\""
        number 0x1F
        number 3.5e2
        keyword func
        command f
        type Int
        type Bool
        keyword return
        variable $0
        value nil
        comment /* c */
        """##)
    }

    func testPython() {
        check("Python", ##"""
        attribute @decorator
        keyword def
        command f
        type int
        number 3
        value None
        string """doc "q" # no"""
        string f'{x}#'
        string r"\d"
        comment # comment
        keyword return
        command len
        value True
        value None
        """##)
    }

    func testJavaScript() {
        check("JavaScript", ##"""
        keyword const
        string `t ${x} // no`
        comment // c
        keyword export
        keyword function
        command f
        keyword return
        number 0n
        value null
        keyword new
        type Map
        comment /* b */
        keyword let
        string 'it\'s'
        """##)
    }

    func testTypeScript() {
        check("TypeScript", ##"""
        attribute @Component
        keyword interface
        type P
        type string
        type number
        keyword type
        type K
        keyword keyof
        type P
        keyword const
        type unknown
        value undefined
        keyword as
        type any
        """##)
    }

    func testJSON() {
        check("JSON", ##"""
        attribute "key"
        string "value"
        attribute "n"
        number -1.5e3
        attribute "ok"
        value true
        attribute "x"
        value null
        comment // c
        attribute "arr"
        string "a:b"
        number 2
        """##)
    }

    func testMarkdown() {
        check("Markdown", ##"""
        keyword # Title
        type **bold**
        value *em*
        string `code`
        attribute [link](http://x)
        comment > quote
        number -
        string ```swift⏎let x = 1⏎```
        """##)
    }

    func testShell() {
        check("Shell", ##"""
        comment #!/bin/bash
        variable name
        string "w ${HOME} $1"
        comment # c
        keyword if
        string "$f"
        keyword then
        command echo
        string 'a#b'
        variable $count
        keyword fi
        """##)
    }

    func testHTML() {
        check("HTML", ##"""
        keyword <!DOCTYPE html>
        keyword <a
        attribute href
        string "x.html"
        attribute class
        string 'c'
        keyword >
        character &amp;
        keyword </a
        keyword >
        comment <!-- c -->
        """##)
    }

    func testXML() {
        check("XML", ##"""
        keyword <?xml version="1.0"?>
        keyword <plist
        keyword >
        keyword <key
        keyword >
        keyword </key
        keyword >
        string <![CDATA[ <x> ]]>
        keyword </plist
        keyword >
        """##)
    }

    func testCSS() {
        check("CSS", ##"""
        type .box
        type #id
        type :hover
        attribute color
        number #fff
        attribute margin
        number -1.5em
        number 0
        keyword @media
        attribute max-width
        number 600px
        type :root
        attribute --gap
        command calc
        number 1px
        number 2%
        comment /* c */
        """##)
    }

    func testC() {
        check("C", ##"""
        attribute #include
        string  <stdio.h>
        type int
        command main
        type void
        type char
        character '\n'
        keyword return
        command printf
        string "%d\n"
        number 10UL
        number 0
        number 0
        value NULL
        comment // c
        """##)
    }

    func testCpp() {
        check("C++", ##"""
        keyword template
        keyword typename
        type T
        keyword auto
        string R"x(raw "q" )x"
        comment // c
        keyword namespace
        type string
        command f
        keyword return
        value nullptr
        """##)
    }

    func testObjectiveC() {
        check("Objective-C", ##"""
        attribute @interface
        type Foo
        type NSObject
        attribute @property
        keyword nonatomic
        type BOOL
        comment // c
        type id
        keyword return
        string @"s"
        keyword return
        value nil
        """##)
    }

    func testGo() {
        check("Go", ##"""
        keyword package
        keyword func
        command main
        character 'x'
        string `raw⏎line`
        type Println
        command len
        value nil
        comment // c
        """##)
    }

    func testRust() {
        check("Rust", ##"""
        attribute #[derive(Debug)]
        keyword fn
        variable 'a
        variable 'a
        type str
        type Option
        type u32
        keyword let
        character 'z'
        command println!
        string "{}"
        string r#"raw"#
        type Some
        number 1u32
        """##)
    }

    func testYAML() {
        check("YAML", ##"""
        keyword ---
        attribute name
        string "app"
        comment # c
        attribute list
        attribute key
        number 1.5
        attribute on
        value yes
        attribute anchor
        variable &a
        value ~
        """##)
    }

    func testSQL() {
        check("SQL", ##"""
        keyword SELECT
        command COUNT
        keyword FROM
        variable "users"
        keyword WHERE
        string 'O''Brien'
        keyword AND
        number 18
        comment -- c
        keyword create
        keyword table
        type integer
        keyword primary
        keyword key
        type text
        keyword default
        value null
        """##)
    }

    func testJava() {
        check("Java", ##"""
        attribute @Override
        keyword public
        keyword static
        type void
        command main
        type String
        type char
        character 'a'
        type long
        number 10L
        comment // c
        """##)
    }

    func testKotlin() {
        check("Kotlin", ##"""
        keyword data
        keyword class
        type P
        keyword val
        type String
        keyword fun
        command f
        string "hi $name"
        comment // c
        """##)
    }

    func testMakefile() {
        check("Makefile", ##"""
        variable CC
        type all
        comment # c
        variable $(CC)
        variable $@
        command wildcard
        keyword ifeq
        variable $(OS)
        keyword endif
        """##)
    }

    func testDockerfile() {
        check("Dockerfile", ##"""
        keyword FROM
        number 6
        keyword AS
        comment # comment
        keyword RUN
        string "hi ${NAME}"
        attribute --jobs
        number 4
        """##)
    }
}

/// 只找注释、字符串和字符的分词（tree-sitter 上色时用）要和完整分词里的这几种一致
final class ProtectedTokenizeTests: XCTestCase {
    func testProtectedOnlyMatchesFullTokenize() {
        for (name, source) in SyntaxSamples.sources {
            guard let definition = SyntaxDefinitions.named(name) else { continue }
            let full = definition.tokenize(source).filter(\.kind.isProtected)
            XCTAssertEqual(definition.tokenize(source, protectedOnly: true), full, name)
        }
    }
}

// MARK: - 第二批语言

extension SyntaxSnapshotTests {
    private func checkOutline(_ name: String, _ expected: [String], file: StaticString = #filePath, line: UInt = #line) {
        guard let definition = SyntaxDefinitions.named(name),
              let source = SyntaxSamples.sources.first(where: { $0.0 == name })?.1 else { return }
        let items = definition.outline(source, tokens: definition.tokenize(source), tabWidth: 4)
        XCTAssertEqual(items.map(\.title), expected, file: file, line: line)
    }

    func testCSharp() {
        check("C#", ##"""
        attribute [Serializable
        keyword public
        keyword sealed
        keyword class
        type Point
        comment // c
        keyword public
        type int
        type X
        string "{x}"
        string @"a\b"
        number 0x1F
        character 'c'
        keyword async
        type Task
        type bool
        command Run
        keyword return
        value null
        comment /* b */
        """##)
        checkOutline("C#", ["Point", "Run"])
    }

    func testPHP() {
        check("PHP", ##"""
        attribute <?php
        keyword function
        command greet
        type string
        variable $name
        type string
        comment // c
        keyword return
        string "Hi $name"
        string 'x'
        value NULL
        comment # hash
        """##)
        checkOutline("PHP", ["greet"])
    }

    func testRuby() {
        check("Ruby", ##"""
        keyword class
        type Dog
        type Animal
        comment # c
        keyword def
        number 3
        command puts
        string "w#{n}"
        value :loud
        variable @name
        value nil
        keyword end
        """##)
        checkOutline("Ruby", ["Dog", "bark!"])
    }

    func testLua() {
        check("Lua", ##"""
        keyword local
        keyword function
        command f
        comment -- c
        keyword return
        number 0x10
        keyword and
        string "s"
        keyword or
        string [[long]]
        comment --[[ block ]]
        keyword end
        """##)
        checkOutline("Lua", ["f"])
    }

    func testPerl() {
        check("Perl", ##"""
        keyword sub
        keyword my
        variable $name
        variable @_
        command print
        string "hi $name\n"
        comment # c
        """##)
        checkOutline("Perl", ["hello"])
    }

    func testScala() {
        check("Scala", ##"""
        attribute @main
        keyword case
        keyword class
        type P
        type Int
        keyword def
        string s"v=$n"
        character 'c'
        comment // c
        """##)
        checkOutline("Scala", ["P"])
    }

    func testDart() {
        check("Dart", ##"""
        attribute @override
        type Future
        type void
        command main
        keyword async
        keyword final
        string r'a\b'
        string "x$y"
        keyword return
        value null
        comment // c
        """##)
        checkOutline("Dart", ["main"])
    }

    func testR() {
        check("R", ##"""
        operator <-
        keyword function
        value TRUE
        command print
        operator %in%
        command c
        number 1L
        value NA
        comment # c
        """##)
        checkOutline("R", ["f"])
    }

    func testElixir() {
        check("Elixir", ##"""
        keyword defmodule
        type App.Web
        keyword do
        comment # c
        keyword def
        command run
        keyword when
        command is_atom
        keyword do
        value :ok
        string "v#{x}"
        value nil
        keyword end
        """##)
        checkOutline("Elixir", ["App.Web", "run"])
    }

    func testHaskell() {
        check("Haskell", ##"""
        operator ::
        type IO
        comment -- c
        string "hi"
        comment {- b -}
        """##)
        checkOutline("Haskell", ["main"])
    }

    func testPowerShell() {
        check("PowerShell", ##"""
        keyword function
        keyword param
        attribute [string]
        variable $Path
        command Write-Host
        string "p $Path"
        keyword -eq
        value $true
        comment # c
        """##)
        checkOutline("PowerShell", ["Get-Item2"])
    }

    func testTOML() {
        check("TOML", ##"""
        keyword [tool.poetry]
        comment # c
        property name
        string "app"
        property version.major
        number 1
        property on
        value true
        """##)
        checkOutline("TOML", ["tool.poetry"])
    }

    func testINI() {
        check("INI", ##"""
        comment ; comment
        keyword [section]
        property key
        string "value"
        property flag
        value true
        """##)
        checkOutline("INI", ["section"])
    }

    func testDiff() {
        check("Diff", ##"""
        type --- a/x.txt
        type +++ b/x.txt
        command @@ -1,2 +1,2 @@
        keyword -old
        attribute +new
        """##)
        checkOutline("Diff", ["x.txt", "title"])
    }

    func testLaTeX() {
        check("LaTeX", ##"""
        keyword \section
        comment % c
        string $x^2$
        command \textbf
        keyword \begin
        type equation
        keyword \end
        type equation
        """##)
        checkOutline("LaTeX", ["Intro"])
    }
}

// MARK: - 文档与字幕

extension SyntaxSnapshotTests {
    func testAsciiDoc() {
        check("AsciiDoc", ##"""
        keyword = Document Title
        property :toc:
        comment // line comment
        keyword == Section *One*
        command NOTE:
        attribute <<intro>>
        attribute link:https://x.y[site]
        variable {toc}
        number *
        type *bold*
        value _em_
        string `code`
        number .
        property Term::
        attribute [source,ruby]
        string ----⏎puts "== not a heading"⏎----
        comment ////⏎block comment⏎////
        """##)
        // 代码块里的 == 不算标题
        checkOutline("AsciiDoc", ["Document Title", "Section *One*"])
    }

    func testWebVTT() {
        check("WebVTT", ##"""
        keyword WEBVTT - Sample
        comment NOTE this is⏎a comment
        keyword STYLE
        variable intro
        number 00:00:01.000
        operator -->
        number 00:00:04.000
        property align:
        property position:
        attribute <v Roger>
        character &amp;
        attribute <i>
        attribute </i>
        attribute </v>
        number 00:01:05.500
        operator -->
        number 01:00:06.000
        number 00:01:06.000
        """##)
    }

    func testSRT() {
        check("SRT", ##"""
        variable 1
        number 00:00:01,000
        operator -->
        number 00:00:04,000
        property X1:
        property Y1:
        attribute <i>
        attribute </i>
        attribute {\an8}
        variable 2
        number 00:00:05,000
        operator -->
        number 00:00:06,500
        """##)
    }
}
