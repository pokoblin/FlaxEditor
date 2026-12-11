import Foundation

/// 东亚全角字符（汉字、假名、谚文、全角标点等）。
///
/// 有的等宽字体（例如 Nerd Font 的 Mono 版）自带汉字字形，却把字宽压成半角一格，
/// 画出来的字形比字宽宽一倍，相邻的字就叠在一起。编辑器据此把这些字符改用系统回退字体。
public enum WideCharacters {
    /// range 里连续全角字符的范围（UTF-16，代理对不会被拆开）
    public static func runs(in text: NSString, range: NSRange) -> [NSRange] {
        var runs: [NSRange] = []
        var runStart = -1
        var index = range.location
        let end = NSMaxRange(range)
        while index < end {
            let unit = text.character(at: index)
            var length = 1
            var wide = isWide(unit)
            if UTF16.isLeadSurrogate(unit), index + 1 < text.length, UTF16.isTrailSurrogate(text.character(at: index + 1)) {
                length = 2
                // U+20000–U+3FFFD：CJK 扩展 B 及以后、兼容表意文字补充（高代理 D840–D8BF）
                wide = (0xD840...0xD8BF).contains(unit)
            }
            if wide {
                if runStart < 0 { runStart = index }
            } else if runStart >= 0 {
                runs.append(NSRange(location: runStart, length: index - runStart))
                runStart = -1
            }
            index += length
        }
        if runStart >= 0 { runs.append(NSRange(location: runStart, length: index - runStart)) }
        return runs
    }

    /// 基本多文种平面里的全角字符（按 Unicode East Asian Width 的 W / F 主要区段）
    public static func isWide(_ unit: unichar) -> Bool {
        switch unit {
        case 0x1100...0x115F,   // 谚文字母（首音）
             0x2E80...0x303E,   // 部首、CJK 符号和标点
             0x3041...0x33FF,   // 假名、注音、谚文兼容字母、CJK 兼容符号
             0x3400...0x4DBF,   // CJK 扩展 A
             0x4E00...0x9FFF,   // CJK 统一表意文字
             0xA000...0xA4CF,   // 彝文
             0xAC00...0xD7A3,   // 谚文音节
             0xF900...0xFAFF,   // CJK 兼容表意文字
             0xFE30...0xFE4F,   // CJK 兼容形式
             0xFF00...0xFF60,   // 全角 ASCII 与标点
             0xFFE0...0xFFE6:   // 全角符号
            return true
        default:
            return false
        }
    }
}
