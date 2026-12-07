import XCTest
@testable import EditorCore

final class SelectionInstancesTests: XCTestCase {
    private func ranges(_ text: String, select target: String, occurrence: Int = 0,
                        _ options: SelectionInstances.Options = .init()) -> [String]? {
        let ns = text as NSString
        var search = NSRange(location: 0, length: ns.length)
        var found = NSRange(location: NSNotFound, length: 0)
        for _ in 0...occurrence {
            found = ns.range(of: target, range: search)
            search = NSRange(location: NSMaxRange(found), length: ns.length - NSMaxRange(found))
        }
        return SelectionInstances.find(found, in: ns, options: options).map { $0.ranges.map { "\($0.location)" } }
    }

    func testWholeWord() {
        let text = "count counter count recount Count count"
        // 选中整词 count：只匹配整词，区分大小写，不含自己
        XCTAssertEqual(ranges(text, select: "count"), ["14", "34"])
        // 半个单词（counter 里的 count）不触发
        let ns = text as NSString
        XCTAssertNil(SelectionInstances.find(NSRange(location: 6, length: 5), in: ns))
        // 不区分大小写
        XCTAssertEqual(ranges(text, select: "count", .init(caseSensitive: false)), ["14", "28", "34"])
    }

    func testMultipleWordsAndSymbols() {
        let text = "foo bar; foo bar; foo.bar"
        XCTAssertEqual(ranges(text, select: "foo bar"), ["9"])
        // 首尾不是单词字符不触发（整词模式）
        XCTAssertNil(ranges(text, select: "bar;"))
        // 单个字符不触发
        XCTAssertNil(ranges("a b a", select: "a"))
    }

    func testPartialMode() {
        let options = SelectionInstances.Options(wholeWord: false, minLength: 3)
        let text = "counter recount count"
        let ns = text as NSString
        let result = SelectionInstances.find(NSRange(location: 0, length: 5), in: ns, options: options)
        XCTAssertEqual(result?.ranges.map(\.location), [10, 16])
        // 不够最少字符数
        XCTAssertNil(SelectionInstances.find(NSRange(location: 0, length: 2), in: ns, options: options))
        // 部分模式下符号也能高亮
        XCTAssertEqual(ranges("a->b c->d", select: "->", .init(wholeWord: false)), ["6"])
    }

    func testSkips() {
        XCTAssertNil(ranges("ab\ncd ab\ncd", select: "ab\ncd"), "跨行不高亮")
        XCTAssertNil(ranges("x    y    z", select: "    ", .init(wholeWord: false)), "纯空白不高亮")
        let long = String(repeating: "a", count: 300)
        XCTAssertNil(ranges(long + " " + long, select: long), "太长不高亮")
    }

    func testUnicodeWords() {
        // 中文也是单词字符：选中整段中文词
        XCTAssertEqual(ranges("你好 世界 你好", select: "你好"), ["6"])
        // 正则特殊字符按字面匹配
        XCTAssertEqual(ranges("a.b axb a.b", select: "a.b", .init(wholeWord: false)), ["8"])
    }

    func testLimitAndCancel() {
        let text = Array(repeating: "item", count: 100).joined(separator: " ") as NSString
        let selection = NSRange(location: 0, length: 4)
        let limited = SelectionInstances.find(selection, in: text, limit: 10)
        XCTAssertEqual(limited?.ranges.count, 10)
        XCTAssertEqual(limited?.isTruncated, true)
        XCTAssertEqual(SelectionInstances.find(selection, in: text)?.ranges.count, 99)
        XCTAssertNil(SelectionInstances.find(selection, in: text, isCancelled: { true }))
        // 只在给定范围里找
        let near = SelectionInstances.find(selection, in: text, searchRange: NSRange(location: 0, length: 50))
        XCTAssertEqual(near?.ranges.count, 9)
    }

    func testLargeFilePerformance() {
        let line = "    let value = compute(input, value) + other.value\n"
        let text = String(repeating: line, count: 80_000) as NSString  // ≈ 4MB
        let selection = (text as NSString).range(of: "value")
        var result: SelectionInstances.Result?
        measure { result = SelectionInstances.find(selection, in: text) }
        XCTAssertEqual(result?.ranges.count, 5000)
        XCTAssertEqual(result?.isTruncated, true)
    }
}
