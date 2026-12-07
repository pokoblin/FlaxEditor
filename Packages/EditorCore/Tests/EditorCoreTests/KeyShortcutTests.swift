import XCTest
@testable import EditorCore

final class KeyShortcutTests: XCTestCase {
    func testNormalizationAndDisplay() {
        XCTAssertEqual(KeyShortcut(key: "K", modifiers: .command), KeyShortcut(key: "k", modifiers: [.command, .shift]))
        XCTAssertEqual(KeyShortcut(key: "}", modifiers: .command), KeyShortcut(key: "]", modifiers: [.command, .shift]))
        XCTAssertEqual(KeyShortcut(key: "k", modifiers: [.command, .shift, .option, .control]).display, "⌃⌥⇧⌘K")
        XCTAssertEqual(KeyShortcut(key: KeyShortcut.upArrow, modifiers: [.control, .shift]).display, "⌃⇧↑")
        XCTAssertEqual(KeyShortcut(key: "\u{1b}", modifiers: .option).display, "⌥Esc")
        XCTAssertEqual(KeyShortcut(key: "\u{F708}", modifiers: []).display, "F5")
    }

    func testValidity() {
        XCTAssertTrue(KeyShortcut(key: "k", modifiers: .command).isValid)
        XCTAssertFalse(KeyShortcut(key: "k", modifiers: .shift).isValid, "只有 ⇧ 会影响打字")
        XCTAssertFalse(KeyShortcut(key: "k", modifiers: []).isValid)
        XCTAssertTrue(KeyShortcut(key: "\u{F708}", modifiers: []).isValid, "F 键可以单独用")
    }

    func testStringRoundTrip() {
        let samples = [
            KeyShortcut(key: "k", modifiers: [.command, .shift]),
            KeyShortcut(key: KeyShortcut.downArrow, modifiers: [.control, .shift]),
            KeyShortcut(key: "\u{1b}", modifiers: .option),
            KeyShortcut(key: "\t", modifiers: .control),
            KeyShortcut(key: "=", modifiers: .command),
            KeyShortcut(key: "+", modifiers: .command),
            KeyShortcut(key: "\u{F70E}", modifiers: .command),
        ]
        for shortcut in samples {
            XCTAssertEqual(KeyShortcut(string: shortcut.stringValue), shortcut, shortcut.stringValue)
        }
        XCTAssertEqual(KeyShortcut(key: "k", modifiers: [.command, .shift]).stringValue, "shift+cmd+k")
        XCTAssertEqual(KeyShortcut(string: "CMD+Shift+K"), KeyShortcut(key: "k", modifiers: [.command, .shift]))
        XCTAssertNil(KeyShortcut(string: "cmd+"))
        XCTAssertNil(KeyShortcut(string: "hyper+k"))
        XCTAssertNil(KeyShortcut(string: "cmd+banana"))
    }

    func testCodable() throws {
        let value = ["a": KeyShortcut(key: "d", modifiers: [.command, .shift])]
        let data = try JSONEncoder().encode(value)
        XCTAssertEqual(String(data: data, encoding: .utf8), #"{"a":"shift+cmd+d"}"#)
        XCTAssertEqual(try JSONDecoder().decode([String: KeyShortcut].self, from: data), value)
    }

    func testOverridesAndConflicts() {
        let k = KeyShortcut(key: "k", modifiers: [.command, .shift])
        let d = KeyShortcut(key: "d", modifiers: .command)
        let defaults: [String: KeyShortcut?] = ["deleteLines:": k, "selectNext:": d, "sort:": nil]
        var overrides = ShortcutOverrides()
        XCTAssertEqual(overrides.conflicts(for: k, excluding: "sort:", defaults: defaults), ["deleteLines:"])

        overrides.set("sort:", k, default: nil)
        XCTAssertEqual(overrides.effective("sort:", default: nil), k)
        XCTAssertEqual(overrides.conflicts(for: k, excluding: "sort:", defaults: defaults), ["deleteLines:"])
        // 替换：把原来的清掉
        overrides.set("deleteLines:", nil, default: k)
        XCTAssertNil(overrides.effective("deleteLines:", default: k))
        XCTAssertEqual(overrides.conflicts(for: k, excluding: "sort:", defaults: defaults), [])

        // 设回默认值就不算改过
        overrides.set("deleteLines:", k, default: k)
        XCTAssertFalse(overrides.isOverridden("deleteLines:"))

        // 存储往返（清除记为空字符串，认不出的跳过）
        let restored = ShortcutOverrides(storage: overrides.storage.merging(["bad": "cmd+banana"]) { $1 })
        XCTAssertEqual(restored, overrides)
        overrides.set("selectNext:", nil, default: d)
        XCTAssertEqual(overrides.storage["selectNext:"], "")
        XCTAssertEqual(ShortcutOverrides(storage: overrides.storage), overrides)
    }
}
