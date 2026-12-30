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
    /// 点击 [[文件名]] 链接
    var onOpenWikiLink: ((_ target: String, _ heading: String?) -> Void)?
    /// 内容更新完（可以同步滚动位置了）
    var onContentUpdate: (() -> Void)?
    /// 预览里的“导出为 PDF…”（右上角按钮、右键菜单）
    var onExportPDF: (() -> Void)?

    private var webView: WKWebView!
    private var toolbar: PreviewToolbar!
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
    private let richContent = MarkdownRichContent()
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
        webView.onZoom = { [weak self] larger in self?.zoom(larger: larger) }
        webView.navigationDelegate = self
        webView.allowsMagnification = true
        webView.allowsBackForwardNavigationGestures = false
        webView.setValue(false, forKey: "drawsBackground")
        self.webView = webView
        schemeHandler.page = { [weak self] in self?.pageHTML() ?? "" }
        let toolbar = PreviewToolbar()
        toolbar.onBodyFont = { EditorSettings.shared.markdownPreviewBodyFont = $0 }
        toolbar.onCodeFont = { EditorSettings.shared.markdownPreviewCodeFont = $0 }
        toolbar.onZoom = { [weak self] larger in self?.zoom(larger: larger) }
        toolbar.onExportPDF = { [weak self] in self?.onExportPDF?() }
        self.toolbar = toolbar
        view = PreviewContainerView(toolbar: toolbar, webView: webView)
        toolbar.update(settings: settings)
        loadPage()
    }

    deinit {
        guard let webView else { return }
        performOnMain { webView.configuration.userContentController.removeAllScriptMessageHandlers() }
    }

    // MARK: 内容

    /// 文本变了：immediately 为 false 时等 200 ms 没有新的变化再渲染。
    /// 文本到真正渲染时才取，连续打字时不必每次按键都复制一遍全文。
    func setText(_ text: @escaping @autoclosure () -> String, immediately: Bool) {
        renderWork?.cancel()
        generation += 1
        let generation = generation
        // 渲染器有缓存，只在串行的 renderQueue 上用
        let renderer = UncheckedSendable(renderer)
        let work = DispatchWorkItem { [weak self] in
            let text = text()
            Self.renderQueue.async {
                let result = renderer.value.render(text)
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
            self?.renderRichContent()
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

    /// Mermaid 图和公式（库按需注入）
    private func renderRichContent() {
        richContent.render(in: webView, html: content.blocks.map(\.html).joined())
    }

    private func pageHTML() -> String {
        MarkdownPreviewPage.html(body: content.bodyHTML, themeCSS: themeCSS, allowsRemoteImages: loadedRemoteImages)
    }

    /// 重新载入整页（打开时、换了文件夹、远程图片设置改了）
    private func loadPage() {
        isPageReady = false
        richContent.reset()
        themeCSS = makeThemeCSS()
        loadedRemoteImages = settings.markdownLoadsRemoteImages
        webView.load(URLRequest(url: pageURL))
    }

    /// 主题、字体或远程图片设置变了
    func settingsDidChange() {
        guard isViewLoaded else { return }
        toolbar.update(settings: settings)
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
        let codeFont = MarkdownPreviewPage.fontFamily(settings.markdownPreviewCodeFont ?? settings.fontFamily,
                                                      fallback: MarkdownPreviewPage.defaultCodeFonts)
        let bodyFont = MarkdownPreviewPage.fontFamily(settings.markdownPreviewBodyFont, fallback: MarkdownPreviewPage.defaultBodyFonts)
        let fontSize = ((Double(settings.fontSize) + 2) * settings.markdownPreviewZoom * 10).rounded() / 10
        return MarkdownPreviewPage.themeCSS(light: light, dark: dark, codeFont: codeFont, fontSize: fontSize, bodyFont: bodyFont)
    }

    /// 放大（larger 为 true）、缩小一级，nil 为恢复 100%；所有预览和导出的 PDF 共用这个比例
    private func zoom(larger: Bool?) {
        let current = settings.markdownPreviewZoom
        guard let larger else {
            if current != 1 { settings.markdownPreviewZoom = 1 }
            return
        }
        guard let next = MarkdownPreviewPage.zoom(from: current, larger: larger) else { return NSSound.beep() }
        settings.markdownPreviewZoom = next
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
                self.renderRichContent()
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
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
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
            } else if isDirectory.boolValue {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            } else {
                Self.openLinkedFile(file)
            }
        case WikiLink.scheme:
            if let link = WikiLink.parse(url) { onOpenWikiLink?(link.target, link.heading) }
        case "http", "https", "mailto":
            NSWorkspace.shared.open(url)
        default:
            NSSound.beep()
        }
    }

    /// 预览里链接到的本地文件：文本（含脚本）在编辑器里打开，图片、PDF、音视频交给系统查看，
    /// 其余（App、.command、可执行文件等）只在 Finder 中显示。克隆来的仓库没有隔离标记，直接打开等于点一下就运行
    static func openLinkedFile(_ file: URL) {
        let type = (try? file.resourceValues(forKeys: [.contentTypeKey]))?.contentType
        let viewable: [UTType] = [.image, .pdf, .audiovisualContent]
        if let type, type.conforms(to: .text) {
            NSDocumentController.shared.openDocument(withContentsOf: file, display: true) { _, _, _ in }
        } else if let type, viewable.contains(where: type.conforms(to:)) {
            NSWorkspace.shared.open(file)
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([file])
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

/// 预览的网页视图：右键菜单末尾加“导出为 PDF…”；焦点在预览里时，显示菜单的放大、缩小、实际大小改的是预览
private final class PreviewWebView: WKWebView {
    var onExportPDF: (() -> Void)?
    var onZoom: ((_ larger: Bool?) -> Void)?

    @objc func increaseFontSize(_ sender: Any?) { onZoom?(true) }
    @objc func decreaseFontSize(_ sender: Any?) { onZoom?(false) }
    @objc func resetFontSize(_ sender: Any?) { onZoom?(nil) }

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

/// 预览外层：顶部工具条，下面网页视图铺满
private final class PreviewContainerView: NSView {
    init(toolbar: PreviewToolbar, webView: WKWebView) {
        super.init(frame: webView.frame)
        for subview in [toolbar, webView] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            addSubview(subview)
        }
        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: topAnchor),
            toolbar.leadingAnchor.constraint(equalTo: leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: trailingAnchor),
            toolbar.heightAnchor.constraint(equalToConstant: PreviewToolbar.height),
            webView.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 预览顶部的工具条：正文字体、代码字体 | 缩小、比例（点按恢复 100%）、放大 | 导出 PDF
private final class PreviewToolbar: ChromeView {
    static let height: CGFloat = 28

    var onBodyFont: ((String?) -> Void)?
    var onCodeFont: ((String?) -> Void)?
    var onZoom: ((_ larger: Bool?) -> Void)?
    var onExportPDF: (() -> Void)?

    private let bodyPicker = FontFamilyPicker(nilTitle: String(localized: "System Font"),
                                              monospacedOnlyKey: "previewBodyFontPickerMonospacedOnly", monospacedOnlyDefault: false)
    private let codePicker = FontFamilyPicker(nilTitle: String(localized: "Same as Editor"))
    private let zoomOutButton = PreviewToolbar.iconButton("textformat.size.smaller", String(localized: "Zoom Out"))
    private let zoomInButton = PreviewToolbar.iconButton("textformat.size.larger", String(localized: "Zoom In"))
    private let zoomButton = NSButton(title: "100%", target: nil, action: nil)
    private let exportButton = PreviewToolbar.iconButton("square.and.arrow.up", String(localized: "Export as PDF…"))
    private let bodyIcon = PreviewToolbar.icon("textformat")
    private let codeIcon = PreviewToolbar.icon("curlybraces")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        clipsToBounds = true

        for (picker, label) in [(bodyPicker, String(localized: "Body Font")), (codePicker, String(localized: "Code Font"))] {
            picker.isBordered = false
            picker.controlSize = .small
            picker.titleFontSize = NSFont.smallSystemFontSize
            picker.toolTipLabel = label
            picker.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            picker.widthAnchor.constraint(lessThanOrEqualToConstant: 200).isActive = true
        }
        bodyPicker.onSelect = { [weak self] in self?.onBodyFont?($0) }
        codePicker.onSelect = { [weak self] in self?.onCodeFont?($0) }

        zoomButton.isBordered = false
        zoomButton.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        zoomButton.toolTip = String(localized: "Actual Size")
        zoomButton.setContentHuggingPriority(.required, for: .horizontal)
        zoomButton.widthAnchor.constraint(equalToConstant: 38).isActive = true

        for (button, action) in [(zoomOutButton, #selector(zoomOut(_:))), (zoomInButton, #selector(zoomIn(_:))),
                                 (zoomButton, #selector(resetZoom(_:))), (exportButton, #selector(exportPDF(_:)))] {
            button.target = self
            button.action = action
        }

        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let stack = NSStackView(views: [bodyIcon, bodyPicker, codeIcon, codePicker,
                                        spacer, zoomOutButton, zoomButton, zoomInButton, PreviewToolbar.separator(), exportButton])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 4
        stack.setCustomSpacing(12, after: bodyPicker)
        stack.setCustomSpacing(8, after: zoomInButton)
        stack.setCustomSpacing(8, after: stack.views[stack.views.count - 2])
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 10, bottom: 1, right: 8)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        applyColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func chromeDidChange() {
        super.chromeDidChange()
        applyColors()
    }

    private func applyColors() {
        let chrome = ChromeColors.current
        for picker in [bodyPicker, codePicker] { picker.titleColor = chrome.secondaryText }
        for button in [zoomOutButton, zoomInButton, zoomButton, exportButton] { button.contentTintColor = chrome.secondaryText }
        for icon in [bodyIcon, codeIcon] { icon.contentTintColor = chrome.tertiaryText }
    }

    func update(settings: EditorSettings) {
        bodyPicker.selection = settings.markdownPreviewBodyFont
        codePicker.selection = settings.markdownPreviewCodeFont
        let zoom = settings.markdownPreviewZoom
        zoomButton.title = "\(Int((zoom * 100).rounded()))%"
        zoomOutButton.isEnabled = MarkdownPreviewPage.zoom(from: zoom, larger: false) != nil
        zoomInButton.isEnabled = MarkdownPreviewPage.zoom(from: zoom, larger: true) != nil
    }

    @objc private func zoomOut(_ sender: Any?) { onZoom?(false) }
    @objc private func zoomIn(_ sender: Any?) { onZoom?(true) }
    @objc private func resetZoom(_ sender: Any?) { onZoom?(nil) }
    @objc private func exportPDF(_ sender: Any?) { onExportPDF?() }

    private static func iconButton(_ symbol: String, _ title: String) -> NSButton {
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .regular))
        let button = NSButton(image: image ?? NSImage(), target: nil, action: nil)
        button.isBordered = false
        button.toolTip = title
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.widthAnchor.constraint(equalToConstant: 24).isActive = true
        return button
    }

    private static func icon(_ symbol: String) -> NSImageView {
        let view = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .regular)) ?? NSImage())
        view.setContentHuggingPriority(.required, for: .horizontal)
        return view
    }

    private static func separator() -> NSView {
        ChromeSeparator(height: 14)
    }

    override func draw(_ dirtyRect: NSRect) {
        let chrome = ChromeColors.current
        chrome.background.setFill()
        dirtyRect.intersection(bounds).fill()
        chrome.separator.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill() // 底部分隔线
    }
}

/// flaxpreview://local/<路径>：页面本身由 page 生成，其余按路径读本地文件（图片等）
final class PreviewSchemeHandler: NSObject, WKURLSchemeHandler {
    var page: (() -> String)?
    /// 正在后台读文件的任务。记进行中的而不是记已停止的：任务对象释放后地址会被新任务复用，
    /// 只增不减的「已停止」集合会让复用了地址的新请求永远收不到数据
    private var active = Set<ObjectIdentifier>()

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return task.didFailWithError(URLError(.badURL)) }
        if url.lastPathComponent == MarkdownPreviewPage.pageName {
            let data = Data((page?() ?? "").utf8)
            return finish(task, url: url, data: data, mimeType: "text/html", encoding: "utf-8")
        }
        let path = url.path
        active.insert(ObjectIdentifier(task))
        // 任务只在主线程上使用；后台只读文件（闭包持有任务，结果回来前它的地址不会被复用）
        let task = UncheckedSendable(task)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var isDirectory: ObjCBool = false
            let data = FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && !isDirectory.boolValue
                ? try? Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe) : nil
            let type = UTType(filenameExtension: (path as NSString).pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            DispatchQueue.main.async {
                guard let self, self.active.remove(ObjectIdentifier(task.value)) != nil else { return }
                if let data {
                    self.finish(task.value, url: url, data: data, mimeType: type, encoding: nil)
                } else {
                    task.value.didFailWithError(URLError(.fileDoesNotExist))
                }
            }
        }
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {
        active.remove(ObjectIdentifier(task))
    }

    private func finish(_ task: WKURLSchemeTask, url: URL, data: Data, mimeType: String, encoding: String?) {
        let response = URLResponse(url: url, mimeType: mimeType, expectedContentLength: data.count, textEncodingName: encoding)
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }
}
