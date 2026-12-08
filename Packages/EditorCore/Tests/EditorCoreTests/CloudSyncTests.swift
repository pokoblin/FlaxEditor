import XCTest
@testable import EditorCore

final class CloudSyncTests: XCTestCase {
    private let old = Date(timeIntervalSince1970: 100)
    private let new = Date(timeIntervalSince1970: 200)

    func testDigestIgnoresVersionAndTime() {
        let a = SettingsArchive(preferences: ["x": .bool(true)], shortcuts: ["a:": "cmd+a"], theme: "t", appVersion: "1.0")
        var b = a
        b.appVersion = "2.0"
        XCTAssertEqual(SettingsSync.digest(of: a), SettingsSync.digest(of: b))
        b.preferences["x"] = .bool(false)
        XCTAssertNotEqual(SettingsSync.digest(of: a), SettingsSync.digest(of: b))
    }

    func testDecide() {
        typealias S = SettingsSync
        XCTAssertEqual(S.decide(local: "L", remote: nil, lastSynced: nil, localChangedAt: nil, remoteChangedAt: nil), .upload)
        XCTAssertEqual(S.decide(local: "L", remote: "L", lastSynced: nil, localChangedAt: nil, remoteChangedAt: nil), .none)
        XCTAssertEqual(S.decide(local: "L", remote: "R", lastSynced: nil, localChangedAt: new, remoteChangedAt: old), .download)
        XCTAssertEqual(S.decide(local: "S", remote: "R", lastSynced: "S", localChangedAt: new, remoteChangedAt: old), .download)
        XCTAssertEqual(S.decide(local: "L", remote: "S", lastSynced: "S", localChangedAt: old, remoteChangedAt: new), .upload)
        XCTAssertEqual(S.decide(local: "L", remote: "R", lastSynced: "S", localChangedAt: old, remoteChangedAt: new), .download)
        XCTAssertEqual(S.decide(local: "L", remote: "R", lastSynced: "S", localChangedAt: new, remoteChangedAt: old), .upload)
        XCTAssertEqual(S.decide(local: "L", remote: "R", lastSynced: "S", localChangedAt: nil, remoteChangedAt: old), .download)
    }

    func testExportedAtIsDecoded() throws {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let data = try SettingsArchive(theme: "t").encoded(exportedAt: date)
        XCTAssertEqual(try SettingsArchive.decode(data, schema: [:]).exportedAt, date)
    }

    func testDraftNames() {
        XCTAssertEqual(DraftNaming.baseName(from: "\n  # Shopping list  \nmilk", fallback: "Untitled"), "Shopping list")
        XCTAssertEqual(DraftNaming.baseName(from: "a/b:c", fallback: "Untitled"), "a-b-c")
        XCTAssertEqual(DraftNaming.baseName(from: "  \n\t\n", fallback: "Untitled"), "Untitled")
        XCTAssertEqual(DraftNaming.baseName(from: "..hidden", fallback: "Untitled"), "hidden")
        XCTAssertEqual(DraftNaming.baseName(from: String(repeating: "长", count: 60), fallback: "U").count, 40)
        XCTAssertEqual(DraftNaming.uniqueFileName(base: "Note", extension: "txt", existing: []), "Note.txt")
        XCTAssertEqual(DraftNaming.uniqueFileName(base: "Note", extension: "txt", existing: ["note.TXT", "Note 2.txt"]), "Note 3.txt")
        XCTAssertEqual(DraftNaming.uniqueFileName(base: "Note", extension: "", existing: ["Note"]), "Note 2")
    }
}
