import AppKit
import EditorCore
import PDFKit
import WebKit

/// 导出 PDF 的选项（保存面板里设置，记在用户默认设置里）
struct MarkdownPDFOptions {
    /// 正文字体族（nil 为系统字体）
    var bodyFont: String?
    /// 代码字体族（nil 为与编辑器相同）
    var codeFont: String?
    var fontSize: Double

    private enum Key {
        static let bodyFont = "pdfExportBodyFont"
        static let codeFont = "pdfExportCodeFont"
        static let fontSize = "pdfExportFontSize"
    }

    static var saved: MarkdownPDFOptions {
        let defaults = UserDefaults.standard
        let size = defaults.double(forKey: Key.fontSize)
        return MarkdownPDFOptions(bodyFont: defaults.string(forKey: Key.bodyFont),
                                  codeFont: defaults.string(forKey: Key.codeFont),
                                  fontSize: MarkdownPDFExport.fontSizes.contains(size) ? size : MarkdownPDFExport.defaultFontSize)
    }

    func save() {
        let defaults = UserDefaults.standard
        defaults.set(bodyFont, forKey: Key.bodyFont)
        defaults.set(codeFont, forKey: Key.codeFont)
        defaults.set(fontSize, forKey: Key.fontSize)
    }
}

/// Markdown → PDF：后台不显示的 WKWebView 载入与预览同样的页面（浅色），按纸张分页打印成 PDF，
/// 再用 PDFKit 加上书签（按标题层级）和页码
final class MarkdownPDFExporter: NSObject, WKNavigationDelegate {
    /// 页边距（pt，约 18 mm）
    private static let margin: CGFloat = 51
    /// 正在进行的导出（导出期间自己持有自己）
    private static var running: Set<MarkdownPDFExporter> = []

    private let text: String
    private let documentURL: URL?
    private let title: String
    private let destination: URL
    private let options: MarkdownPDFOptions
    private let completion: (Error?) -> Void

    private let printInfo: NSPrintInfo
    private var window: NSWindow!
    private var webView: WKWebView!
    private let schemeHandler = PreviewSchemeHandler()
    private var html = ""
    private var headings: [(level: Int, text: String)] = []
    private var temporaryURL: URL?
    private var finished = false

    /// 导出 text 到 destination；documentURL 用于解析相对路径的图片。完成后在主线程回调
    static func export(text: String, documentURL: URL?, title: String, to destination: URL,
                       options: MarkdownPDFOptions, completion: @escaping (Error?) -> Void) {
        let exporter = MarkdownPDFExporter(text: text, documentURL: documentURL, title: title, destination: destination,
                                           options: options, completion: completion)
        running.insert(exporter)
        exporter.start()
    }

    private init(text: String, documentURL: URL?, title: String, destination: URL, options: MarkdownPDFOptions,
                 completion: @escaping (Error?) -> Void) {
        self.text = text
        self.documentURL = documentURL
        self.title = title
        self.destination = destination
        self.options = options
        self.completion = completion
        // 纸张跟随“页面设置…”，边距固定
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        info.topMargin = Self.margin
        info.bottomMargin = Self.margin
        info.leftMargin = Self.margin
        info.rightMargin = Self.margin
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        printInfo = info
        super.init()
    }

    private var contentSize: NSSize {
        NSSize(width: max(printInfo.paperSize.width - printInfo.leftMargin - printInfo.rightMargin, 200),
               height: max(printInfo.paperSize.height - printInfo.topMargin - printInfo.bottomMargin, 200))
    }

    // MARK: 页面

    private func start() {
        let settings = EditorSettings.shared
        let themeCSS = Self.lightThemeCSS(settings: settings)
        let printCSS = MarkdownPDFExport.printCSS(bodyFont: options.bodyFont, codeFont: options.codeFont ?? settings.fontFamily,
                                                  fontSize: options.fontSize, contentHeight: Double(contentSize.height))
        let remoteImages = settings.markdownLoadsRemoteImages
        let usesTreeSitter = UserDefaults.standard.bool(forKey: EditorSettings.Key.usesTreeSitter)
        let text = text
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let renderer = MarkdownHTMLRenderer { code, language in
                CodeBlockHighlighting.tokens(code: code, language: language, usesTreeSitter: usesTreeSitter)
            }
            var content = renderer.render(text)
            content.isFlat = true
            let html = MarkdownPDFExport.html(body: content.bodyHTML, themeCSS: themeCSS, printCSS: printCSS,
                                              allowsRemoteImages: remoteImages)
            DispatchQueue.main.async { self?.load(html) }
        }
    }

    /// 浅色配色：浅色主题照用；跟随系统的主题用浅色那套；深色主题换成“浅色主题”设置里的主题（仍是深色时用 Paper）
    private static func lightThemeCSS(settings: EditorSettings) -> String {
        var theme = settings.theme
        if theme.appearance == .darkAqua {
            theme = Theme.named(settings.lightThemeName).flatMap { $0.appearance == .darkAqua ? nil : $0 } ?? .paper
        }
        let colors = theme.file(named: theme.title, forDark: false).colors
        return MarkdownPreviewPage.themeCSS(light: colors, dark: nil, codeFont: MarkdownPDFExport.defaultCodeFonts, fontSize: 14)
    }

    private func load(_ html: String) {
        self.html = html
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(schemeHandler, forURLScheme: MarkdownPreviewPage.scheme)
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        if #available(macOS 13.3, *) { configuration.preferences.shouldPrintBackgrounds = true }
        let frame = NSRect(origin: .zero, size: contentSize)
        webView = WKWebView(frame: frame, configuration: configuration)
        webView.navigationDelegate = self
        // 打印要求视图在窗口里；窗口放在屏幕外，不显示
        window = NSWindow(contentRect: frame.offsetBy(dx: -20000, dy: -20000), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = webView
        schemeHandler.page = { [weak self] in self?.html ?? "" }

        var components = URLComponents()
        components.scheme = MarkdownPreviewPage.scheme
        components.host = "local"
        let directory = documentURL?.deletingLastPathComponent().path ?? "/untitled"
        components.path = (directory.hasSuffix("/") ? directory : directory + "/") + MarkdownPreviewPage.pageName
        guard let url = components.url else { return finish(CocoaError(.fileWriteUnknown)) }
        webView.load(URLRequest(url: url))
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(navigationAction.request.url?.scheme == MarkdownPreviewPage.scheme ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // 等图片载完（最多 15 秒），取出标题，再打印
        var waited = false
        let proceed = { [weak self] in
            guard let self, !waited else { return }
            waited = true
            self.collectHeadings()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: proceed)
        webView.callAsyncJavaScript(MarkdownPDFExport.waitForImagesScript, arguments: [:], in: nil, in: .defaultClient) { _ in proceed() }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finish(error) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { finish(CocoaError(.fileWriteUnknown)) }

    private func collectHeadings() {
        webView.callAsyncJavaScript(MarkdownPDFExport.headingsScript, arguments: [:], in: nil, in: .defaultClient) { [weak self] result in
            guard let self else { return }
            let items = ((try? result.get()) as? [[Any]]) ?? []
            self.headings = items.compactMap { item in
                guard item.count == 2, let text = item[1] as? String else { return nil }
                let level = (item[0] as? Int) ?? (item[0] as? NSNumber)?.intValue ?? 1
                return (level, text.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            self.printToFile()
        }
    }

    // MARK: 打印

    private func printToFile() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("FlaxEditor-\(UUID().uuidString).pdf")
        temporaryURL = url
        let info = printInfo
        info.jobDisposition = .save
        info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = url
        let operation = webView.printOperation(with: info)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        operation.jobTitle = title
        operation.view?.frame = webView.bounds
        operation.runModal(for: window, delegate: self, didRun: #selector(printOperationDidRun(_:success:contextInfo:)), contextInfo: nil)
    }

    @objc private func printOperationDidRun(_ operation: NSPrintOperation, success: Bool, contextInfo: UnsafeMutableRawPointer?) {
        guard success, let url = temporaryURL, let document = PDFDocument(url: url) else {
            return finish(CocoaError(.fileWriteUnknown))
        }
        let delegate = NumberedPageDelegate()
        document.delegate = delegate
        // 设了 delegate 之后再取页，页面才是 NumberedPDFPage
        _ = (0..<document.pageCount).compactMap { document.page(at: $0) }
        addOutline(to: document)
        var attributes = document.documentAttributes ?? [:]
        attributes[PDFDocumentAttribute.titleAttribute] = title
        attributes[PDFDocumentAttribute.creatorAttribute] = "FlaxEditor"
        document.documentAttributes = attributes
        let ok = document.write(to: destination)
        withExtendedLifetime(delegate) {}
        finish(ok ? nil : CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: destination.path]))
    }

    /// 按标题加书签：在各页文字里按顺序找标题，指向标题所在位置
    private func addOutline(to document: PDFDocument) {
        guard !headings.isEmpty else { return }
        let pages = (0..<document.pageCount).map { document.page(at: $0)?.string ?? "" }
        let found = MarkdownPDFExport.locateHeadings(headings.map(\.text), inPages: pages)
        let parents = MarkdownPDFExport.outlineParents(levels: headings.map(\.level))
        let root = PDFOutline()
        var items: [PDFOutline?] = []
        var lastPage = 0
        for (index, heading) in headings.enumerated() {
            guard !heading.text.isEmpty else {
                items.append(nil)
                continue
            }
            let item = PDFOutline()
            item.label = heading.text
            let pageIndex = found[index]?.page ?? lastPage
            lastPage = pageIndex
            if let page = document.page(at: pageIndex) {
                var point = NSPoint(x: 0, y: page.bounds(for: .mediaBox).maxY)
                if let range = found[index]?.range, let selection = page.selection(for: range) {
                    let bounds = selection.bounds(for: page)
                    point = NSPoint(x: 0, y: min(bounds.maxY + 12, page.bounds(for: .mediaBox).maxY))
                }
                item.destination = PDFDestination(page: page, at: point)
            }
            let parent = parents[index].flatMap { items[$0] } ?? root
            parent.insertChild(item, at: parent.numberOfChildren)
            items.append(item)
        }
        document.outlineRoot = root
    }

    private func finish(_ error: Error?) {
        guard !finished else { return }
        finished = true
        if let url = temporaryURL { try? FileManager.default.removeItem(at: url) }
        webView?.navigationDelegate = nil
        window?.contentView = nil
        window?.close()
        completion(error)
        Self.running.remove(self)
    }
}

/// 让 PDFDocument 用带页码的页面类
private final class NumberedPageDelegate: NSObject, PDFDocumentDelegate {
    func classForPage() -> AnyClass { NumberedPDFPage.self }
}

/// 每页底部居中画“页码 / 总页数”（写出文件时也会画进去）
private final class NumberedPDFPage: PDFPage {
    override func draw(with box: PDFDisplayBox, to context: CGContext) {
        super.draw(with: box, to: context)
        guard let document else { return }
        let label = "\(document.index(for: self) + 1) / \(document.pageCount)" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 8.5, weight: .regular),
            .foregroundColor: NSColor(white: 0.5, alpha: 1),
        ]
        let size = label.size(withAttributes: attributes)
        let bounds = self.bounds(for: box)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        label.draw(at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.minY + 24), withAttributes: attributes)
        NSGraphicsContext.restoreGraphicsState()
    }
}
