import Foundation

/// 括号匹配：() [] {}，跳过注释和字符串（由高亮结果给出的区间）。只数同一种括号。
public enum BracketMatcher {
    public struct Match: Equatable {
        /// 光标旁的括号位置
        public var bracket: Int
        /// 对应括号的位置；找不到（或超出扫描距离）时为 nil
        public var partner: Int?

        public init(bracket: Int, partner: Int?) {
            self.bracket = bracket
            self.partner = partner
        }
    }

    public static let defaultLimit = 100_000

    private static let openers: [unichar: unichar] = [0x28: 0x29, 0x5B: 0x5D, 0x7B: 0x7D]
    private static let closers: [unichar: unichar] = [0x29: 0x28, 0x5D: 0x5B, 0x7D: 0x7B]

    /// 光标旁的括号及其配对：先看光标左边的字符，再看右边
    /// - skipping：注释、字符串等不参与匹配的区间（升序）；光标旁的括号本身在这种区间里时只在该区间内匹配
    public static func match(in string: NSString, caret: Int, skipping: [NSRange] = [], limit: Int = defaultLimit) -> Match? {
        for location in [caret - 1, caret] where location >= 0 && location < string.length {
            let char = string.character(at: location)
            guard openers[char] != nil || closers[char] != nil else { continue }
            return Match(bracket: location, partner: partner(of: location, in: string, skipping: skipping, limit: limit))
        }
        return nil
    }

    /// location 处括号的配对位置
    public static func partner(of location: Int, in string: NSString, skipping: [NSRange] = [], limit: Int = defaultLimit) -> Int? {
        let char = string.character(at: location)
        let skip = Skipper(ranges: skipping, origin: location)
        if let close = openers[char] {
            var depth = 0
            var index = location + 1
            let end = min(string.length, location + 1 + limit)
            while index < end {
                if !skip.skips(index) {
                    let current = string.character(at: index)
                    if current == char { depth += 1 } else if current == close {
                        if depth == 0 { return index }
                        depth -= 1
                    }
                }
                index += 1
            }
        } else if let open = closers[char] {
            var depth = 0
            var index = location - 1
            let end = max(0, location - limit)
            while index >= end {
                if !skip.skips(index) {
                    let current = string.character(at: index)
                    if current == char { depth += 1 } else if current == open {
                        if depth == 0 { return index }
                        depth -= 1
                    }
                }
                index -= 1
            }
        }
        return nil
    }

    /// 包住 range 的最内层一对括号（开括号位置, 闭括号位置）
    public static func enclosingPair(of range: NSRange, in string: NSString, skipping: [NSRange] = [], limit: Int = defaultLimit) -> (open: Int, close: Int)? {
        let skip = Skipper(ranges: skipping, origin: range.location)
        var depths: [unichar: Int] = [:]
        var index = range.location - 1
        let end = max(0, range.location - limit)
        while index >= end {
            if !skip.skips(index) {
                let char = string.character(at: index)
                if let open = closers[char] {
                    depths[open, default: 0] += 1
                } else if openers[char] != nil {
                    if depths[char, default: 0] > 0 {
                        depths[char]! -= 1
                    } else if let close = partner(of: index, in: string, skipping: skipping, limit: limit), close >= NSMaxRange(range) {
                        return (index, close)
                    }
                }
            }
            index -= 1
        }
        return nil
    }

    /// 判断位置是否在跳过区间里（二分查找）；起点本身在区间里时反过来只看那个区间
    struct Skipper {
        let ranges: [NSRange]
        let inside: NSRange?

        init(ranges: [NSRange], origin: Int) {
            self.ranges = ranges
            inside = Skipper.find(origin, in: ranges)
        }

        func skips(_ location: Int) -> Bool {
            if let inside { return !NSLocationInRange(location, inside) }
            return Skipper.find(location, in: ranges) != nil
        }

        static func find(_ location: Int, in ranges: [NSRange]) -> NSRange? {
            var low = 0, high = ranges.count
            while low < high {
                let mid = (low + high) / 2
                if NSMaxRange(ranges[mid]) <= location { low = mid + 1 } else { high = mid }
            }
            return low < ranges.count && NSLocationInRange(location, ranges[low]) ? ranges[low] : nil
        }
    }
}

extension SyntaxDefinition {
    /// 高亮结果里不参与括号匹配的区间（注释、字符串、字符）
    public static func protectedRanges(_ tokens: [SyntaxToken]) -> [NSRange] {
        tokens.filter { $0.kind == .comment || $0.kind == .string || $0.kind == .character }.map(\.range)
    }
}
