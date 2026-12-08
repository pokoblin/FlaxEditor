import Foundation

/// GFM 表格对齐：按列宽补空格（中日韩等全角字符算两格），分隔行按对齐方式写成 --- / :--- / :---: / ---:
public enum MarkdownTable {
    enum Alignment { case none, left, center, right }

    /// 文本中所有表格的范围（整行，含末尾换行之前的内容），升序
    public static func tables(in text: NSString) -> [NSRange] {
        var lines: [NSRange] = []
        text.enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: [.byLines, .substringNotRequired]) { _, range, _, _ in
            lines.append(range)
        }
        var result: [NSRange] = []
        var fence: Character?
        var index = 0
        while index < lines.count {
            let line = text.substring(with: lines[index])
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let first = trimmed.first, (first == "`" || first == "~"), trimmed.hasPrefix(String(repeating: first, count: 3)) {
                fence = fence == nil ? first : (fence == first ? nil : fence)
                index += 1
                continue
            }
            if fence == nil, line.contains("|"), index + 1 < lines.count,
               isDelimiterRow(text.substring(with: lines[index + 1])) {
                var end = index + 1
                while end + 1 < lines.count {
                    let next = text.substring(with: lines[end + 1])
                    guard next.contains("|"), !next.trimmingCharacters(in: .whitespaces).isEmpty else { break }
                    end += 1
                }
                result.append(NSRange(location: lines[index].location, length: NSMaxRange(lines[end]) - lines[index].location))
                index = end + 1
                continue
            }
            index += 1
        }
        return result
    }

    /// location 所在的表格
    public static func table(in text: NSString, at location: Int) -> NSRange? {
        tables(in: text).first { $0.location <= location && location <= NSMaxRange($0) }
    }

    static func isDelimiterRow(_ line: String) -> Bool {
        let cells = splitCells(line)
        guard !cells.isEmpty else { return false }
        return cells.allSatisfy { cell in
            let c = cell.trimmingCharacters(in: .whitespaces)
            var body = Substring(c)
            if body.hasPrefix(":") { body = body.dropFirst() }
            if body.hasSuffix(":") { body = body.dropLast() }
            return !body.isEmpty && body.allSatisfy { $0 == "-" }
        } && line.contains("-")
    }

    /// 拆单元格：去掉首尾的 |，按未转义、不在 `代码` 里的 | 切开，去掉两端空白
    static func splitCells(_ line: String) -> [String] {
        var content = Substring(line.trimmingCharacters(in: .whitespaces))
        if content.hasPrefix("|") { content = content.dropFirst() }
        if content.hasSuffix("|"), !content.hasSuffix("\\|") { content = content.dropLast() }
        var cells: [String] = []
        var current = ""
        var inCode = false
        var escaped = false
        for character in content {
            if escaped { current.append(character); escaped = false; continue }
            switch character {
            case "\\": current.append(character); escaped = true
            case "`": current.append(character); inCode.toggle()
            case "|" where !inCode:
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            default: current.append(character)
            }
        }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    /// 显示宽度：东亚宽字符和 emoji 两格，组合符号零格
    public static func displayWidth(_ string: String) -> Int {
        var width = 0
        for scalar in string.unicodeScalars {
            let value = scalar.value
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .enclosingMark, .format: continue
            default: break
            }
            if (0x1100...0x115F).contains(value) || (0x2E80...0xA4CF).contains(value) || (0xAC00...0xD7A3).contains(value)
                || (0xF900...0xFAFF).contains(value) || (0xFE30...0xFE4F).contains(value) || (0xFF00...0xFF60).contains(value)
                || (0xFFE0...0xFFE6).contains(value) || (0x1F300...0x1FAFF).contains(value) || (0x20000...0x3FFFD).contains(value) {
                width += 2
            } else {
                width += 1
            }
        }
        return width
    }

    /// 对齐一个表格（多行文本，不含末尾换行）。保留首行的缩进
    public static func format(_ table: String) -> String {
        let lines = table.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard lines.count >= 2, isDelimiterRow(lines[1]) else { return table }
        let indent = String(lines[0].prefix { $0 == " " || $0 == "\t" })
        let header = splitCells(lines[0])
        let alignments: [Alignment] = splitCells(lines[1]).map { cell in
            let left = cell.hasPrefix(":"), right = cell.hasSuffix(":")
            return left && right ? .center : left ? .left : right ? .right : .none
        }
        let body = lines.dropFirst(2).map(splitCells)
        let columns = max(header.count, alignments.count, body.map(\.count).max() ?? 0)
        func padded(_ row: [String]) -> [String] { row + Array(repeating: "", count: max(0, columns - row.count)) }
        let rows = [padded(header)] + body.map(padded)
        let aligns = alignments + Array(repeating: .none, count: max(0, columns - alignments.count))
        var widths = Array(repeating: 3, count: columns)
        for row in rows {
            for (column, cell) in row.enumerated() { widths[column] = max(widths[column], displayWidth(cell)) }
        }

        func line(_ cells: [String]) -> String {
            indent + "| " + cells.joined(separator: " | ") + " |"
        }
        func pad(_ cell: String, _ column: Int) -> String {
            let space = widths[column] - displayWidth(cell)
            switch aligns[column] {
            case .right: return String(repeating: " ", count: space) + cell
            case .center:
                let left = space / 2
                return String(repeating: " ", count: left) + cell + String(repeating: " ", count: space - left)
            default: return cell + String(repeating: " ", count: space)
            }
        }
        let delimiter = (0..<columns).map { column -> String in
            let width = widths[column]
            switch aligns[column] {
            case .none: return String(repeating: "-", count: width)
            case .left: return ":" + String(repeating: "-", count: width - 1)
            case .right: return String(repeating: "-", count: width - 1) + ":"
            case .center: return ":" + String(repeating: "-", count: width - 2) + ":"
            }
        }
        var output = [line(rows[0].enumerated().map { pad($1, $0) }), line(delimiter)]
        for row in rows.dropFirst() {
            output.append(line(row.enumerated().map { pad($1, $0) }))
        }
        return output.joined(separator: "\n")
    }
}
