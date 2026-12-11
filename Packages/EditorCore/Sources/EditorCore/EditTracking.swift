import Foundation

/// 把一连串编辑合并成一次：记下文本前后一直没改动的长度。
/// 用于把多次编辑一起交给增量解析（tree-sitter、增量分词）。
public struct CoalescedEdit: Equatable, Sendable {
    /// 开头没改动的长度（nil 表示没有编辑）
    public private(set) var prefix: Int?
    /// 结尾没改动的长度
    public private(set) var suffix = 0

    public init() {}

    public var isEmpty: Bool { prefix == nil }

    /// 记一次编辑：editedRange 是编辑后文本里改过的范围，newLength 是编辑后的文本长度
    public mutating func record(editedRange: NSRange, newLength: Int) {
        let tail = newLength - NSMaxRange(editedRange)
        if let prefix {
            self.prefix = min(prefix, editedRange.location)
            suffix = min(suffix, tail)
        } else {
            prefix = editedRange.location
            suffix = tail
        }
    }

    /// 相对 baseLength 长的原文本，合并后的编辑：新文本里改过的范围和长度变化
    public func edit(baseLength: Int, newLength: Int) -> (range: NSRange, changeInLength: Int)? {
        guard let prefix else { return nil }
        let start = min(prefix, newLength, baseLength)
        let end = min(suffix, newLength - start, baseLength - start)
        return (NSRange(location: start, length: newLength - end - start), newLength - baseLength)
    }

    public mutating func reset() {
        prefix = nil
        suffix = 0
    }
}

public enum RangeShifting {
    /// 编辑后让范围跟着移动：编辑在范围之前的整体平移，落在范围里的跟着伸缩；被整个删掉的范围去掉
    public static func shift(_ ranges: [NSRange], editedRange: NSRange, changeInLength: Int) -> [NSRange] {
        let oldEnd = NSMaxRange(editedRange) - changeInLength
        return ranges.compactMap { range in
            if oldEnd <= range.location { return NSRange(location: range.location + changeInLength, length: range.length) }
            if editedRange.location >= NSMaxRange(range) { return range }
            let start = min(range.location, editedRange.location)
            let end = max(NSMaxRange(range) + changeInLength, NSMaxRange(editedRange))
            return end > start ? NSRange(location: start, length: end - start) : nil
        }
    }
}
