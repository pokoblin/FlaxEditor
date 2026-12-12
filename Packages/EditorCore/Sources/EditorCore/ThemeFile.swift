import Foundation

/// 主题文件（~/Library/Application Support/FlaxEditor/Themes/*.json）：
/// ```json
/// {
///   "name": "Solarized Light",
///   "appearance": "light",
///   "colors": { "background": "#FDF6E3", "text": "#657B83", "keyword": "#859900", "selection": "#EEE8D5CC" }
/// }
/// ```
/// appearance 为 light / dark，省略时按背景亮度判断。颜色为 #RRGGBB 或 #RRGGBBAA，缺少的键用默认值。
public struct ThemeFile: Codable, Equatable, Sendable {
    public var name: String
    public var appearance: String?
    public var colors: [String: String]

    public init(name: String, appearance: String? = nil, colors: [String: String]) {
        self.name = name
        self.appearance = appearance
        self.colors = colors
    }

    /// 界面颜色键（顺序即设置里的显示顺序）
    public static let interfaceKeys = ["background", "text", "selection", "currentLine", "lineNumber", "currentLineNumber", "findHighlight", "invisibles", "bracketHighlight", "selectionInstance",
                                       "gitAdded", "gitModified", "gitDeleted"]
    /// 编辑区以外的界面颜色键（侧栏底色、标签栏和状态栏底色、强调色），可省略，省略时由编辑区颜色推算
    public static let chromeKeys = ["sidebar", "chrome", "accent"]
    /// 语法颜色键（与 TokenKind 的 rawValue 一致）
    public static var syntaxKeys: [String] { TokenKind.allCases.map(\.rawValue) }
    public static var allKeys: [String] { interfaceKeys + syntaxKeys }
    /// 设置里可编辑的全部颜色键
    public static var editableKeys: [String] { interfaceKeys + chromeKeys + syntaxKeys }

    public static func decode(_ data: Data) throws -> ThemeFile {
        try JSONDecoder().decode(ThemeFile.self, from: data)
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// 由名称生成文件名（去掉路径分隔符等）
    public static func fileName(for name: String) -> String {
        let cleaned = name.map { "/\\:?*\"<>|".contains($0) ? "-" : $0 }
        let base = String(cleaned).trimmingCharacters(in: .whitespaces)
        return (base.isEmpty ? "Theme" : base) + ".json"
    }
}

/// 十六进制颜色 #RGB / #RRGGBB / #RRGGBBAA
public struct HexColor: Equatable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public init?(_ string: String) {
        var hex = string.trimmingCharacters(in: .whitespaces)
        if hex.hasPrefix("#") { hex.removeFirst() }
        if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
        guard hex.count == 6 || hex.count == 8, let value = UInt64(hex, radix: 16) else { return nil }
        let hasAlpha = hex.count == 8
        let rgb = hasAlpha ? value >> 8 : value
        red = Double((rgb >> 16) & 0xFF) / 255
        green = Double((rgb >> 8) & 0xFF) / 255
        blue = Double(rgb & 0xFF) / 255
        alpha = hasAlpha ? Double(value & 0xFF) / 255 : 1
    }

    public var string: String {
        func byte(_ value: Double) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        var result = String(format: "#%02X%02X%02X", byte(red), byte(green), byte(blue))
        if byte(alpha) < 255 { result += String(format: "%02X", byte(alpha)) }
        return result
    }

    /// 相对亮度（0 黑 … 1 白），用于判断主题深浅
    public var luminance: Double { 0.2126 * red + 0.7152 * green + 0.0722 * blue }
}
