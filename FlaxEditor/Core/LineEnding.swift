import Foundation

/// 换行符类型。编辑器内部统一使用 LF，读写文件时再转换。
enum LineEnding: String, CaseIterable {
    case lf = "\n"
    case crlf = "\r\n"
    case cr = "\r"

    var label: String {
        switch self {
        case .lf: return "LF"
        case .crlf: return "CRLF"
        case .cr: return "CR"
        }
    }

    var menuTitle: String {
        switch self {
        case .lf: return String(localized: "LF (macOS / Unix)")
        case .crlf: return String(localized: "CRLF (Windows)")
        case .cr: return String(localized: "CR (Classic Mac OS)")
        }
    }

    /// 菜单 / 弹出按钮里用的 tag
    var tag: Int { LineEnding.allCases.firstIndex(of: self)! }

    init?(tag: Int) {
        guard LineEnding.allCases.indices.contains(tag) else { return nil }
        self = LineEnding.allCases[tag]
    }

    /// 统计出现次数最多的换行符；没有换行时返回 nil
    static func detect(in string: String) -> LineEnding? {
        var lf = 0, crlf = 0, cr = 0
        var previousWasCR = false
        // CR、LF 在 UTF-8 里都是单字节，按 UTF-8 遍历比 UTF-16 视图快得多
        for unit in string.utf8 {
            switch unit {
            case 0x0D:
                if previousWasCR { cr += 1 }
                previousWasCR = true
            case 0x0A:
                if previousWasCR { crlf += 1 } else { lf += 1 }
                previousWasCR = false
            default:
                if previousWasCR { cr += 1 }
                previousWasCR = false
            }
        }
        if previousWasCR { cr += 1 }

        let best = max(lf, crlf, cr)
        guard best > 0 else { return nil }
        if best == lf { return .lf }
        if best == crlf { return .crlf }
        return .cr
    }
}

extension String {
    /// 把 CRLF / CR 统一为 LF
    func normalizingLineEndings() -> String {
        guard utf8.contains(0x0D) else { return self }
        return replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    /// 把内部的 LF 转换为指定换行符
    func converting(to lineEnding: LineEnding) -> String {
        lineEnding == .lf ? self : replacingOccurrences(of: "\n", with: lineEnding.rawValue)
    }
}
