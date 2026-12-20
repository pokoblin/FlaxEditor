import Foundation
import EditorCore

/// 文件夹内搜索的一处命中
nonisolated struct LineMatch {
    /// 行号（0 起）
    let line: Int
    /// 用于展示的行内容片段（已去掉行首空白，过长时截取命中附近）
    let snippet: String
    /// 命中部分在 snippet 中的范围
    let snippetRange: NSRange
    /// 命中在整个文本（换行统一为 LF）中的范围，与编辑器中的位置一致
    let range: NSRange
    /// 命中文本及各捕获组（未参与匹配的组为 nil），用于在不重读文件的情况下预览替换结果
    let groups: [String?]

    /// 用当前替换模板展开这处命中
    func replacement(with template: ReplacementTemplate, regex: NSRegularExpression) -> String {
        // 把各组文本首尾相接，构造一个等价的匹配结果交给模板展开
        var text = ""
        var ranges = groups.map { group -> NSRange in
            guard let group else { return NSRange(location: NSNotFound, length: 0) }
            let range = NSRange(location: (text as NSString).length, length: (group as NSString).length)
            text += group
            return range
        }
        let result = ranges.withUnsafeMutableBufferPointer { buffer in
            NSTextCheckingResult.regularExpressionCheckingResult(ranges: buffer.baseAddress!, count: buffer.count, regularExpression: regex)
        }
        return template.bound(to: regex).expand(result, in: text as NSString)
    }
}

/// 文件夹内搜索的纯逻辑层
nonisolated enum ProjectSearch {
    static let maxFileSize = 5 * 1024 * 1024
    static let maxSnippetLength = 240
    static let maxContextBefore = 16

    /// 读取文本文件；过大或像二进制的文件返回 nil。换行统一为 LF，与 Document 一致。
    static func readText(at url: URL, prefersGB18030: Bool) -> String? {
        guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize,
              size <= maxFileSize,
              let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        if looksBinary(data) { return nil }
        return FileEncoding.detect(data, prefersGB18030: prefersGB18030).0.normalizingLineEndings()
    }

    /// 前 8KB 中出现 NUL 字节视为二进制（UTF-16 带 BOM 的除外）
    static func looksBinary(_ data: Data) -> Bool {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) { return false }
        return data.prefix(8192).contains(0)
    }

    /// 在磁盘文件中替换（文件未在编辑器中打开时使用）：保留原编码、BOM 和主要换行符。
    /// compute 收到换行统一为 LF 的文本，返回要替换的区间。返回替换次数。
    static func replaceInFile(at url: URL, prefersGB18030: Bool,
                              compute: (String) -> [(range: NSRange, string: String)]) throws -> Int {
        // 符号链接写到它指向的文件，不把链接换成普通文件
        let url = url.resolvingSymlinksInPath()
        let data = try Data(contentsOf: url)
        guard data.count <= maxFileSize, !looksBinary(data) else { return 0 }
        let (raw, encoding) = FileEncoding.detect(data, prefersGB18030: prefersGB18030)
        let lineEnding = LineEnding.detect(in: raw) ?? .lf
        let text = raw.normalizingLineEndings()
        let items = compute(text)
        guard !items.isEmpty else { return 0 }
        let output = applyPreservingLineEndings(items, normalized: text, raw: raw, lineEnding: lineEnding)
        guard let encoded = encoding.encode(output) else {
            throw CocoaError(.fileWriteInapplicableStringEncoding, userInfo: [
                NSLocalizedDescriptionKey: String(localized: "Couldn’t save using \(encoding.name)"),
                NSFilePathErrorKey: url.path,
            ])
        }
        // 原子写入会新建文件：把权限（如可执行位）还原回去
        let permissions = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.posixPermissions]
        try encoded.write(to: url, options: .atomic)
        if let permissions {
            try? FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: url.path)
        }
        return items.count
    }

    /// 把在 LF 文本上算出的替换应用到原文：没被替换的地方保留原来的换行符（混用换行的文件不被整体统一）
    static func applyPreservingLineEndings(_ items: [(range: NSRange, string: String)], normalized: String,
                                           raw: String, lineEnding: LineEnding) -> String {
        let rawString = raw as NSString
        guard raw.utf8.contains(0x0D) else {
            return TextSearch.apply(items, to: raw)
        }
        // offsets[i]：LF 文本第 i 个 UTF-16 单元在原文里的位置
        var offsets: [Int] = []
        offsets.reserveCapacity((normalized as NSString).length + 1)
        var j = 0
        let cr: unichar = 13, lf: unichar = 10
        while j < rawString.length {
            offsets.append(j)
            j += rawString.character(at: j) == cr && j + 1 < rawString.length && rawString.character(at: j + 1) == lf ? 2 : 1
        }
        offsets.append(rawString.length)
        let mapped = items.map { item -> (range: NSRange, string: String) in
            let start = offsets[min(item.range.location, offsets.count - 1)]
            let end = offsets[min(NSMaxRange(item.range), offsets.count - 1)]
            return (NSRange(location: start, length: end - start), item.string.converting(to: lineEnding))
        }
        return TextSearch.apply(mapped, to: raw)
    }

    static func matches(in text: String, regex: NSRegularExpression, limit: Int) -> [LineMatch] {
        guard limit > 0 else { return [] }
        let string = text as NSString
        var cachedIndex: LineIndex?
        var result: [LineMatch] = []
        regex.enumerateMatches(in: text, range: NSRange(location: 0, length: string.length)) { match, _, stop in
            guard let match, match.range.length > 0 else { return }
            let range = match.range
            // 有匹配才建行索引
            let lineIndex = cachedIndex ?? LineIndex(string: string)
            cachedIndex = lineIndex
            let line = lineIndex.line(at: range.location)
            let (snippet, snippetRange) = makeSnippet(string, line: lineIndex, lineNumber: line, match: range)
            let groups = (0..<match.numberOfRanges).map { index -> String? in
                let group = match.range(at: index)
                return group.location == NSNotFound ? nil : string.substring(with: group)
            }
            result.append(LineMatch(line: line, snippet: snippet, snippetRange: snippetRange, range: range, groups: groups))
            if result.count >= limit { stop.pointee = true }
        }
        return result
    }

    private static func makeSnippet(_ string: NSString, line index: LineIndex, lineNumber: Int,
                                    match: NSRange) -> (String, NSRange) {
        let lineStart = index.start(ofLine: lineNumber)
        let lineEnd = max(lineStart, lineNumber + 1 < index.count ? index.start(ofLine: lineNumber + 1) - 1 : string.length)

        // 去掉行首空白（不越过命中位置）
        var trimmedStart = lineStart
        while trimmedStart < min(match.location, lineEnd) {
            let char = string.character(at: trimmedStart)
            guard char == 0x20 || char == 0x09 else { break }
            trimmedStart += 1
        }
        // 侧栏较窄：命中前最多保留少量上下文，保证命中处可见
        var start = max(trimmedStart, match.location - maxContextBefore)
        let end = min(lineEnd, max(NSMaxRange(match), start + maxSnippetLength))
        if start < trimmedStart { start = trimmedStart }
        let prefix = start > trimmedStart ? "…" : ""
        let snippet = prefix + string.substring(with: NSRange(location: start, length: end - start))
        let matchEnd = min(NSMaxRange(match), end)
        let snippetRange = NSRange(location: match.location - start + (prefix as NSString).length,
                                   length: max(0, matchEnd - match.location))
        return (snippet, snippetRange)
    }
}
