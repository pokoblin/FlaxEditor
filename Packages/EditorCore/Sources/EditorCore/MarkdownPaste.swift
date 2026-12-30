import Foundation

/// 粘贴列表项、标题、引用到已经写好同类符号的行里时，不重复那个符号
public enum MarkdownPaste {
    private static let headingPattern = try! NSRegularExpression(pattern: "^[ \\t]{0,3}#{1,6}[ \\t]+")
    private static let quotePattern = try! NSRegularExpression(pattern: "^(?:[ \\t]{0,3}>[ \\t]?)+")

    /// 把 pasted 粘贴到 selection 处该做的替换；不需要特别处理时返回 nil（照常粘贴）
    public static func piece(for pasted: String, in string: NSString, at selection: NSRange) -> MultiCursor.Piece? {
        let lineStart = string.lineRange(for: NSRange(location: selection.location, length: 0)).location
        let before = string.substring(with: NSRange(location: lineStart, length: selection.location - lineStart))
        guard !before.isEmpty, !before.allSatisfy(\.isWhitespace) else { return nil }
        var lines = pasted.components(separatedBy: "\n")
        guard let first = lines.first else { return nil }

        let text: String
        var range = selection
        if let heading = match(headingPattern, in: before), heading == before, let marker = match(headingPattern, in: first) {
            lines[0] = String(first.dropFirst(marker.count))
            text = lines.joined(separator: "\n")
        } else if let quote = match(quotePattern, in: before), quote == before, first.contains(">") {
            // 只去掉这一行已有的层数，更深的引用留着
            var rest = Substring(first)
            for _ in 0..<quote.filter({ $0 == ">" }).count {
                let trimmed = rest.drop { $0 == " " || $0 == "\t" }
                guard trimmed.first == ">" else { break }
                rest = trimmed.dropFirst()
                if rest.first == " " || rest.first == "\t" { rest = rest.dropFirst() }
            }
            guard rest.count < first.count else { return nil }
            lines[0] = String(rest)
            text = lines.joined(separator: "\n")
        } else if let item = MarkdownList.item(in: before), item.isEmpty, item.length == (before as NSString).length,
                  let source = MarkdownList.item(in: first) {
            text = list(lines, source: source, onto: item)
            range = NSRange(location: lineStart, length: NSMaxRange(selection) - lineStart)
        } else {
            return nil
        }
        guard !MarkdownList.isInsideFence(string, before: lineStart) else { return nil }
        return MultiCursor.Piece(range: range, string: text, selection: NSRange(location: (text as NSString).length, length: 0))
    }

    /// 粘贴的列表接到已有的空项上：缩进跟着已有的项，有序列表接着已有的序号往下数
    private static func list(_ lines: [String], source: MarkdownList.Item, onto item: MarkdownList.Item) -> String {
        let continuesNumbers = item.number != nil && source.number != nil
        // 只粘一行、或两边都是有序列表时用已有的符号；粘多行时换成粘贴内容的符号，免得列表中途变样
        let marker = lines.count == 1 || continuesNumbers ? item.marker : source.marker
        let task = source.isTask ? taskBox(of: lines[0], item: source) : (item.isTask ? "[ ] " : "")
        var number = item.number ?? 0
        var result = [item.indent + marker + item.spacing + task + (lines[0] as NSString).substring(from: source.length)]
        for line in lines.dropFirst() {
            guard !line.allSatisfy(\.isWhitespace) else { result.append(line); continue }
            var text = line.hasPrefix(source.indent) ? String(line.dropFirst(source.indent.count)) : line
            if continuesNumbers, let sibling = MarkdownList.item(in: text), sibling.indent.isEmpty, sibling.number != nil {
                number += 1
                text = "\(number)\(item.delimiter)" + text.dropFirst(sibling.marker.count)
            }
            result.append(item.indent + text)
        }
        return result.joined(separator: "\n")
    }

    /// 任务项的勾选框（保留是否已勾选）
    private static func taskBox(of line: String, item: MarkdownList.Item) -> String {
        let prefix = (line as NSString).substring(to: item.length)
        return prefix.contains("[ ]") ? "[ ] " : "[x] "
    }

    private static func match(_ pattern: NSRegularExpression, in line: String) -> String? {
        let text = line as NSString
        return pattern.firstMatch(in: line, range: NSRange(location: 0, length: text.length)).map { text.substring(with: $0.range) }
    }
}
