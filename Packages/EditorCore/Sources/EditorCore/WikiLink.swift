import Foundation

/// [[文件名]] 链接：识别、补全时的查询范围、在一组文件里找到目标。
/// 可以写成 [[文件名#标题]]、[[文件名|显示的文字]]，也可以带文件夹 [[文件夹/文件名]]
public struct WikiLink: Equatable, Sendable {
    /// 连同方括号
    public let range: NSRange
    /// 文件名或相对路径；空串表示本文档（[[#标题]]）
    public let target: String
    public let heading: String?
    /// 预览里显示的文字
    public let title: String

    static let pattern = try! NSRegularExpression(pattern: #"\[\[([^\[\]\n|#]*)(?:#([^\[\]\n|]+))?(?:\|([^\[\]\n]+))?\]\]"#)
    public static let markdownExtensions: Set<String> = ["md", "markdown", "mdown", "mkd", "mkdn"]

    init?(_ match: NSTextCheckingResult, in text: NSString, offset: Int = 0) {
        func group(_ index: Int) -> String? {
            let range = match.range(at: index)
            return range.location == NSNotFound ? nil : text.substring(with: range).trimmingCharacters(in: .whitespaces)
        }
        let target = group(1) ?? "", heading = group(2)
        guard !target.isEmpty || heading?.isEmpty == false else { return nil }
        range = NSRange(location: match.range.location + offset, length: match.range.length)
        self.target = target
        self.heading = heading
        title = group(3) ?? (heading.map { target.isEmpty ? $0 : "\(target) › \($0)" } ?? target)
    }

    /// location 处的链接（行内代码和代码块里的不算）
    public static func link(in string: NSString, at location: Int) -> WikiLink? {
        guard location <= string.length else { return nil }
        let line = string.lineRange(for: NSRange(location: location, length: 0))
        let text = string.substring(with: line)
        guard text.contains("[[") else { return nil }
        let content = text as NSString
        for match in pattern.matches(in: text, range: NSRange(location: 0, length: content.length)) {
            guard let link = WikiLink(match, in: content, offset: line.location),
                  link.range.location <= location, location < NSMaxRange(link.range) else { continue }
            let isCode = isInsideCode(content, at: match.range.location) || MarkdownList.isInsideFence(string, before: line.location)
            return isCode ? nil : link
        }
        return nil
    }

    /// 光标在还没写完的 [[ 后面时，已输入部分的范围
    public static func completionRange(in string: NSString, at location: Int) -> NSRange? {
        let lineStart = string.lineRange(for: NSRange(location: location, length: 0)).location
        let before = string.substring(with: NSRange(location: lineStart, length: location - lineStart)) as NSString
        let open = before.range(of: "[[", options: .backwards)
        guard open.location != NSNotFound else { return nil }
        let start = NSMaxRange(open)
        let typed = before.substring(from: start)
        guard typed.rangeOfCharacter(from: CharacterSet(charactersIn: "[]|#")) == nil,
              !isInsideCode(before, at: open.location), !MarkdownList.isInsideFence(string, before: lineStart) else { return nil }
        return NSRange(location: lineStart + start, length: location - lineStart - start)
    }

    /// 前面有奇数个反引号就是在行内代码里
    private static func isInsideCode(_ line: NSString, at location: Int) -> Bool {
        line.substring(to: location).filter { $0 == "`" }.count % 2 == 1
    }

    // MARK: 文件

    /// target 指的是 files（相对项目根的路径）里的哪一个。不分大小写；扩展名可以省略，省略时 Markdown 文件优先。
    /// 同名的先选与 source 同一文件夹的，再选路径最短的
    public static func resolve(_ target: String, from source: String?, files: [String]) -> String? {
        let wanted = normalized(target)
        guard !wanted.isEmpty else { return nil }
        let folder = source.map { ($0 as NSString).deletingLastPathComponent } ?? ""
        func rank(_ file: String) -> (Int, Int, Int)? {
            let path = normalized(file), bare = normalized((file as NSString).deletingPathExtension)
            let isMarkdown = markdownExtensions.contains((file as NSString).pathExtension.lowercased())
            let kind: Int
            if path == wanted || path.hasSuffix("/" + wanted) { kind = 0 }
            else if bare == wanted || bare.hasSuffix("/" + wanted) { kind = isMarkdown ? 1 : 2 }
            else { return nil }
            // 从项目根写起的完整路径最准
            let place = wanted.contains("/") && (path == wanted || bare == wanted) ? 0 : (file as NSString).deletingLastPathComponent == folder ? 1 : 2
            return (kind, place, file.count)
        }
        return files.compactMap { file in rank(file).map { (file, $0) } }
            .min { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0 < $1.0 }?.0
    }

    /// 补全时写进方括号的名字：Markdown 文件省去扩展名；有同名文件时带上文件夹
    public static func name(for file: String, among files: [String]) -> String {
        let isMarkdown = markdownExtensions.contains((file as NSString).pathExtension.lowercased())
        let path = isMarkdown ? (file as NSString).deletingPathExtension : file
        let name = (path as NSString).lastPathComponent
        let wanted = normalized(name)
        let same = files.filter { other in
            let last = (other as NSString).lastPathComponent
            return normalized(last) == wanted || normalized((last as NSString).deletingPathExtension) == wanted
        }
        return same.count > 1 ? path : name
    }

    private static func normalized(_ path: String) -> String {
        // 文件系统给的名字可能是分解形式的 Unicode
        path.precomposedStringWithCanonicalMapping.lowercased()
    }

    // MARK: 预览

    /// 预览里链接用的协议
    public static let scheme = "flaxwiki"

    var url: String {
        var components = URLComponents()
        components.scheme = Self.scheme
        components.host = "open"
        components.queryItems = [URLQueryItem(name: "target", value: target)] + (heading.map { [URLQueryItem(name: "heading", value: $0)] } ?? [])
        return components.string ?? ""
    }

    /// 预览里点的链接 → 目标和标题
    public static func parse(_ url: URL) -> (target: String, heading: String?)? {
        guard url.scheme == scheme, let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let target = items.first(where: { $0.name == "target" })?.value else { return nil }
        return (target, items.first { $0.name == "heading" }?.value)
    }
}

extension WikiLink {
    private static let headingPattern = try! NSRegularExpression(pattern: #"^ {0,3}#{1,6}[ \t]+(.+?)[ \t]*#*[ \t]*$"#, options: [.anchorsMatchLines])

    /// 标题 name（不分大小写）所在的位置
    public static func headingRange(named name: String, in text: NSString) -> NSRange? {
        let wanted = normalized(name.trimmingCharacters(in: .whitespaces))
        for match in headingPattern.matches(in: text as String, range: NSRange(location: 0, length: text.length)) {
            let range = match.range(at: 1)
            if normalized(text.substring(with: range)) == wanted, !MarkdownList.isInsideFence(text, before: match.range.location) { return range }
        }
        return nil
    }

    /// 去掉只在编辑器预览里有用的链接地址（导出 PDF、快速查看）
    public static func removingLinks(fromHTML html: String) -> String {
        guard html.contains(" href=\"\(scheme):") else { return html }
        return html.replacingOccurrences(of: " href=\"\(scheme):[^\"]*\"", with: "", options: .regularExpression)
    }

    /// 补全的候选：Markdown 和纯文本文件，按匹配程度排；没输入时按名称。name 写进方括号，folder 作说明
    public static func completions(query: String, files: [String], from source: String?, limit: Int = 50) -> [CompletionMatch] {
        let notes = files.filter { file in
            let ext = (file as NSString).pathExtension.lowercased()
            return file != source && (markdownExtensions.contains(ext) || ext == "txt")
        }
        let scored: [(file: String, score: Int)] = notes.compactMap { file in
            FuzzyMatch.score(query: query, path: markdownExtensions.contains((file as NSString).pathExtension.lowercased())
                ? (file as NSString).deletingPathExtension : file).map { (file, $0.score) }
        }
        let best = scored.sorted {
            $0.score != $1.score ? $0.score > $1.score
                : ($0.file as NSString).lastPathComponent.localizedStandardCompare(($1.file as NSString).lastPathComponent) == .orderedAscending
        }.prefix(limit)
        return best.map { file, score in
            let text = name(for: file, among: files)
            let folder = (file as NSString).deletingLastPathComponent
            let detail = folder.isEmpty || text.contains("/") ? nil : folder
            return CompletionMatch(candidate: CompletionCandidate(text: text, kind: .otherDocument, detail: detail), score: score,
                                   matchedIndices: FuzzyMatch.score(query: query, path: text)?.indices ?? [])
        }
    }
}
