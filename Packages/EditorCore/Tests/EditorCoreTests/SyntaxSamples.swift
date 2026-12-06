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
