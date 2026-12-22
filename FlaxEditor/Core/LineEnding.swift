import EditorCore
import Foundation

/// 换行符类型。编辑器内部统一使用 LF，读写文件时再转换。
nonisolated enum LineEnding: String, CaseIterable {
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

    init(_ endOfLine: EditorConfigProperties.EndOfLine) {
        switch endOfLine {
        case .lf: self = .lf
        case .crlf: self = .crlf
        case .cr: self = .cr
        }
    }

    /// 统计出现次数最多的换行符；没有换行时返回 nil
    static func detect(in string: String) -> LineEnding? {
        let counts = counts(in: string)
        let best = counts.values.max() ?? 0
        guard best > 0 else { return nil }
        return LineEnding.allCases.first { counts[$0] == best }
    }

    /// 混用了不止一种换行符时返回各自的次数，否则 nil
    static func mixedCounts(in string: String) -> [LineEnding: Int]? {
        let counts = counts(in: string).filter { $0.value > 0 }
        return counts.count > 1 ? counts : nil
    }

    /// 各种换行符的出现次数
    static func counts(in string: String) -> [LineEnding: Int] {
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
        return [.lf: lf, .crlf: crlf, .cr: cr]
    }
}

nonisolated extension String {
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
