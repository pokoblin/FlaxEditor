import XCTest
@testable import EditorCore

final class SettingsArchiveTests: XCTestCase {
    private let schema: [String: SettingsArchive.ValueKind] = [
        "wrapsLines": .bool, "tabWidth": .integer, "fontSize": .number, "theme": .string, "overrides": .stringMap,
    ]

    func testRoundTrip() throws {
        let archive = SettingsArchive(
            preferences: ["wrapsLines": .bool(false), "tabWidth": .integer(2), "fontSize": .number(13.5),
                          "theme": .string("dracula"), "overrides": .stringMap(["conf": "INI"])],
            shortcuts: ["deleteLines:": "shift+cmd+k", "sort:": ""],
            theme: "dracula",
            files: ["Themes/Mine.json": "{}"],
            appVersion: "0.11.0")
        let data = try archive.encoded()
        let result = try SettingsArchive.decode(data, schema: schema)
        XCTAssertEqual(result.archive, archive)
        XCTAssertEqual(result.skipped, [])
        let text = String(data: data, encoding: .utf8)!
        XCTAssertTrue(text.contains("\"format\" : \"FlaxEditor.settings\""))
    }

    func testUnknownAndWrongTypesAreSkipped() throws {
        let json = """
        {"format": "FlaxEditor.settings", "version": 1,
         "preferences": {"wrapsLines": 1, "tabWidth": 4.5, "fontSize": 14, "future": true, "theme": 3,
                         "overrides": {"a": 1}},
         "shortcuts": {"x:": "cmd+x", "y:": 5},
         "files": {"Themes/ok.json": "{}", "../evil.json": "x", "Themes/../../evil.json": "x", "Other/a.json": "x",
                   "Themes/.hidden.json": "x", "Snippets/notjson.txt": "x"}}
        """
        let result = try SettingsArchive.decode(Data(json.utf8), schema: schema)
        XCTAssertEqual(result.archive.preferences, ["fontSize": .number(14)])
        XCTAssertEqual(result.archive.shortcuts, ["x:": "cmd+x"])
        XCTAssertEqual(Array(result.archive.files.keys), ["Themes/ok.json"])
        XCTAssertEqual(result.skipped.filter { !$0.hasPrefix("files.") },
                       ["future", "overrides", "shortcuts.y:", "tabWidth", "theme", "wrapsLines"])
        XCTAssertEqual(result.skipped.filter { $0.hasPrefix("files.") }.count, 5)
    }

    func testFormattingRoundTrip() throws {
        let formatting = SettingsArchive.Formatting(onSave: true, commands: ["CSS": "prettier --stdin-filepath {file}"])
        let archive = SettingsArchive(preferences: ["tabWidth": .integer(2)], formatting: formatting)
        let result = try SettingsArchive.decode(archive.encoded(), schema: ["tabWidth": .integer])
        XCTAssertEqual(result.archive, archive)
        XCTAssertEqual(result.skipped, [])
    }

    func testInvalidFormattingIsSkipped() throws {
        for value in [#""rm""#, #"{"commands": {"CSS": 1}}"#, #"{"commands": "x"}"#] {
            let base = String(decoding: try SettingsArchive().encoded(), as: UTF8.self)
            let text = base.replacingOccurrences(of: "{", with: "{\"formatting\": \(value),", options: [], range: base.startIndex..<base.index(after: base.startIndex))
            let result = try SettingsArchive.decode(Data(text.utf8), schema: [:])
            XCTAssertNil(result.archive.formatting, value)
            XCTAssertEqual(result.skipped, ["formatting"], value)
        }
    }

    /// 命令不进 iCloud：只有命令不同的两份设置算相同
    func testSyncDigestIgnoresFormatting() {
        let plain = SettingsArchive(preferences: ["tabWidth": .integer(2)])
        var withCommands = plain
        withCommands.formatting = .init(onSave: true, commands: ["CSS": "x"])
        XCTAssertEqual(SettingsSync.digest(of: plain), SettingsSync.digest(of: withCommands))
    }

    func testRejectsOtherFiles() {
        XCTAssertThrowsError(try SettingsArchive.decode(Data("nope".utf8), schema: schema)) {
            XCTAssertEqual($0 as? SettingsArchive.ImportError, .notJSON)
        }
        XCTAssertThrowsError(try SettingsArchive.decode(Data(#"{"version": 1}"#.utf8), schema: schema)) {
            XCTAssertEqual($0 as? SettingsArchive.ImportError, .wrongFormat)
        }
        XCTAssertThrowsError(try SettingsArchive.decode(Data(#"{"format": "FlaxEditor.settings", "version": 9}"#.utf8), schema: schema)) {
            XCTAssertEqual($0 as? SettingsArchive.ImportError, .newerVersion(9))
        }
    }
}
