import Foundation

/// Finder 快速查看里的 Markdown 页面：静态 HTML，浅色和深色跟随系统。
/// 快速查看不执行脚本，公式要先渲染好；Mermaid 图显示原文
public enum MarkdownQuickLook {
    /// 公式 → HTML；渲染不了时返回 nil（显示原文）
    public typealias MathRenderer = (_ tex: String, _ display: Bool) -> String?

    /// 太长的文件只显示开头这么多字符
    static let lengthLimit = 1_000_000

    /// mathCSS 只在文档里有公式时才取
    public static func html(_ source: String, light: [String: String], dark: [String: String], fontSize: Double = 14,
                            renderMath: MathRenderer? = nil, mathCSS: () -> String? = { nil }) -> String {
        let renderer = MarkdownHTMLRenderer { CodeBlockHighlighting.regexTokens(code: $0, language: $1) }
        var body = renderer.render(shortened(source)).bodyHTML
        body = withoutUnreachableImages(WikiLink.removingLinks(fromHTML: body))
        var css = MarkdownPreviewPage.themeCSS(light: light, dark: dark, codeFont: MarkdownPreviewPage.defaultCodeFonts, fontSize: fontSize)
        if let renderMath, MarkdownPreviewPage.richContentNeeds(body).math {
            body = renderingMath(in: body, renderMath)
            if let math = mathCSS() { css += "\n" + math }
        }
        return """
        <!DOCTYPE html>
        <html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'; font-src data:; form-action 'none'">
        <style>\(MarkdownPreviewPage.baseCSS)
        \(css)
        .fx-image { color: var(--muted); }</style>
        </head><body>
        \(body)
        </body></html>
        """
    }

    static func shortened(_ source: String) -> String {
        let text = source as NSString
        guard text.length > lengthLimit else { return source }
        return text.substring(to: text.lineRange(for: NSRange(location: lengthLimit, length: 0)).location)
    }

    private static let mathPattern = try! NSRegularExpression(pattern: #"<span class="math-(inline|display)">([^<]*)</span>"#)

    static func renderingMath(in html: String, _ render: MathRenderer) -> String {
        replacing(mathPattern, in: html) { match, text in
            let tex = text.substring(with: match.range(at: 2))
                .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
                .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&amp;", with: "&")
            let kind = text.substring(with: match.range(at: 1))
            return render(tex, kind == "display").map { "<span class=\"math-\(kind)\">\($0)</span>" }
        }
    }

    private static let imagePattern = try! NSRegularExpression(pattern: #"<img src="(?!data:)[^"]*" alt="([^"]*)"[^>]*>"#)

    /// 快速查看读不到文档旁边和网上的图片：显示图片的说明文字
    static func withoutUnreachableImages(_ html: String) -> String {
        replacing(imagePattern, in: html) { match, text in
            "<span class=\"fx-image\">\(text.substring(with: match.range(at: 1)))</span>"
        }
    }

    private static func replacing(_ pattern: NSRegularExpression, in html: String,
                                  with replacement: (NSTextCheckingResult, NSString) -> String?) -> String {
        let text = html as NSString
        var out = "", position = 0
        for match in pattern.matches(in: html, range: NSRange(location: 0, length: text.length)) {
            guard let string = replacement(match, text) else { continue }
            out += text.substring(with: NSRange(location: position, length: match.range.location - position)) + string
            position = NSMaxRange(match.range)
        }
        return out + text.substring(from: position)
    }
}
