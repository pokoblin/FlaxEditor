import XCTest
@testable import EditorCore

final class TabListTests: XCTestCase {
    func testOpenInsertsAfterCurrentAndSelects() {
        var list = TabList()
        list.open("a"); list.open("b"); list.select("a"); list.open("c")
        XCTAssertEqual(list.ids, ["a", "c", "b"])
        XCTAssertEqual(list.current, "c")
        // 已打开的直接切过去
        list.open("b")
        XCTAssertEqual(list.ids, ["a", "c", "b"])
        XCTAssertEqual(list.current, "b")
    }

    func testRenameOntoOpenTabToTheLeft() {
        // new 在 old 左边且已打开：先关掉 new，old 的下标随之左移
        var list = TabList()
        list.open("a"); list.open("b")
        list.rename("b", to: "a")
        XCTAssertEqual(list.ids, ["a"])
        XCTAssertEqual(list.current, "a")

        var three = TabList()
        three.open("x"); three.open("y"); three.open("z"); three.select("z")
        three.rename("z", to: "x")
        XCTAssertEqual(three.ids, ["y", "x"])
        XCTAssertEqual(three.current, "x")
    }

    func testPreviewReplacesPreview() {
        var list = TabList()
        list.open("a")
        XCTAssertNil(list.open("p1", preview: true))
        XCTAssertEqual(list.open("p2", preview: true), "p1")
        XCTAssertEqual(list.ids, ["a", "p2"])
        XCTAssertTrue(list.tab("p2")!.isPreview)
        // 固定后不再被替换
        list.pin("p2")
        XCTAssertNil(list.open("p3", preview: true))
        XCTAssertEqual(list.ids, ["a", "p2", "p3"])
        // 预览打开已固定的标签不会变回预览；固定方式打开预览标签会固定它
        list.open("a", preview: true)
        XCTAssertFalse(list.tab("a")!.isPreview)
        list.open("p3")
        XCTAssertFalse(list.tab("p3")!.isPreview)
    }

    func testCloseSelectsMostRecent() {
        var list = TabList()
        list.open("a"); list.open("b"); list.open("c")
        list.select("a"); list.select("c")
        XCTAssertEqual(list.close("c"), "a")
        XCTAssertEqual(list.recentOpen, ["a", "b"])
        XCTAssertEqual(list.close("b"), "a")
        XCTAssertNil(list.close("a"))
        XCTAssertTrue(list.tabs.isEmpty)
    }

    func testCloseOthersAndRight() {
        var list = TabList()
        ["a", "b", "c", "d"].forEach { list.open($0) }
        list.select("b")
        XCTAssertEqual(list.closeRight(of: "b"), ["c", "d"])
        XCTAssertEqual(list.ids, ["a", "b"])
        list.open("e")
        XCTAssertEqual(list.closeOthers("e"), ["a", "b"])
        XCTAssertEqual(list.ids, ["e"])
        XCTAssertEqual(list.current, "e")
    }

    func testReopenClosed() {
        var list = TabList()
        ["a", "b", "c"].forEach { list.open($0) }
        list.close("b"); list.close("c")
        XCTAssertEqual(list.popClosed(), "c")
        list.open("c")
        // 不可用（文件已删除）的跳过
        XCTAssertNil(list.popClosed { $0 != "b" })
        XCTAssertTrue(list.closed.isEmpty)
    }

    func testClosedLimit() {
        var list = TabList()
        (0..<30).forEach { list.open("f\($0)") }
        (0..<30).forEach { list.close("f\($0)") }
        XCTAssertEqual(list.closed.count, TabList.closedLimit)
        XCTAssertEqual(list.closed.last, "f29")
    }

    func testNavigation() {
        var list = TabList()
        ["a", "b", "c"].forEach { list.open($0) }
        XCTAssertEqual(list.neighbor(offset: 1), "a")
        XCTAssertEqual(list.neighbor(offset: -1), "b")
        XCTAssertEqual(list.tab(number: 2), "b")
        XCTAssertNil(list.tab(number: 5))
        XCTAssertEqual(list.tab(number: 9), "c")
        list.move(from: 0, to: 2)
        XCTAssertEqual(list.ids, ["b", "c", "a"])
        // show 不改最近使用
        list.select("b"); list.show("a")
        XCTAssertEqual(list.current, "a")
        XCTAssertEqual(list.recentOpen.first, "b")
    }

    func testRename() {
        var list = TabList()
        list.open("a"); list.open("b")
        list.rename("b", to: "c")
        XCTAssertEqual(list.ids, ["a", "c"])
        XCTAssertEqual(list.current, "c")
    }

    func testCodable() throws {
        var list = TabList()
        list.open("a"); list.open("b", preview: true)
        let decoded = try JSONDecoder().decode(TabList.self, from: JSONEncoder().encode(list))
        XCTAssertEqual(decoded, list)
    }

    // MARK: 标题

    func testTitlesDisambiguate() {
        let titles = TabTitles.titles(for: ["/p/src/a/index.js", "/p/src/b/index.js", "/p/README.md", "/p/x/lib/util.swift", "/p/y/lib/util.swift"])
        XCTAssertEqual(titles["/p/README.md"], "README.md")
        XCTAssertEqual(titles["/p/src/a/index.js"], "index.js — a")
        XCTAssertEqual(titles["/p/src/b/index.js"], "index.js — b")
        XCTAssertEqual(titles["/p/x/lib/util.swift"], "util.swift — x/lib")
        XCTAssertEqual(titles["/p/y/lib/util.swift"], "util.swift — y/lib")
    }

    // MARK: 会话

    func testSessionRoundTrip() {
        var list = TabList()
        list.open("/root/a.swift"); list.open("/root/dir/b.md", preview: true); list.open("/elsewhere/c.txt")
        list.select("/root/a.swift")
        let session = TabSession(list: list, root: "/root", selections: ["/root/dir/b.md": 42])
        XCTAssertEqual(session.entries, [
            TabSession.Entry(path: "a.swift", selection: 0, isPreview: false),
            TabSession.Entry(path: "dir/b.md", selection: 42, isPreview: true),
        ])
        XCTAssertEqual(session.current, "a.swift")
        XCTAssertEqual(TabSession.decode(session.encoded()!), session)
        XCTAssertNil(TabSession.decode(Data("x".utf8)))
    }
}
