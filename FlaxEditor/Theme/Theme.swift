import AppKit
import EditorCore

/// 编辑器配色
struct Theme {
    let name: String
    let title: String
    /// nil 表示跟随系统外观
    let appearance: NSAppearance.Name?
    let background: NSColor
    let text: NSColor
    let selection: NSColor
    let currentLine: NSColor
    let lineNumber: NSColor
    let currentLineNumber: NSColor
    let findHighlight: NSColor
    // 语法色
    let keyword: NSColor
    let string: NSColor
    let comment: NSColor
    let number: NSColor
    let type: NSColor
    let command: NSColor
    let attribute: NSColor
    let variable: NSColor
    let value: NSColor
    let character: NSColor

    /// 各记号种类的颜色
    var syntaxColors: [TokenKind: NSColor] {
        [.keyword: keyword, .string: string, .comment: comment, .number: number, .type: type,
         .command: command, .attribute: attribute, .variable: variable, .value: value, .character: character]
    }

    static let system = Theme(
        name: "system", title: "跟随系统", appearance: nil,
        background: .textBackgroundColor,
        text: .textColor,
        selection: .selectedTextBackgroundColor,
        currentLine: NSColor(light: NSColor(white: 0, alpha: 0.045), dark: NSColor(white: 1, alpha: 0.06)),
        lineNumber: .tertiaryLabelColor,
        currentLineNumber: .secondaryLabelColor,
        findHighlight: NSColor.systemYellow.withAlphaComponent(0.35),
        keyword: .systemPink, string: .systemRed, comment: .systemGray, number: .systemBlue, type: .systemPurple,
        command: .systemTeal, attribute: .systemBrown, variable: .systemIndigo, value: .systemOrange, character: .systemRed
    )

    static let paper = Theme(
        name: "paper", title: "Paper（浅色）", appearance: .aqua,
        background: NSColor(hex: 0xFAF8F2),
        text: NSColor(hex: 0x2B2B2B),
        selection: NSColor(hex: 0xD5E3F2),
        currentLine: NSColor(hex: 0xF1EDE2),
        lineNumber: NSColor(hex: 0xB0AB9E),
        currentLineNumber: NSColor(hex: 0x6E6A60),
        findHighlight: NSColor(hex: 0xF5D76E, alpha: 0.6),
        keyword: NSColor(hex: 0xA626A4), string: NSColor(hex: 0x50A14F), comment: NSColor(hex: 0xA0A1A7),
        number: NSColor(hex: 0x986801), type: NSColor(hex: 0x4078F2),
        command: NSColor(hex: 0x0184BC), attribute: NSColor(hex: 0xC18401), variable: NSColor(hex: 0xE45649),
        value: NSColor(hex: 0x986801), character: NSColor(hex: 0x50A14F)
    )

    static let night = Theme(
        name: "night", title: "Night（深色）", appearance: .darkAqua,
        background: NSColor(hex: 0x1E1F22),
        text: NSColor(hex: 0xD4D4D4),
        selection: NSColor(hex: 0x264F78),
        currentLine: NSColor(hex: 0x282A2F),
        lineNumber: NSColor(hex: 0x5C6370),
        currentLineNumber: NSColor(hex: 0xA0A6B0),
        findHighlight: NSColor(hex: 0x8A6D1E, alpha: 0.7),
        keyword: NSColor(hex: 0xC678DD), string: NSColor(hex: 0x98C379), comment: NSColor(hex: 0x7F848E),
        number: NSColor(hex: 0xD19A66), type: NSColor(hex: 0x61AFEF),
        command: NSColor(hex: 0x56B6C2), attribute: NSColor(hex: 0xE5C07B), variable: NSColor(hex: 0xE06C75),
        value: NSColor(hex: 0xD19A66), character: NSColor(hex: 0x98C379)
    )

    static let all: [Theme] = [.system, .paper, .night]
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    /// 随外观切换的动态颜色
    convenience init(light: NSColor, dark: NSColor) {
        self.init(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }
    }
}
