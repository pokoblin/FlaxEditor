import Foundation

/// 快速打开用的模糊匹配：子序列匹配 + 打分（纯函数）
public enum FuzzyMatch {
    public struct Result: Equatable {
        public let score: Int
        /// 命中字符在候选串中的位置（按 Character 计）
        public let indices: [Int]
    }

    /// 文件路径打分：查询能在文件名内匹配时优先，否则在整个相对路径中匹配
    public static func score(query: String, path: String) -> Result? {
        let query = query.filter { !$0.isWhitespace }
        guard !query.isEmpty else { return Result(score: 0, indices: []) }

        let pathChars = Array(path)
        if !query.contains("/") {
            let nameStart = (pathChars.lastIndex(of: "/").map { $0 + 1 }) ?? 0
            let name = Array(pathChars[nameStart...])
            if let result = match(Array(query), in: name) {
                return Result(score: result.score + 1000, indices: result.indices.map { $0 + nameStart })
            }
        }
        return match(Array(query), in: pathChars)
    }

    /// 通用子序列匹配。连续命中、词首命中（开头、分隔符后、小写转大写处）加分，跳过的字符扣分。
    public static func match(_ query: [Character], in candidate: [Character]) -> Result? {
        guard !query.isEmpty else { return Result(score: 0, indices: []) }
        guard query.count <= candidate.count else { return nil }

        let lowerQuery = query.map { $0.lowercased() }
        let lowerCandidate = candidate.map { $0.lowercased() }
        // 偏向词首的贪心匹配跳过了字符可能导致后面配不上（`tst` 对 `test_s.go`），这时退回最早出现处的子序列匹配
        return match(query, lowerQuery, in: candidate, lowerCandidate, prefersBoundaries: true)
            ?? match(query, lowerQuery, in: candidate, lowerCandidate, prefersBoundaries: false)
    }

    private static func match(_ query: [Character], _ lowerQuery: [String], in candidate: [Character], _ lowerCandidate: [String],
                              prefersBoundaries: Bool) -> Result? {
        var indices: [Int] = []
        indices.reserveCapacity(query.count)
        var score = 0
        var position = 0
        for (q, needle) in lowerQuery.enumerated() {
            // 优先找词首命中，找不到再退回到第一个出现处
            var firstHit: Int?
            var boundaryHit: Int?
            var i = position
            while i < lowerCandidate.count {
                if lowerCandidate[i] == needle {
                    if firstHit == nil { firstHit = i }
                    if !prefersBoundaries || isBoundary(candidate, i) || (indices.last.map { $0 + 1 == i } ?? false) {
                        boundaryHit = i
                        break
                    }
                }
                i += 1
            }
            guard let hit = boundaryHit ?? firstHit else { return nil }

            var charScore = 1
            if let last = indices.last {
                if hit == last + 1 { charScore += 6 } else { score -= min(hit - last - 1, 5) }
            } else {
                score -= min(hit, 5)
            }
            if isBoundary(candidate, hit) { charScore += 8 }
            if candidate[hit] == query[q] { charScore += 1 }
            score += charScore
            indices.append(hit)
            position = hit + 1
        }
        score -= candidate.count / 12
        return Result(score: score, indices: indices)
    }

    private static func isBoundary(_ chars: [Character], _ index: Int) -> Bool {
        guard index > 0 else { return true }
        let previous = chars[index - 1]
        if "/\\_-. ".contains(previous) { return true }
        return previous.isLowercase && chars[index].isUppercase
    }
}
