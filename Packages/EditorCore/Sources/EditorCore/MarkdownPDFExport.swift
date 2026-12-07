import Foundation

/// Markdown 导出 PDF：纸面版式（叠在预览样式之上）和 PDF 书签定位
public enum MarkdownPDFExport {
    /// 正文默认字体（与预览相同）
    public static let defaultBodyFonts = "-apple-system, BlinkMacSystemFont, \"Helvetica Neue\", \"PingFang SC\", \"Hiragino Sans\", sans-serif"
    /// 代码默认字体
    public static let defaultCodeFonts = "ui-monospace, SFMono-Regular, Menlo, monospace"

    /// 可选的正文字号（pt）
    public static let fontSizes: [Double] = [9, 10, 10.5, 11, 12, 13, 14, 16]
    public static let defaultFontSize: Double = 11

    /// 字体族名 → CSS font-family（family 为 nil 时只用后备字体）
    public static func fontFamily(_ family: String?, fallback: String) -> String {
        guard let family, !family.trimmingCharacters(in: .whitespaces).isEmpty else { return fallback }
        let quoted = family.replacingOccurrences(of: "\\", with: "").replacingOccurrences(of: "\"", with: "")
        return "\"\(quoted)\", \(fallback)"
    }

    /// 纸面版式：字体字号、背景照印、分页规则；代码块和表格改为折行。
    /// contentHeight 为一页可排版的高度（pt），图片最高不超过它
    public static func printCSS(bodyFont: String?, codeFont: String?, fontSize: Double, contentHeight: Double) -> String {
        let body = fontFamily(bodyFont, fallback: defaultBodyFonts)
        let code = fontFamily(codeFont, fallback: defaultCodeFonts)
        let size = fontSize == fontSize.rounded() ? String(Int(fontSize)) : String(fontSize)
        let maxImage = max(100, Int(contentHeight.rounded(.down)) - 4)
        return """
        :root { --font-size: \(size)pt; --code-font: \(code); }
        * { -webkit-print-color-adjust: exact; print-color-adjust: exact; }
        html, body { background: var(--bg); }
        body { margin: 0; padding: 0; max-width: none; font-family: \(body); }
        a:hover { text-decoration: none; }
        h1, h2, h3, h4, h5, h6 { break-after: avoid; break-inside: avoid; }
        p { orphans: 2; widows: 2; }
        pre { overflow: visible; break-inside: avoid; }
        pre code { white-space: pre-wrap; overflow-wrap: anywhere; }
        table { display: table; width: auto; max-width: 100%; overflow: visible; }
        th, td { overflow-wrap: break-word; }
        tr, img, blockquote, .markdown-alert, li.task-list-item { break-inside: avoid; }
        img { max-height: \(maxImage)pt; object-fit: contain; }
        """
    }

    /// 导出用的整页 HTML（预览样式 + 主题 + 纸面版式；不加载脚本）
    public static func html(body: String, themeCSS: String, printCSS: String, allowsRemoteImages: Bool) -> String {
        MarkdownPreviewPage.html(body: body, themeCSS: themeCSS + "\n" + printCSS, allowsRemoteImages: allowsRemoteImages)
    }

    /// 取页面里各级标题（级别、文字）的脚本，返回 [[level, text], …]
    public static let headingsScript = """
    return Array.from(document.querySelectorAll('h1, h2, h3, h4, h5, h6'))
      .map((h) => [Number(h.tagName.substring(1)), h.textContent || '']);
    """

    /// 等页面里的图片都载完（或失败）的脚本
    public static let waitForImagesScript = """
    await Promise.all(Array.from(document.images).filter((i) => !i.complete).map((i) => new Promise((resolve) => {
      i.addEventListener('load', resolve, { once: true });
      i.addEventListener('error', resolve, { once: true });
    })));
    return true;
    """

    // MARK: 书签

    /// 书签的层级：每个标题的父标题序号（按级别嵌套，跳级时挂到最近的上级）
    public static func outlineParents(levels: [Int]) -> [Int?] {
        var stack: [Int] = []
        var parents: [Int?] = []
        for (index, level) in levels.enumerated() {
            while let last = stack.last, levels[last] >= level { stack.removeLast() }
            parents.append(stack.last)
            stack.append(index)
        }
        return parents
    }

    /// 按文档顺序在各页文字里找每个标题：返回所在页和页内范围（UTF-16）；找不到为 nil。
    /// 比较时做 NFKC 规范化并忽略空白（PDF 抽出的文字会把“一”写成康熙部首“⼀”、在折行处插入换行）
    public static func locateHeadings(_ headings: [String], inPages pages: [String]) -> [(page: Int, range: NSRange)?] {
        let normalizedPages = pages.map(NormalizedText.init)
        var page = 0
        var offset = 0
        var result: [(page: Int, range: NSRange)?] = []
        for heading in headings {
            let needle = NormalizedText(heading).characters
            guard !needle.isEmpty else {
                result.append(nil)
                continue
            }
            var found: (page: Int, range: NSRange)?
            var searchPage = page
            var searchOffset = offset
            while searchPage < normalizedPages.count, found == nil {
                let text = normalizedPages[searchPage]
                if let start = text.find(needle, from: searchOffset) {
                    let end = start + needle.count
                    found = (searchPage, text.originalRange(start..<end))
                    page = searchPage
                    offset = end
                } else {
                    searchPage += 1
                    searchOffset = 0
                }
            }
            result.append(found)
        }
        return result
    }
}

/// 规范化后的文字（去掉空白、NFKC），记着每个字符在原文里的 UTF-16 范围
private struct NormalizedText {
    var characters: [Character] = []
    var origins: [Range<Int>] = []

    init(_ string: String) {
        var utf16Offset = 0
        for character in string {
            let length = character.utf16.count
            defer { utf16Offset += length }
            if character.isWhitespace { continue }
            for normalized in String(character).precomposedStringWithCompatibilityMapping where !normalized.isWhitespace {
                characters.append(normalized)
                origins.append(utf16Offset..<(utf16Offset + length))
            }
        }
    }

    func find(_ needle: [Character], from start: Int) -> Int? {
        guard needle.count <= characters.count else { return nil }
        var index = start
        while index + needle.count <= characters.count {
            if characters[index] == needle[0], Array(characters[index..<(index + needle.count)]) == needle { return index }
            index += 1
        }
        return nil
    }

    func originalRange(_ range: Range<Int>) -> NSRange {
        let lower = origins[range.lowerBound].lowerBound
        let upper = origins[range.upperBound - 1].upperBound
        return NSRange(location: lower, length: upper - lower)
    }
}
