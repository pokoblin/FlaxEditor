import XCTest
@testable import EditorCore

final class LineIndexTests: XCTestCase {
    func testBuild() {
        let index = LineIndex(string: "a\nbc\n\nd" as NSString)
        XCTAssertEqual(index.starts, [0, 2, 5, 6])
        XCTAssertEqual(index.line(at: 0), 0)
        XCTAssertEqual(index.line(at: 2), 1)
        XCTAssertEqual(index.line(at: 7), 3)
        XCTAssertEqual(LineIndex(string: "" as NSString).starts, [0])
    }

    /// 随机编辑后，增量结果与整篇重建一致
    func testIncrementalMatchesRebuild() {
        var generator = SystemRandomNumberGenerator()
        let pieces = ["", "x", "\n", "ab\ncd", "\n\n", "é\n", "🙂"]
        let text = NSMutableString(string: "one\ntwo\n\nthree\nfour")
        var index = LineIndex(string: text)
        for _ in 0..<2000 {
            let location = Int.random(in: 0...text.length, using: &generator)
            let length = Int.random(in: 0...min(6, text.length - location), using: &generator)
            let replacement = pieces.randomElement(using: &generator)!
            text.replaceCharacters(in: NSRange(location: location, length: length), with: replacement)
            let newLength = (replacement as NSString).length
            index.update(editedRange: NSRange(location: location, length: newLength), changeInLength: newLength - length, in: text)
            XCTAssertEqual(index, LineIndex(string: text), "\(text)")
        }
    }

    func testCoalescedEdits() {
        // 两处编辑合并成一个 editedRange（NSTextStorage 在 beginEditing/endEditing 之间就是这样）
        let text = NSMutableString(string: "a\nb\nc\nd")
        var index = LineIndex(string: text)
        text.replaceCharacters(in: NSRange(location: 0, length: 1), with: "x\ny")   // "x\ny\nb\nc\nd"
        text.replaceCharacters(in: NSRange(location: 6, length: 1), with: "")       // "x\ny\nb\n\nd"
        // 合并后的编辑范围：0..<6（编辑后），总长度变化 +1
        index.update(editedRange: NSRange(location: 0, length: 6), changeInLength: 1, in: text)
        XCTAssertEqual(index, LineIndex(string: text))
    }
}
