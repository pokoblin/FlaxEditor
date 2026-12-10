import Foundation
@testable import EditorCore

/// 各语言的快照样例
enum SyntaxSamples {
    static let sources: [(String, String)] = [
        ("Swift", #"""
        @MainActor final class View: NSView { // 注释 "x"
            let s = "a // b \"q\"", n = 0x1F + 3.5e2
            func f(_ x: Int?) -> Bool { return $0 == nil /* c */ }
        }
        """#),
        ("Python", #"""
        @decorator
        def f(x: int = 3) -> None:
            """doc "q" # no"""
            s = f'{x}#' + r"\d" # comment
            return len([True, None])
        """#),
        ("JavaScript", #"""
        const a = `t ${x} // no`; // c
        export function f(n) { return n > 0n ? null : new Map(); } /* b */
        let s = 'it\'s';
        """#),
        ("TypeScript", #"""
        @Component interface P { name: string; age?: number }
        type K = keyof P; const x: unknown = undefined as any;
        """#),
        ("JSON", #"""
        { "key": "value", "n": -1.5e3, "ok": true, "x": null, // c
          "arr": ["a:b", 2] }
        """#),
        ("Markdown", #"""
        # Title
        Some **bold** and *em* with `code` and [link](http://x).
        > quote
        - item
        ```swift
        let x = 1
        ```
        """#),
        ("Shell", #"""
        #!/bin/bash
        name="w ${HOME} $1" # c
        if [ -f "$f" ]; then echo 'a#b' $count; fi
        """#),
        ("HTML", #"""
        <!DOCTYPE html>
        <a href="x.html" class='c'>Tom &amp; "Jerry"</a><!-- c -->
        """#),
        ("XML", #"""
        <?xml version="1.0"?>
        <plist><key>A</key><![CDATA[ <x> ]]></plist>
        """#),
        ("CSS", #"""
        .box #id a:hover { color: #fff; margin: -1.5em 0; }
        @media (max-width: 600px) { :root { --gap: calc(1px + 2%); } } /* c */
        """#),
        ("C", #"""
        #include <stdio.h>
        int main(void) { char c = '\n'; return printf("%d\n", 10UL) > 0 ? 0 : NULL; } // c
        """#),
        ("C++", #"""
        template <typename T> auto s = R"x(raw "q" )x"; // c
        namespace a { std::string f() { return nullptr; } }
        """#),
        ("Objective-C", #"""
        @interface Foo : NSObject
        @property (nonatomic) BOOL ok; // c
        - (id)f { return @"s"; return nil; }
        """#),
        ("Go", #"""
        package main
        func main() { r := 'x'; s := `raw
        line`; fmt.Println(len(s), r, nil) } // c
        """#),
        ("Rust", #"""
        #[derive(Debug)]
        fn f<'a>(x: &'a str) -> Option<u32> { let c = 'z'; println!("{}", r#"raw"#); Some(1u32) }
        """#),
        ("YAML", #"""
        ---
        name: "app" # c
        list:
          - key: 1.5
            on: yes
        anchor: &a ~
        """#),
        ("SQL", #"""
        SELECT id, COUNT(*) FROM "users" WHERE name = 'O''Brien' AND age > 18; -- c
        create table t (id integer primary key, v text default null);
        """#),
        ("Java", #"""
        @Override public static void main(String[] args) { char c = 'a'; long n = 10L; } // c
        """#),
        ("Kotlin", #"""
        data class P(val name: String) { fun f() = "hi $name".length } // c
        """#),
        ("Makefile", #"""
        CC := clang
        all: build # c
        	$(CC) -o $@ $(wildcard *.c)
        ifeq ($(OS),mac)
        endif
        """#),
        ("Dockerfile", #"""
        FROM swift:6 AS build
        # comment
        RUN echo "hi ${NAME}" && make --jobs=4
        """#),
        ("C#", #"""
        [Serializable] public sealed class Point { // c
            public int X => $"{x}" == @"a\b" ? 0x1F : 'c';
            async Task<bool> Run() { return null; } /* b */
        }
        """#),
        ("PHP", #"""
        <?php
        function greet(string $name): ?string { // c
            return "Hi $name" . 'x' ?? NULL; # hash
        }
        """#),
        ("Ruby", #"""
        class Dog < Animal # c
          def bark!(n = 3) = puts "w#{n}", :loud, @name, nil
        end
        """#),
        ("Lua", #"""
        local function f(t) -- c
          return #t > 0x10 and "s" or [[long]] --[[ block ]]
        end
        """#),
        ("Perl", #"""
        sub hello { my ($name) = @_; print "hi $name\n"; } # c
        """#),
        ("Scala", #"""
        @main case class P(n: Int) { def f = s"v=$n" + 'c' } // c
        """#),
        ("Dart", #"""
        @override Future<void> main() async { final s = r'a\b' + "x$y"; return null; } // c
        """#),
        ("R", #"""
        f <- function(x = TRUE) { print(x %in% c(1L, NA)) } # c
        """#),
        ("Elixir", #"""
        defmodule App.Web do # c
          def run(x) when is_atom(x), do: {:ok, "v#{x}", nil}
        end
        """#),
        ("Haskell", #"""
        main :: IO () -- c
        main = putStrLn "hi" >> pure () {- b -}
        """#),
        ("PowerShell", #"""
        function Get-Item2 { param([string]$Path) Write-Host "p $Path" -eq $true } # c
        """#),
        ("TOML", #"""
        [tool.poetry] # c
        name = "app"
        version.major = 1
        on = true
        """#),
        ("INI", #"""
        ; comment
        [section]
        key = "value"
        flag = true
        """#),
        ("Diff", #"""
        --- a/x.txt
        +++ b/x.txt
        @@ -1,2 +1,2 @@ title
         same
        -old
        +new
        """#),
        ("LaTeX", #"""
        \section{Intro} % c
        Text $x^2$ and \textbf{b}.
        \begin{equation} a \end{equation}
        """#),
        ("AsciiDoc", #"""
        = Document Title
        :toc: left
        // line comment
        == Section *One*

        NOTE: See <<intro>> and link:https://x.y[site] with {toc}.

        * item with *bold* and _em_ and `code`
        . step
        Term:: definition

        [source,ruby]
        ----
        puts "== not a heading"
        ----

        ////
        block comment
        ////
        """#),
        ("WebVTT", #"""
        WEBVTT - Sample

        NOTE this is
        a comment

        STYLE
        ::cue { color: red }

        intro
        00:00:01.000 --> 00:00:04.000 align:start position:10%
        <v Roger>Hello &amp; <i>welcome</i></v>

        00:01:05.500 --> 01:00:06.000
        Line 2 <00:01:06.000>later
        """#),
        ("SRT", #"""
        1
        00:00:01,000 --> 00:00:04,000 X1:10 Y1:20
        <i>Hello</i> {\an8}top

        2
        00:00:05,000 --> 00:00:06,500
        World 42
        """#),
    ]
    /// 记号快照：每行「种类 文本」
    static func snapshot(_ definition: SyntaxDefinition, _ source: String) -> String {
        let text = source as NSString
        return definition.tokenize(source).map { token in
            let piece = text.substring(with: token.range).replacingOccurrences(of: "\n", with: "⏎")
            return "\(token.kind.rawValue) \(piece)"
        }.joined(separator: "\n")
    }
}
