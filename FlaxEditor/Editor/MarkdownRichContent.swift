import AppKit
import EditorCore
import WebKit

/// 给预览 / PDF 页面按需注入 Mermaid 和 KaTeX，并渲染页面里的图和公式。
/// 库文件随应用打包（Resources/MarkdownRendering），每个页面只注入一次。
final class MarkdownRichContent {
    private var loaded: Set<String> = []
    private var running = false
    private var rerun = false
    /// 渲染期间又来的最新页面：重跑时按它决定要注入哪些库
    private var latestHTML: String?

    /// 页面重新载入后调用
    func reset() {
        loaded = []
    }

    func render(in webView: WKWebView, html: String, completion: (() -> Void)? = nil) {
        let needs = MarkdownPreviewPage.richContentNeeds(html)
        guard needs.mermaid || needs.math else { completion?(); return }
        if running {
            rerun = true
            latestHTML = html
            completion?()
            return
        }
        running = true
        var steps: [(String, String, [String: Any])] = []
        if !loaded.contains("glue") {
            steps.append(("glue", MarkdownPreviewPage.richContentScript, [:]))
        }
        if needs.math, !loaded.contains("katex"), let source = Self.katexSource, let css = Self.katexCSS {
            steps.append(("katex", source, [:]))
            steps.append(("katex-css", "fxAddStyle('fx-katex', css)", ["css": css]))
        }
        if needs.mermaid, !loaded.contains("mermaid"), let source = Self.mermaidSource {
            steps.append(("mermaid", source, [:]))
        }
        run(steps[...], in: webView) { [weak self, weak webView] in
            guard let self, let webView else { completion?(); return }
            webView.callAsyncJavaScript("return await window.fxRender()", arguments: [:], in: nil, in: .defaultClient) { [weak self, weak webView] _ in
                guard let self else { completion?(); return }
                self.running = false
                if self.rerun, let webView {
                    self.rerun = false
                    let next = self.latestHTML ?? html
                    self.latestHTML = nil
                    self.render(in: webView, html: next, completion: completion)
                } else {
                    completion?()
                }
            }
        }
    }

    private func run(_ steps: ArraySlice<(String, String, [String: Any])>, in webView: WKWebView, completion: @escaping () -> Void) {
        guard let (name, source, arguments) = steps.first else { return completion() }
        let next = { [weak self, weak webView] in
            self?.loaded.insert(name)
            guard let webView else { return completion() }
            self?.run(steps.dropFirst(), in: webView, completion: completion)
        }
        if arguments.isEmpty {
            webView.evaluateJavaScript(source, in: nil, in: .defaultClient) { _ in next() }
        } else {
            webView.callAsyncJavaScript(source, arguments: arguments, in: nil, in: .defaultClient) { _ in next() }
        }
    }

    // MARK: 库文件

    private static func resource(_ name: String, _ ext: String) -> String? {
        Bundle.main.url(forResource: name, withExtension: ext).flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    }

    private static let mermaidSource = resource("mermaid.min", "js")
    private static let katexSource = resource("katex.min", "js")

    /// KaTeX 样式：字体改为经 flaxpreview 协议读取应用包里的 woff2（只留 woff2 一种格式）
    private static let katexCSS: String? = {
        guard var css = resource("katex.min", "css"), let directory = Bundle.main.resourceURL else { return nil }
        let base = MarkdownPreviewPage.scheme + "://local" + (directory.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? directory.path)
        let fonts = try! NSRegularExpression(pattern: #"url\(fonts/([^)]+?)\.woff2\) format\("woff2"\)(,url\(fonts/[^)]+\) format\("[^"]+"\))*"#)
        css = fonts.stringByReplacingMatches(in: css, range: NSRange(location: 0, length: (css as NSString).length),
                                             withTemplate: "url(\(NSRegularExpression.escapedTemplate(for: base))/$1.woff2) format(\"woff2\")")
        return css
    }()
}
