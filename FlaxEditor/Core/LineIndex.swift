import Foundation

/// 行起始位置索引（UTF-16 偏移），用于行号、光标行列显示。
/// 文本内部统一为 LF，因此只需扫描 0x0A。
struct LineIndex {
    private(set) var starts: [Int] = [0]

    init() {}

    init(string: NSString) {
        var starts = [0]
        let length = string.length
        let chunk = 8192
        var buffer = [unichar](repeating: 0, count: chunk)
        var position = 0
        while position < length {
            let count = min(chunk, length - position)
            buffer.withUnsafeMutableBufferPointer { pointer in
                string.getCharacters(pointer.baseAddress!, range: NSRange(location: position, length: count))
            }
            for i in 0..<count where buffer[i] == 0x0A {
                starts.append(position + i + 1)
            }
            position += count
        }
        self.starts = starts
    }

    /// 总行数（末尾换行后的空行也算一行）
    var count: Int { starts.count }

    func start(ofLine line: Int) -> Int { starts[line] }

    /// 给定偏移所在的行（0 起）
    func line(at location: Int) -> Int {
        var low = 0, high = starts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if starts[mid] <= location { low = mid } else { high = mid - 1 }
        }
        return low
    }
}
