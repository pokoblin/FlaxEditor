import AppKit
import EditorCore

/// 编辑器配色
struct Theme {
    /// 唯一标识：内置主题为固定名，用户主题为 "user:文件名"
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
    /// 不可见字符符号
    let invisibles: NSColor
    /// 匹配括号的框
    let bracketHighlight: NSColor
    /// 与选中文本相同的其他文本的底色
    let selectionInstance: NSColor
    /// 行号栏的 Git 改动标记：新增、修改、删除
    let gitAdded: NSColor
    let gitModified: NSColor
    let gitDeleted: NSColor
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
    // tree-sitter 高亮另外用到的几种
    let function: NSColor
    let property: NSColor
    let constant: NSColor
    let `operator`: NSColor
    let punctuation: NSColor
    // 编辑区以外的界面（侧栏、标签栏、状态栏等）：主题文件可选填，不填由编辑区颜色推算，见 ChromeColors
    var sidebar: NSColor? = nil
    var chrome: NSColor? = nil
    var accent: NSColor? = nil

    /// 各记号种类的颜色
    var syntaxColors: [TokenKind: NSColor] {
        [.keyword: keyword, .string: string, .comment: comment, .number: number, .type: type,
         .command: command, .attribute: attribute, .variable: variable, .value: value, .character: character,
         .function: function, .property: property, .constant: constant, .operator: `operator`, .punctuation: punctuation]
    }

    static let system = Theme(
        name: "system", title: String(localized: "Match System"), appearance: nil,
        background: .textBackgroundColor,
        text: .textColor,
        selection: .selectedTextBackgroundColor,
        currentLine: NSColor(light: NSColor(white: 0, alpha: 0.045), dark: NSColor(white: 1, alpha: 0.06)),
        lineNumber: .tertiaryLabelColor,
        currentLineNumber: .secondaryLabelColor,
        findHighlight: NSColor.systemYellow.withAlphaComponent(0.35),
        invisibles: .quaternaryLabelColor,
        bracketHighlight: .textColor,
        selectionInstance: .selectedTextBackgroundColor,
        gitAdded: .systemGreen, gitModified: .systemBlue, gitDeleted: .systemRed,
        keyword: .systemPink, string: .systemRed, comment: .systemGray, number: .systemBlue, type: .systemPurple,
        command: .systemTeal, attribute: .systemBrown, variable: .systemIndigo, value: .systemOrange, character: .systemRed,
        function: .systemBlue, property: .systemCyan, constant: .systemOrange, operator: .textColor, punctuation: .textColor
    )

    static let paper = Theme(
        name: "paper", title: String(localized: "Paper (Light)"), appearance: .aqua,
        background: NSColor(hex: 0xFAF8F2),
        text: NSColor(hex: 0x2B2B2B),
        selection: NSColor(hex: 0xD5E3F2),
        currentLine: NSColor(hex: 0xF1EDE2),
        lineNumber: NSColor(hex: 0xB0AB9E),
        currentLineNumber: NSColor(hex: 0x6E6A60),
        findHighlight: NSColor(hex: 0xF5D76E, alpha: 0.6),
        invisibles: NSColor(hex: 0xC9C4B6),
        bracketHighlight: NSColor(hex: 0x4078F2),
        selectionInstance: NSColor(hex: 0xC5D7EC),
        gitAdded: NSColor(hex: 0x50A14F), gitModified: NSColor(hex: 0x4078F2), gitDeleted: NSColor(hex: 0xE45649),
        keyword: NSColor(hex: 0xA626A4), string: NSColor(hex: 0x50A14F), comment: NSColor(hex: 0xA0A1A7),
        number: NSColor(hex: 0x986801), type: NSColor(hex: 0x4078F2),
        command: NSColor(hex: 0x0184BC), attribute: NSColor(hex: 0xC18401), variable: NSColor(hex: 0xE45649),
        value: NSColor(hex: 0x986801), character: NSColor(hex: 0x50A14F),
        function: NSColor(hex: 0x4078F2), property: NSColor(hex: 0xE45649), constant: NSColor(hex: 0x986801),
        operator: NSColor(hex: 0x0184BC), punctuation: NSColor(hex: 0x2B2B2B)
    )

    static let night = Theme(
        name: "night", title: String(localized: "Night (Dark)"), appearance: .darkAqua,
        background: NSColor(hex: 0x1E1F22),
        text: NSColor(hex: 0xD4D4D4),
        selection: NSColor(hex: 0x264F78),
        currentLine: NSColor(hex: 0x282A2F),
        lineNumber: NSColor(hex: 0x5C6370),
        currentLineNumber: NSColor(hex: 0xA0A6B0),
        findHighlight: NSColor(hex: 0x8A6D1E, alpha: 0.7),
        invisibles: NSColor(hex: 0x3E4148),
        bracketHighlight: NSColor(hex: 0x61AFEF),
        selectionInstance: NSColor(hex: 0x2D5177),
        gitAdded: NSColor(hex: 0x98C379), gitModified: NSColor(hex: 0x61AFEF), gitDeleted: NSColor(hex: 0xE06C75),
        keyword: NSColor(hex: 0xC678DD), string: NSColor(hex: 0x98C379), comment: NSColor(hex: 0x7F848E),
        number: NSColor(hex: 0xD19A66), type: NSColor(hex: 0x61AFEF),
        command: NSColor(hex: 0x56B6C2), attribute: NSColor(hex: 0xE5C07B), variable: NSColor(hex: 0xE06C75),
        value: NSColor(hex: 0xD19A66), character: NSColor(hex: 0x98C379),
        function: NSColor(hex: 0x61AFEF), property: NSColor(hex: 0xE06C75), constant: NSColor(hex: 0xD19A66),
        operator: NSColor(hex: 0x56B6C2), punctuation: NSColor(hex: 0xD4D4D4)
    )

    /// 随应用附带的配色（EditorCore 的 Themes/*.json），标识为文件名
    static let bundled: [Theme] = BuiltInThemes.load().map { Theme(file: $0.file, name: $0.id) }

    static let builtIn: [Theme] = [.system, .paper, .night] + bundled

    /// 内置 + 用户主题
    static var all: [Theme] { builtIn + ThemeStore.shared.userThemes }

    static func named(_ name: String) -> Theme? { all.first { $0.name == name } }

    var isBuiltIn: Bool { !name.hasPrefix(ThemeStore.userPrefix) }

    /// 主题的实际外观（跟随系统的主题按当前系统外观）
    var isDark: Bool {
        if let appearance { return appearance == .darkAqua }
        return NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    // MARK: JSON

    /// 各颜色键对应的颜色
    var colorsByKey: [String: NSColor] {
        var colors: [String: NSColor] = [
            "background": background, "text": text, "selection": selection, "currentLine": currentLine,
            "lineNumber": lineNumber, "currentLineNumber": currentLineNumber, "findHighlight": findHighlight,
            "invisibles": invisibles, "bracketHighlight": bracketHighlight,
            "selectionInstance": selectionInstance,
            "gitAdded": gitAdded, "gitModified": gitModified, "gitDeleted": gitDeleted,
        ]
        for (kind, color) in syntaxColors { colors[kind.rawValue] = color }
        let chrome = ChromeColors(theme: self)
        colors["sidebar"] = chrome.sidebar
        colors["chrome"] = chrome.background
        colors["accent"] = chrome.accent
        return colors
    }

    /// 转成主题文件（动态颜色按 forDark 指定的外观取值）
    func file(named title: String, forDark: Bool? = nil) -> ThemeFile {
        let dark = forDark ?? isDark
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
        var colors: [String: String] = [:]
        appearance.performAsCurrentDrawingAppearance {
            // 界面颜色没单独设过的不写，留给推算（改了背景色界面跟着变）
            let overridden: [String: NSColor?] = ["sidebar": sidebar, "chrome": chrome, "accent": accent]
            for (key, color) in colorsByKey where overridden[key].map({ $0 != nil }) ?? true {
                colors[key] = color.hexString
            }
        }
        return ThemeFile(name: title, appearance: dark ? "dark" : "light", colors: colors)
    }

}

extension Theme {
    /// 由主题文件生成；缺少的颜色取同深浅的内置主题
    init(file: ThemeFile, name: String) {
        let background = file.colors["background"].flatMap(HexColor.init)
        let dark = file.appearance.map { $0.lowercased() == "dark" } ?? ((background?.luminance ?? 1) < 0.5)
        let base = dark ? Theme.night : Theme.paper
        func color(_ key: String, _ fallback: NSColor) -> NSColor {
            file.colors[key].flatMap(HexColor.init).map(NSColor.init(hex:)) ?? fallback
        }
        self.init(
            name: name, title: file.name, appearance: dark ? .darkAqua : .aqua,
            background: color("background", base.background), text: color("text", base.text),
            selection: color("selection", base.selection), currentLine: color("currentLine", base.currentLine),
            lineNumber: color("lineNumber", base.lineNumber), currentLineNumber: color("currentLineNumber", base.currentLineNumber),
            findHighlight: color("findHighlight", base.findHighlight), invisibles: color("invisibles", base.invisibles),
            bracketHighlight: color("bracketHighlight", color("text", base.text)),
            selectionInstance: color("selectionInstance", color("selection", base.selectionInstance)),
            gitAdded: color("gitAdded", base.gitAdded), gitModified: color("gitModified", base.gitModified),
            gitDeleted: color("gitDeleted", base.gitDeleted),
            keyword: color("keyword", base.keyword), string: color("string", base.string), comment: color("comment", base.comment),
            number: color("number", base.number), type: color("type", base.type), command: color("command", base.command),
            attribute: color("attribute", base.attribute), variable: color("variable", base.variable),
            value: color("value", base.value), character: color("character", base.character),
            // 旧主题文件没有这几种：取相近种类的颜色
            function: color("function", color("command", base.function)),
            property: color("property", color("variable", base.property)),
            constant: color("constant", color("value", base.constant)),
            operator: color("operator", color("text", base.operator)),
            punctuation: color("punctuation", color("text", base.punctuation)),
            sidebar: file.colors["sidebar"].flatMap(HexColor.init).map(NSColor.init(hex:)),
            chrome: file.colors["chrome"].flatMap(HexColor.init).map(NSColor.init(hex:)),
            accent: file.colors["accent"].flatMap(HexColor.init).map(NSColor.init(hex:))
        )
    }
}

extension NSColor {
    convenience init(hex color: HexColor) {
        self.init(srgbRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha)
    }

    /// 当前外观下的 sRGB 十六进制值
    var hexString: String {
        let rgb = usingColorSpace(.sRGB) ?? self
        return HexColor(red: Double(rgb.redComponent), green: Double(rgb.greenComponent),
                        blue: Double(rgb.blueComponent), alpha: Double(rgb.alphaComponent)).string
    }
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
