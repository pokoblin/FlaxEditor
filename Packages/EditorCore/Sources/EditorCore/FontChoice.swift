import Foundation

/// 字重 100–900（CSS 记法）与 CoreText 字重值（-1…1）之间的换算
public enum FontWeight {
    public static let values = Array(stride(from: 100, through: 900, by: 100))
    public static let defaultValue = 400

    /// 与 NSFont.Weight 常量一致：ultraLight thin light regular medium semibold bold heavy black
    private static let coreTextValues: [Int: Double] = [
        100: -0.8, 200: -0.6, 300: -0.4, 400: 0, 500: 0.23, 600: 0.3, 700: 0.4, 800: 0.56, 900: 0.62,
    ]

    public static func name(of value: Int) -> String {
        switch clamp(value) {
        case 100: return "Thin"
        case 200: return "Extra Light"
        case 300: return "Light"
        case 400: return "Regular"
        case 500: return "Medium"
        case 600: return "Semibold"
        case 700: return "Bold"
        case 800: return "Heavy"
        default: return "Black"
        }
    }

    /// 收到 100…900 的整百
    public static func clamp(_ value: Int) -> Int {
        min(max(Int((Double(value) / 100).rounded()) * 100, 100), 900)
    }

    public static func coreTextWeight(_ value: Int) -> Double { coreTextValues[clamp(value)] ?? 0 }

    /// CoreText 字重值对应的最接近的整百
    public static func cssWeight(fromCoreText weight: Double) -> Int {
        values.min { abs(coreTextWeight($0) - weight) < abs(coreTextWeight($1) - weight) } ?? defaultValue
    }

    /// 在可用字重里挑最接近目标的；距离相同时，目标不低于 400 取更粗的，否则取更细的
    public static func nearest(_ target: Int, in available: [Int]) -> Int? {
        available.min { a, b in
            let da = abs(a - target), db = abs(b - target)
            if da != db { return da < db }
            return target >= 400 ? a > b : a < b
        }
    }
}

/// 字体族列表的输入筛选
public enum FontFamilyFilter {
    /// 不区分大小写：名字以查询开头的最前，其次包含查询（也可忽略空格），最后是按子序列模糊匹配（按得分排序）；
    /// 前两组内部保持原顺序
    public static func filter(_ families: [String], query: String) -> [String] {
        let query = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return families }
        let queryChars = Array(query.filter { !$0.isWhitespace })
        var prefix: [String] = []
        var contains: [String] = []
        var fuzzy: [(String, Int)] = []
        for family in families {
            let lower = family.lowercased()
            if lower.hasPrefix(query) {
                prefix.append(family)
            } else if lower.contains(query) || lower.replacingOccurrences(of: " ", with: "").contains(query) {
                contains.append(family)
            } else if let result = FuzzyMatch.match(queryChars, in: Array(family)) {
                fuzzy.append((family, result.score))
            }
        }
        fuzzy.sort { $0.1 > $1.1 }
        return prefix + contains + fuzzy.map(\.0)
    }
}
