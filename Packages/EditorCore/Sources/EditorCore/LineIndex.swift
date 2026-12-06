import Foundation

/// 行起始位置索引（UTF-16 偏移），用于行号、光标行列显示。
/// 文本内部统一为 LF，因此只需扫描 0x0A。编辑后用 update 增量更新，不必整篇重扫。
public struct LineIndex: Equatable {
    public private(set) var starts: [Int] = [0]

    public init() {}

    public init(string: NSString) {
        starts = [0] + Self.lineStarts(in: string, range: NSRange(location: 0, length: string.length))
    }

    /// 总行数（末尾换行后的空行也算一行）
    public var count: Int { starts.count }

    public func start(ofLine line: Int) -> Int { starts[line] }

    /// 给定偏移所在的行（0 起）
    public func line(at location: Int) -> Int {
        var low = 0, high = starts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if starts[mid] <= location { low = mid } else { high = mid - 1 }
        }
        return low
    }

    /// 按一次编辑增量更新。editedRange 是编辑后文本中被改动的范围，changeInLength 是长度变化
    /// （即 NSTextStorage 的 editedRange 与 changeInLength）。
    public mutating func update(editedRange: NSRange, changeInLength delta: Int, in string: NSString) {
        let location = editedRange.location
        let oldEnd = NSMaxRange(editedRange) - delta  // 被替换部分在旧文本中的结束位置
        // 旧文本里起始于 (location, oldEnd] 的行（由被替换部分中的换行产生）删掉，之后的整体平移
        let first = firstIndex(greaterThan: location)
        let last = firstIndex(greaterThan: oldEnd)
        if delta != 0 {
            for index in last..<starts.count { starts[index] += delta }
        }
        let inserted = Self.lineStarts(in: string, range: editedRange)
        starts.replaceSubrange(first..<last, with: inserted)
    }

    /// 第一个大于 value 的行起点的下标
    private func firstIndex(greaterThan value: Int) -> Int {
        var low = 0, high = starts.count
        while low < high {
            let mid = (low + high) / 2
            if starts[mid] <= value { low = mid + 1 } else { high = mid }
        }
        return low
    }

    /// range 内每个换行之后的位置
    private static func lineStarts(in string: NSString, range: NSRange) -> [Int] {
        var result: [Int] = []
        let chunk = 8192
        var buffer = [unichar](repeating: 0, count: chunk)
        var position = range.location
        let end = NSMaxRange(range)
        while position < end {
            let count = min(chunk, end - position)
            buffer.withUnsafeMutableBufferPointer { pointer in
                string.getCharacters(pointer.baseAddress!, range: NSRange(location: position, length: count))
                for i in 0..<count where pointer[i] == 0x0A {
                    result.append(position + i + 1)
                }
            }
            position += count
        }
        return result
    }
}
