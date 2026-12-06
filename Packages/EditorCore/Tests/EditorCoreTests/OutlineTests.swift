import XCTest
@testable import EditorCore

final class OutlineTests: XCTestCase {
    /// 「层级 种类 名称」
    private func outline(_ language: String, _ source: String) -> [String] {
        let definition = SyntaxDefinitions.named(language)!
        let tokens = definition.tokenize(source)
        return definition.outline(source, tokens: tokens).map { "\($0.level) \($0.kind) \($0.title)" }
    }

    func testSwift() {
        let source = """
        // MARK: - 视图
        @MainActor final class Editor: NSView {
            private let s = "func fake()"
            // func commented()
            override init(frame: NSRect) {}
            @objc private static func run(_ x: Int) {}
            func ==(a: A, b: A) -> Bool {}
        }
        extension Editor.Sub {
            struct Inner {}
        }
        """
        XCTAssertEqual(outline("Swift", source), [
            "0 mark 视图", "0 type Editor", "1 function init", "1 function run", "1 function ==",
            "0 type Editor.Sub", "1 type Inner",
        ])
    }

    func testPython() {
        let source = """
        class A:
            def f(self): pass
            async def g(self):
                '''
                def not_this(): pass
                '''
        def top(): pass
        """
        XCTAssertEqual(outline("Python", source), ["0 type A", "1 function f", "1 function g", "0 function top"])
    }

    func testJavaScriptAndTypeScript() {
        let js = """
        export default class Store {
          constructor(a) {}
          async load(id) {
            if (id) { return }
            for (const x of y) {}
          }
        }
        export const handler = async (req, res) => {}
        function helper() {}
        const value = 3;
        """
        XCTAssertEqual(outline("JavaScript", js), [
            "0 type Store", "1 function constructor", "1 function load", "0 function handler", "0 function helper",
        ])
        XCTAssertEqual(outline("TypeScript", "export interface Props { a: string }\ntype Id = string\nconst f = (x: number): number => x\n"),
                       ["0 type Props", "0 type Id", "0 function f"])
    }

    func testGoAndRust() {
        XCTAssertEqual(outline("Go", "type Server struct {}\nfunc (s *Server) Run() error {}\nfunc main() {}\n"),
                       ["0 type Server", "0 function Run", "0 function main"])
        let rust = """
        pub struct Point { x: i32 }
        impl<T: Display> fmt::Display for Wrapper<T> {
            pub fn fmt(&self) {}
        }
        pub(crate) async fn serve() {}
        """
        XCTAssertEqual(outline("Rust", rust), [
            "0 type Point", "0 type impl<T: Display> fmt::Display for Wrapper<T>", "1 function fmt", "0 function serve",
        ])
    }

    func testCFamily() {
        let c = """
        #include <stdio.h>
        struct node {
            int v;
        };
        static int add(int a, int b)
        {
            return a + b;
        }
        int main(void) {
            if (x) {}
            return add(1, 2);
        }
        void declared(int);
        """
        XCTAssertEqual(outline("C", c), ["0 type node", "0 function add", "0 function main"])
        XCTAssertEqual(outline("C++", "namespace app {\nstd::string Foo::name() const {\n}\n}\n"),
                       ["0 type app", "0 function Foo::name"])
        XCTAssertEqual(outline("Objective-C", "@implementation Foo\n#pragma mark - Actions\n- (void)tap:(id)sender {\n}\n@end\n"),
                       ["0 type Foo", "0 mark Actions", "0 function tap:(id)sender"])
    }

    func testMarkdownHeadings() {
        let source = """
        # Title
        text
        ## Section ##
        ```sh
        # not a heading
        ```
        ### Sub
        """
        XCTAssertEqual(outline("Markdown", source), ["0 heading Title", "1 heading Section", "2 heading Sub"])
    }

    func testYAMLTopLevelKeys() {
        XCTAssertEqual(outline("YAML", "# c\nname: x\nlist:\n  - a: 1\n  nested: 2\n\"quoted key\": 3\n"),
                       ["0 key name", "0 key list", "0 key \"quoted key\""])
    }

    func testShellAndMakefile() {
        XCTAssertEqual(outline("Shell", "build() {\n  :\n}\nfunction deploy {\n}\n"), ["0 function build", "0 function deploy"])
        XCTAssertEqual(outline("Makefile", "CC := cc\nall: build\n\tcc x\n.PHONY: all\n"), ["0 function all"])
    }

    func testPlainDefinitionsHaveNoOutline() {
        XCTAssertEqual(outline("JSON", "{\"a\": 1}"), [])
    }

    func testIndexAtLocation() {
        let items = [10, 50, 90].map { OutlineItem(title: "", kind: "function", level: 0, range: NSRange(location: $0, length: 1)) }
        XCTAssertNil(outlineIndex(at: 5, in: items))
        XCTAssertEqual(outlineIndex(at: 10, in: items), 0)
        XCTAssertEqual(outlineIndex(at: 89, in: items), 1)
        XCTAssertEqual(outlineIndex(at: 1000, in: items), 2)
    }
}
