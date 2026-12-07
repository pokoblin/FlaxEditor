import AppKit
import EditorCore
import UniformTypeIdentifiers
import WebKit

/// Markdown 预览：后台渲染成 HTML，WKWebView 显示；停止输入 200 ms 后按块增量更新。
///
/// 页面脚本一律禁止，同步滚动和增量更新的脚本在 WKContentWorld.defaultClient 里运行。
/// 页面经自定义协议载入，地址位于文档所在文件夹，所以相对路径的本地图片能正常显示。
final class MarkdownPreviewController: NSViewController, WKNavigationDelegate, WKScriptMessageHandler {
    /// 预览滚动后，编辑器跟到对应的源码行（行号可带小数；atBottom、atTop 为滚到了底 / 顶）
    var onScroll: ((_ line: Double, _ atTop: Bool, _ atBottom: Bool) -> Void)?
    /// 点击指向其他 Markdown 文件的链接
    var onOpenMarkdown: ((URL) -> Void)?
    /// 内容更新完（可以同步滚动位置了）
    var onContentUpdate: (() -> Void)?
    /// 预览里的“导出为 PDF…”（右上角按钮、右键菜单）
    var onExportPDF: (() -> Void)?

    private var webView: WKWebView!
    private let schemeHandler = PreviewSchemeHandler()
    private let settings = EditorSettings.shared

    private static let renderQueue = DispatchQueue(label: "FlaxEditor.MarkdownPreview", qos: .userInitiated)
    /// 只在 renderQueue 上使用
    private let renderer = MarkdownHTMLRenderer { code, language in
        CodeBlockHighlighting.tokens(code: code, language: language, usesTreeSitter: MarkdownPreviewController.usesTreeSitter)
    }
    private static var usesTreeSitter: Bool { UserDefaults.standard.bool(forKey: EditorSettings.Key.usesTreeSitter) }

    /// 已显示（或正在送往页面）的内容
    private var content = MarkdownPreviewContent(blocks: [], isFlat: false)
    private var generation = 0
    private var renderWork: DispatchWorkItem?
    private var isPageReady = false
    private var pendingScroll: (line: Double, atBottom: Bool)?
    private var themeCSS = ""
    private var loadedRemoteImages = false

    /// 文档所在位置（相对路径据此解析）
    var documentURL: URL? {
        didSet {
            guard documentURL?.deletingLastPathComponent() != oldValue?.deletingLastPathComponent() else { return }
            if isViewLoaded { loadPage() }
        }
    }

    override func loadView() {
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(schemeHandler, forURLScheme: MarkdownPreviewPage.scheme)
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.suppressesIncrementalRendering = false
        let controller = configuration.userContentController
        controller.addUserScript(WKUserScript(source: MarkdownPreviewPage.script, injectionTime: .atDocumentEnd,
                                              forMainFrameOnly: true, in: .defaultClient))
        controller.add(WeakScriptMessageHandler(self), contentWorld: .defaultClient, name: "flax")

        let webView = PreviewWebView(frame: NSRect(x: 0, y: 0, width: 400, height: 400), configuration: configuration)
        webView.onExportPDF = { [weak self] in self?.onExportPDF?() }
        webView.navigationDelegate = self
        webView.allowsMagnification = true
        webView.allowsBackForwardNavigationGestures = false
        webView.setValue(false, forKey: "drawsBackground")
        self.webView = webView
        schemeHandler.page = { [weak self] in self?.pageHTML() ?? "" }
        let container = PreviewContainerView(webView: webView)
        container.exportButton.target = self
        container.exportButton.action = #selector(exportPDF(_:))
        view = container
        loadPage()
    }

    deinit {
        webView?.configuration.userContentController.removeAllScriptMessageHandlers()
    }

    // MARK: 内容

    /// 文本变了：immediately 为 false 时等 200 ms 没有新的变化再渲染
    func setText(_ text: String, immediately: Bool) {
        renderWork?.cancel()
        generation += 1
        let generation = generation
        let renderer = renderer
        let work = DispatchWorkItem { [weak self] in
            Self.renderQueue.async {
                let result = renderer.render(text)
                DispatchQueue.main.async {
                    guard let self, self.generation == generation else { return }
                    self.show(result)
                }
            }
        }
        renderWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (immediately ? 0 : 0.2), execute: work)
    }

    private func show(_ result: MarkdownPreviewContent) {
        guard result != content else { return }
        content = result
        guard isPageReady else { return }
        let blocks = result.blocks.map { ["h": $0.html, "s": $0.startLine] as [String: Any] }
        evaluate("fx.update(p)", arguments: ["p": ["flat": result.isFlat, "blocks": blocks]]) { [weak self] in
            self?.onContentUpdate?()
        }
    }

    // MARK: 页面

    private var pageURL: URL {
        var components = URLComponents()
        components.scheme = MarkdownPreviewPage.scheme
        components.host = "local"
        let directory = documentURL?.deletingLastPathComponent().path ?? "/untitled"
        components.path = (directory.hasSuffix("/") ? directory : directory + "/") + MarkdownPreviewPage.pageName
        return components.url!
    }

    private func pageHTML() -> String {
        MarkdownPreviewPage.html(body: content.bodyHTML, themeCSS: themeCSS, allowsRemoteImages: loadedRemoteImages)
    }

    /// 重新载入整页（打开时、换了文件夹、远程图片设置改了）
    private func loadPage() {
        isPageReady = false
        themeCSS = makeThemeCSS()
        loadedRemoteImages = settings.markdownLoadsRemoteImages
        webView.load(URLRequest(url: pageURL))
    }

    /// 主题、字体或远程图片设置变了
    func settingsDidChange() {
        guard isViewLoaded else { return }
        if loadedRemoteImages != settings.markdownLoadsRemoteImages { return loadPage() }
        let css = makeThemeCSS()
        guard css != themeCSS else { return }
        themeCSS = css
        if isPageReady { evaluate("fx.setCSS(c)", arguments: ["c": css]) }
    }

    private func makeThemeCSS() -> String {
        let theme = settings.theme
        let light = theme.file(named: theme.title, forDark: theme.appearance == nil ? false : nil).colors
        let dark = theme.appearance == nil ? theme.file(named: theme.title, forDark: true).colors : nil
        let codeFont: String
        if let family = settings.fontFamily {
            codeFont = "\"\(family.replacingOccurrences(of: "\"", with: ""))\", ui-monospace, Menlo, monospace"
        } else {
            codeFont = "ui-monospace, SFMono-Regular, Menlo, monospace"
        }
        return MarkdownPreviewPage.themeCSS(light: light, dark: dark, codeFont: codeFont, fontSize: Double(settings.fontSize) + 2)
    }

    // MARK: 同步滚动

    /// 编辑器滚动后，预览跟到对应的源码行
    func scroll(toLine line: Double, atBottom: Bool) {
        guard isPageReady else {
            pendingScroll = (line, atBottom)
            return
        }
        evaluate("fx.scrollToLine(l, b)", arguments: ["l": line, "b": atBottom])
    }

    /// 预览可见区顶部对应的源码行
    func topLine(completion: @escaping (Double?) -> Void) {
        guard isPageReady else { return completion(nil) }
        webView.callAsyncJavaScript("return fx.topLine()", arguments: [:], in: nil, in: .defaultClient) { result in
            completion((try? result.get()) as? Double ?? ((try? result.get()) as? NSNumber)?.doubleValue)
        }
    }

    @objc private func exportPDF(_ sender: Any?) {
        onExportPDF?()
    }

    func focus() {
        view.window?.makeFirstResponder(webView)
    }

    private func evaluate(_ script: String, arguments: [String: Any] = [:], completion: (() -> Void)? = nil) {
        webView.callAsyncJavaScript(script, arguments: arguments, in: nil, in: .defaultClient) { _ in completion?() }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        switch type {
        case "ready":
            isPageReady = true
            // 页面是按当时的内容生成的；之后又有变化就补一次
            let blocks = content.blocks.map { ["h": $0.html, "s": $0.startLine] as [String: Any] }
            evaluate("fx.update(p)", arguments: ["p": ["flat": content.isFlat, "blocks": blocks]]) { [weak self] in
                guard let self else { return }
                if let pending = self.pendingScroll {
                    self.pendingScroll = nil
                    self.scroll(toLine: pending.line, atBottom: pending.atBottom)
                } else {
                    self.onContentUpdate?()
                }
            }
        case "scroll":
            let line = (body["line"] as? Double) ?? 0
            onScroll?(line, (body["atTop"] as? Bool) ?? false, (body["atBottom"] as? Bool) ?? false)
        default:
            break
        }
    }

    // MARK: 链接

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { return decisionHandler(.cancel) }
        let isPage = url.scheme == MarkdownPreviewPage.scheme && url.path == pageURL.path
        if navigationAction.navigationType == .linkActivated {
            // 页内锚点照常跳转
            if isPage, url.fragment != nil { return decisionHandler(.allow) }
            decisionHandler(.cancel)
            open(url)
            return
        }
        if isPage || navigationAction.targetFrame?.isMainFrame == false && url.scheme == MarkdownPreviewPage.scheme {
            return decisionHandler(.allow)
        }
        decisionHandler(.cancel)
    }

    private func open(_ url: URL) {
        switch url.scheme?.lowercased() {
        case MarkdownPreviewPage.scheme:
            let file = URL(fileURLWithPath: url.path)
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: file.path, isDirectory: &isDirectory) else { return NSSound.beep() }
            if !isDirectory.boolValue, ["md", "markdown", "mdown", "mkd", "mkdn"].contains(file.pathExtension.lowercased()) {
                onOpenMarkdown?(file)
            } else {
                NSWorkspace.shared.open(file)
            }
        case "http", "https", "mailto":
            NSWorkspace.shared.open(url)
        default:
            NSSound.beep()
        }
    }

    func webView(_ webView: WKWebView, webContentProcessDidTerminate webView2: WKWebView) {
        loadPage()
    }
}

/// 消息处理器被 WKUserContentController 强引用，经这一层弱引用避免循环引用
private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?

    init(_ target: WKScriptMessageHandler) { self.target = target }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

/// 预览的网页视图：右键菜单末尾加“导出为 PDF…”
private final class PreviewWebView: WKWebView {
    var onExportPDF: (() -> Void)?

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        guard onExportPDF != nil else { return }
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        let item = NSMenuItem(title: String(localized: "Export as PDF…"), action: #selector(exportPDF(_:)), keyEquivalent: "")
        item.target = self
        menu.addItem(item)
    }

    @objc private func exportPDF(_ sender: Any?) {
        onExportPDF?()
    }
}

/// 预览外层：网页视图铺满，鼠标移进来时右上角显示“导出为 PDF”按钮
private final class PreviewContainerView: NSView {
    let exportButton: NSButton

    init(webView: WKWebView) {
        let image = NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: String(localized: "Export as PDF…"))
        exportButton = NSButton(image: image ?? NSImage(), target: nil, action: nil)
        super.init(frame: webView.frame)
        webView.autoresizingMask = [.width, .height]
        webView.frame = bounds
        addSubview(webView)
        exportButton.bezelStyle = .recessed
        exportButton.showsBorderOnlyWhileMouseInside = true
        exportButton.toolTip = String(localized: "Export as PDF…")
        exportButton.alphaValue = 0
        exportButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(exportButton)
        NSLayoutConstraint.activate([
            exportButton.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            exportButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
        ])
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func mouseEntered(with event: NSEvent) {
        setButtonVisible(true)
    }

    override func mouseExited(with event: NSEvent) {
        setButtonVisible(false)
    }

    private func setButtonVisible(_ visible: Bool) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            exportButton.animator().alphaValue = visible ? 1 : 0
        }
    }
}

/// flaxpreview://local/<路径>：页面本身由 page 生成，其余按路径读本地文件（图片等）
final class PreviewSchemeHandler: NSObject, WKURLSchemeHandler {
    var page: (() -> String)?
    private var stopped = Set<ObjectIdentifier>()

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return task.didFailWithError(URLError(.badURL)) }
        if url.lastPathComponent == MarkdownPreviewPage.pageName {
            let data = Data((page?() ?? "").utf8)
            return finish(task, url: url, data: data, mimeType: "text/html", encoding: "utf-8")
        }
        let path = url.path
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var isDirectory: ObjCBool = false
            let data = FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && !isDirectory.boolValue
                ? try? Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe) : nil
            let type = UTType(filenameExtension: (path as NSString).pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            DispatchQueue.main.async {
                guard let self, !self.stopped.contains(ObjectIdentifier(task)) else { return }
                if let data {
                    self.finish(task, url: url, data: data, mimeType: type, encoding: nil)
                } else {
                    task.didFailWithError(URLError(.fileDoesNotExist))
                }
            }
        }
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {
        stopped.insert(ObjectIdentifier(task))
    }

    private func finish(_ task: WKURLSchemeTask, url: URL, data: Data, mimeType: String, encoding: String?) {
        let response = URLResponse(url: url, mimeType: mimeType, expectedContentLength: data.count, textEncodingName: encoding)
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }
}
