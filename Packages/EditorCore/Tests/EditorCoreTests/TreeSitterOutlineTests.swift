import XCTest
@testable import EditorCore
import EditorGrammars

final class TreeSitterOutlineTests: XCTestCase {
    override class func setUp() { EditorGrammars.enable() }

    private func structure(_ grammar: String, _ source: String) -> TreeSitterStructure {
        let session = TreeSitterHighlightSession(grammar: grammar)!
        session.replace(with: source as NSString)
        return session.structure()!
    }

    /// 「层级 种类 名称」
    private func outline(_ grammar: String, _ source: String) -> [String] {
        structure(grammar, source).outline.map { "\($0.level) \($0.kind) \($0.title)" }
    }

    /// 各折叠块首行的行号（1 起）和隐藏部分的首尾文字
    private func folds(_ grammar: String, _ source: String) -> [String] {
        let text = source as NSString
        return structure(grammar, source).folds.map { fold in
            let line = text.substring(to: fold.headerStart).components(separatedBy: "\n").count
            let hidden = text.substring(with: fold.range)
            return "\(line): \(hidden.trimmingCharacters(in: .whitespacesAndNewlines).prefix(8))…\(String(text.substring(from: NSMaxRange(fold.range)).prefix(1)))"
        }
    }

    func testAllOutlineQueriesCompile() {
        for name in TreeSitterGrammars.names where !["html", "markdown_inline"].contains(name) {
            XCTAssertTrue(TreeSitterGrammars.hasOutline(name), "\(name): \(TreeSitterGrammars.outlineFailure(for: name) ?? "missing")")
        }
    }

    func testSwift() {
        let source = """
        @MainActor
        final class Editor: NSView {
            private let s = "func fake()"
            // func commented()
            override init(
                frame: NSRect
            ) {}
            @objc private static func run(_ x: Int) {}
            func ==(a: A, b: A) -> Bool { true }
            deinit {}
        }
        extension Editor.Sub {
            struct Inner {}
        }
        protocol P { func f() }
        """
        XCTAssertEqual(outline("swift", source), [
            "0 type Editor", "1 function init", "1 function run", "1 function ==", "1 function deinit",
            "0 type Editor.Sub", "1 type Inner", "0 type P", "1 function f",
        ])
    }

    func testSwiftFoldsMultilineCallsAndComments() {
        let source = """
        /*
         block
         */
        let x = foo(
            a,
            b
        )
        """
        XCTAssertEqual(folds("swift", source), ["1: block\n *…\n", "4: a,\n    b…)"])
    }

    func testPython() {
        let source = """
        @decorator
        class A(Base):
            def method(self,
                       x):
                pass

            async def other(self): pass

        def top():
            def inner():
                s = "def fake():"
        """
        XCTAssertEqual(outline("python", source), [
            "0 type A", "1 function method", "1 function other", "0 function top", "1 function inner",
        ])
    }

    func testJavaScript() {
        let source = """
        export default class Widget extends Base {
          #count = 0;
          static create() {}
          handle = (e) => {};
          get value() { return 1 }
        }
        export const helper = async (a) => a;
        function* gen() {}
        const obj = { method() {} };
        """
        XCTAssertEqual(outline("javascript", source), [
            "0 type Widget", "1 function create", "1 function handle", "1 function value",
            "0 function helper", "0 function gen", "0 function method",
        ])
    }

    func testTypeScript() {
        let source = """
        export interface Shape { area(): number }
        type Id = string;
        enum Color { Red }
        namespace NS {
          export abstract class Base<T> {
            abstract draw(): void;
            private run = (): void => {};
            method(): void {}
          }
        }
        """
        XCTAssertEqual(outline("typescript", source), [
            "0 type Shape", "0 type Id", "0 type Color", "0 type NS", "1 type Base",
            "2 function draw", "2 function run", "2 function method",
        ])
        XCTAssertEqual(outline("tsx", "const App = () => <div />;\nfunction B() {}"), ["0 function App", "0 function B"])
    }

    func testGo() {
        let source = """
        package main

        type Server struct {
            addr string
        }

        func (s *Server) Start() error {
            return nil
        }

        func main() {}
        """
        XCTAssertEqual(outline("go", source), ["0 type Server", "0 function (s *Server) Start", "0 function main"])
    }

    func testRust() {
        let source = """
        pub struct Point { x: i32 }
        impl fmt::Display for Point {
            fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result { Ok(()) }
        }
        impl<T> Wrapper<T> {
            pub async fn new(
                value: T,
            ) -> Self { todo!() }
        }
        trait Shape { fn area(&self) -> f64; }
        mod tests { fn helper() {} }
        macro_rules! square { ($x:expr) => { $x * $x }; }
        """
        XCTAssertEqual(outline("rust", source), [
            "0 type Point", "0 type impl fmt::Display for Point", "1 function fmt", "0 type impl Wrapper<T>", "1 function new",
            "0 type Shape", "1 function area", "0 type tests", "1 function helper", "0 function square",
        ])
    }

    func testCAndCpp() {
        let c = """
        struct node {
            int value;
        };
        static char *name(int id) {
            return 0;
        }
        int main(void) { return 0; }
        """
        XCTAssertEqual(outline("c", c), ["0 type node", "0 function name", "0 function main"])
        let cpp = """
        namespace app {
        class Widget : public Base {
        public:
            void draw() const override {}
        };
        const std::string &Widget::title() { return t; }
        Widget::~Widget() {}
        }
        """
        XCTAssertEqual(outline("cpp", cpp), [
            "0 type app", "1 type Widget", "2 function draw", "1 function Widget::title", "1 function Widget::~Widget",
        ])
    }

    func testScalaAndBash() {
        let scala = """
        object Main {
          case class Point(x: Int)
          trait Shape { def area: Double }
          def main(args: Array[String]): Unit = {}
        }
        """
        XCTAssertEqual(outline("scala", scala), ["0 type Main", "1 type Point", "1 type Shape", "2 function area", "1 function main"])
        XCTAssertEqual(outline("bash", "build() {\n  echo hi\n}\nfunction deploy {\n  :\n}\n"), ["0 function build", "0 function deploy"])
    }

    func testMarkdownHeadings() {
        let source = """
        # Title

        ```swift
        // # not a heading
        func f() {}
        ```

        Sub
        ---

        ### Deep ###

        ## C#
        """
        XCTAssertEqual(outline("markdown", source), ["0 heading Title", "1 heading Sub", "2 heading Deep", "1 heading C#"])
    }

    func testKeysOnlyTwoLevelsDeep() {
        let yaml = """
        name: app
        services:
          web:
            image: nginx
            ports:
              - 80
        """
        XCTAssertEqual(outline("yaml", yaml), ["0 key name", "0 key services", "1 key web"])
        let json = """
        {"a": 1, "b": {"c": {"d": 2}}}
        """
        XCTAssertEqual(outline("json", json), ["0 key a", "0 key b", "1 key c"])
    }

    func testCSS() {
        XCTAssertEqual(outline("css", ".a, .b > c { color: red }\n@media (max-width: 1px) {\n  #x { top: 0 }\n}\n@keyframes spin { }"),
                       ["0 type .a, .b > c", "0 type #x", "0 type spin"])
    }

    func testMarksAreMergedWithLevels() {
        let source = "class A {\n    // MARK: - Part\n    func f() {}\n}\n"
        let structure = structure("swift", source)
        let mark = OutlineItem(title: "Part", kind: "mark", level: 1, range: NSRange(location: 25, length: 4))
        XCTAssertEqual(structure.outline(addingMarks: [mark]).map { "\($0.level) \($0.kind) \($0.title)" },
                       ["0 type A", "1 mark Part", "1 function f"])
    }
}
