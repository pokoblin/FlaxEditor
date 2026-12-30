import EditorCore
import Foundation
import JavaScriptCore
import QuickLookUI

/// Finder 里按空格预览 Markdown：返回排好版的静态 HTML
final class PreviewProvider: QLPreviewProvider, QLPreviewingController {
    func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {
        let url = request.fileURL
        return QLPreviewReply(dataOfContentType: .html, contentSize: CGSize(width: 820, height: 1000)) { reply in
            reply.stringEncoding = .utf8
            let source = FileEncoding.detect(try Data(contentsOf: url)).0.normalizingLineEndings()
            return Data(Self.page(source).utf8)
        }
    }

    private static func page(_ source: String) -> String {
        let themes = Dictionary(BuiltInThemes.load().map { ($0.id, $0.file.colors) }, uniquingKeysWith: { first, _ in first })
        let katex = KaTeX()
        return MarkdownQuickLook.html(source, light: themes["flax-bloom-light"] ?? [:], dark: themes["flax-bloom-dark"] ?? [:],
                                      renderMath: katex.render, mathCSS: { KaTeX.css })
    }
}

/// 用 JavaScriptCore 把公式排成 HTML；库在遇到第一个公式时才载入
private final class KaTeX {
    private lazy var katex: JSValue? = {
        guard let source = Self.resource("katex.min", "js"), let context = JSContext() else { return nil }
        context.evaluateScript(source)
        return context.objectForKeyedSubscript("katex")
    }()

    func render(_ tex: String, display: Bool) -> String? {
        let html = katex?.invokeMethod("renderToString", withArguments: [tex, ["displayMode": display, "throwOnError": false]])
        return html?.isString == true ? html?.toString() : nil
    }

    /// 样式，字体（只要 woff2）写成 data URI
    static var css: String? {
        guard let css = resource("katex.min", "css") else { return nil }
        let pattern = try! NSRegularExpression(pattern: #"url\(fonts/([^)]+?)\.woff2\) format\("woff2"\)(,url\(fonts/[^)]+\) format\("[^"]+"\))*"#)
        let text = css as NSString
        var out = "", position = 0
        for match in pattern.matches(in: css, range: NSRange(location: 0, length: text.length)) {
            guard let url = Bundle.main.url(forResource: text.substring(with: match.range(at: 1)), withExtension: "woff2"),
                  let font = try? Data(contentsOf: url) else { continue }
            out += text.substring(with: NSRange(location: position, length: match.range.location - position))
            out += "url(data:font/woff2;base64,\(font.base64EncodedString())) format(\"woff2\")"
            position = NSMaxRange(match.range)
        }
        return out + text.substring(from: position)
    }

    private static func resource(_ name: String, _ ext: String) -> String? {
        Bundle.main.url(forResource: name, withExtension: ext).flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    }
}
