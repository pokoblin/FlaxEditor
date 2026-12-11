import XCTest
@testable import EditorCore

final class EditTrackingTests: XCTestCase {
    /// 随机做几次编辑，合并结果要能把原文本变成新文本
    func testCoalescedEditCoversAllChanges() {
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<500 {
            let base = String((0..<Int.random(in: 0...40, using: &generator)).map { _ in "abcdef\n".randomElement(using: &generator)! })
            let text = NSMutableString(string: base)
            var tracker = CoalescedEdit()
            for _ in 0..<Int.random(in: 1...4, using: &generator) {
                let location = Int.random(in: 0...text.length, using: &generator)
                let length = Int.random(in: 0...min(3, text.length - location), using: &generator)
                let insert = String(repeating: "x", count: Int.random(in: 0...3, using: &generator))
                text.replaceCharacters(in: NSRange(location: location, length: length), with: insert)
                tracker.record(editedRange: NSRange(location: location, length: (insert as NSString).length), newLength: text.length)
            }
            let edit = tracker.edit(baseLength: (base as NSString).length, newLength: text.length)!
            let oldRange = NSRange(location: edit.range.location, length: edit.range.length - edit.changeInLength)
            let rebuilt = (base as NSString).replacingCharacters(in: oldRange, with: text.substring(with: edit.range))
            XCTAssertEqual(rebuilt, text as String)
        }
    }

    func testEmpty() {
        var tracker = CoalescedEdit()
        XCTAssertNil(tracker.edit(baseLength: 3, newLength: 3))
        tracker.record(editedRange: NSRange(location: 1, length: 1), newLength: 4)
        XCTAssertFalse(tracker.isEmpty)
        tracker.reset()
        XCTAssertTrue(tracker.isEmpty)
    }

    func testRangeShifting() {
        let ranges = [NSRange(location: 0, length: 2), NSRange(location: 10, length: 5), NSRange(location: 20, length: 2)]
        // 在第二段里插入 3 个字
        XCTAssertEqual(RangeShifting.shift(ranges, editedRange: NSRange(location: 12, length: 3), changeInLength: 3),
                       [NSRange(location: 0, length: 2), NSRange(location: 10, length: 8), NSRange(location: 23, length: 2)])
        // 删掉整个第三段
        XCTAssertEqual(RangeShifting.shift(ranges, editedRange: NSRange(location: 20, length: 0), changeInLength: -2),
                       [NSRange(location: 0, length: 2), NSRange(location: 10, length: 5)])
    }
}
