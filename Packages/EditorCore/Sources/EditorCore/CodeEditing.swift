import Foundation

/// 与语言相关的编辑：切换注释、增减缩进。规则同 LineProcessing：作用于选区覆盖的整行，无选区时为光标所在行。
public enum CodeEditing {

    /// 切换注释。有行注释符时逐行加减（所有非空行都已注释则取消，否则在最小缩进处加上）；
    /// 只有块注释符时包裹选区（无选区时为当前行去掉缩进后的内容），已包裹则去掉。
    public static func toggleComment(_ string: String, selectedRanges: [NSRange],
                                     lineComment: String?, blockComment: (begin: String, end: String)?) -> EditingResult? {
        if let lineComment, !lineComment.isEmpty {
            return toggleLineComment(string, selectedRanges: selectedRanges, token: lineComment)
        }
        if let blockComment, !blockComment.begin.isEmpty, !blockComment.end.isEmpty {
            return toggleBlockComment(string, selectedRanges: selectedRanges, begin: blockComment.begin, end: blockComment.end)
        }
        return nil
    }

    /// 增加缩进：在每行行首插入 unit（选中多行时跳过空行）
    public static func indent(_ string: String, selectedRanges: [NSRange], unit: String) -> EditingResult? {
        guard !unit.isEmpty else { return nil }
        let text = string as NSString
        let lines = targetLines(in: text, for: selectedRanges)
        let skipEmpty = lines.count > 1
        let edits = lines.compactMap { line -> Edit? in
            if skipEmpty, line.length == 0 { return nil }
            return Edit(location: line.location, removeLength: 0, insert: unit)
        }
        return result(edits, selectedRanges: selectedRanges)
    }

    /// 减少缩进：每行行首去掉一个制表符，或最多 tabWidth 个空格
    public static func outdent(_ string: String, selectedRanges: [NSRange], tabWidth: Int) -> EditingResult? {
        let text = string as NSString
        let edits = targetLines(in: text, for: selectedRanges).compactMap { line -> Edit? in
            guard line.length > 0 else { return nil }
            if text.character(at: line.location) == 0x09 {
                return Edit(location: line.location, removeLength: 1, insert: "")
            }
            var count = 0
            while count < max(tabWidth, 1), count < line.length, text.character(at: line.location + count) == 0x20 { count += 1 }
            return count > 0 ? Edit(location: line.location, removeLength: count, insert: "") : nil
        }
        return result(edits, selectedRanges: selectedRanges)
    }

    // MARK: 行注释

    private static func toggleLineComment(_ string: String, selectedRanges: [NSRange], token: String) -> EditingResult? {
        let text = string as NSString
        let tokenLength = (token as NSString).length
        let lines = targetLines(in: text, for: selectedRanges)
        let nonBlank = lines.filter { indentLength(of: $0, in: text) < $0.length }
        let targets = nonBlank.isEmpty ? lines : nonBlank

        let isCommented = !nonBlank.isEmpty && nonBlank.allSatisfy { line in
            let indent = indentLength(of: line, in: text)
            let rest = NSRange(location: line.location + indent, length: line.length - indent)
            return rest.length >= tokenLength && text.substring(with: NSRange(location: rest.location, length: tokenLength)) == token
        }

        let edits: [Edit]
        if isCommented {
            edits = targets.map { line in
                let start = line.location + indentLength(of: line, in: text)
                var length = tokenLength
                if start + length < NSMaxRange(line), text.character(at: start + length) == 0x20 { length += 1 }
                return Edit(location: start, removeLength: length, insert: "")
            }
        } else {
            let column = targets.map { indentLength(of: $0, in: text) }.min() ?? 0
            edits = targets.map { Edit(location: $0.location + min(column, $0.length), removeLength: 0, insert: token + " ") }
        }
        return result(edits, selectedRanges: selectedRanges)
    }

    // MARK: 块注释

    private static func toggleBlockComment(_ string: String, selectedRanges: [NSRange], begin: String, end: String) -> EditingResult? {
        let text = string as NSString
        let ranges = selectedRanges.isEmpty ? [NSRange(location: 0, length: 0)] : selectedRanges
        var edits: [Edit] = []
        var seen = Set<Int>()
        for selection in ranges {
            var range = selection
            if range.length == 0 {
                let line = text.lineRange(for: NSRange(location: min(range.location, text.length), length: 0))
                let contentEnd = LineProcessing.contentsEnd(of: text, at: line.location)
                let content = NSRange(location: line.location, length: contentEnd - line.location)
                let indent = indentLength(of: content, in: text)
                range = NSRange(location: content.location + indent, length: content.length - indent)
            }
            guard seen.insert(range.location).inserted else { continue }
            let selected = text.substring(with: range)
            let leading = selected.prefix { $0 == " " || $0 == "\t" }.utf16.count
            let trailing = String(selected.reversed().prefix { $0 == " " || $0 == "\t" || $0 == "\n" }).utf16.count
            let inner = NSRange(location: range.location + leading, length: max(range.length - leading - trailing, 0))
            let innerText = text.substring(with: inner)
            let beginLength = (begin as NSString).length, endLength = (end as NSString).length
            if innerText.hasPrefix(begin), innerText.hasSuffix(end), inner.length >= beginLength + endLength {
                var removeBegin = beginLength, removeEnd = endLength
                if inner.length > beginLength + endLength + 1,
                   text.character(at: inner.location + beginLength) == 0x20,
                   text.character(at: NSMaxRange(inner) - endLength - 1) == 0x20 {
                    removeBegin += 1
                    removeEnd += 1
                }
                edits.append(Edit(location: inner.location, removeLength: removeBegin, insert: ""))
                edits.append(Edit(location: NSMaxRange(inner) - removeEnd, removeLength: removeEnd, insert: ""))
            } else {
                edits.append(Edit(location: inner.location, removeLength: 0, insert: begin + " "))
                edits.append(Edit(location: NSMaxRange(inner), removeLength: 0, insert: " " + end))
            }
        }
        return result(edits, selectedRanges: selectedRanges)
    }

    // MARK: 工具

    struct Edit {
        var location: Int
        var removeLength: Int
        var insert: String
    }

    /// 选区覆盖的各行内容范围（不含换行）
    static func targetLines(in text: NSString, for selectedRanges: [NSRange]) -> [NSRange] {
        var lines: [NSRange] = []
        for block in LineProcessing.lineBlocks(in: text, for: selectedRanges) {
            var location = block.location
            while true {
                let end = LineProcessing.contentsEnd(of: text, at: location)
                lines.append(NSRange(location: location, length: min(end, NSMaxRange(block)) - location))
                if end >= NSMaxRange(block) { break }
                location = end + 1
            }
        }
        return lines
    }

    private static func indentLength(of line: NSRange, in text: NSString) -> Int {
        var count = 0
        while count < line.length {
            let character = text.character(at: line.location + count)
            guard character == 0x20 || character == 0x09 else { break }
            count += 1
        }
        return count
    }

    /// 把编辑转成 EditingResult，并把选区映射到编辑后的位置
    private static func result(_ edits: [Edit], selectedRanges: [NSRange]) -> EditingResult? {
        let edits = edits.sorted { $0.location < $1.location }
        guard !edits.isEmpty else { return nil }
        let replacements = edits.map { Replacement(range: NSRange(location: $0.location, length: $0.removeLength), string: $0.insert) }
        let selections = selectedRanges.map { range -> NSRange in
            if range.length == 0 {
                let location = map(range.location, through: edits, sticksAfterInsertion: true)
                return NSRange(location: location, length: 0)
            }
            let start = map(range.location, through: edits, sticksAfterInsertion: false)
            let end = map(NSMaxRange(range), through: edits, sticksAfterInsertion: true)
            return NSRange(location: start, length: max(end - start, 0))
        }
        return EditingResult(replacements: replacements, selectedRanges: selections)
    }

    /// 原文位置 → 编辑后位置。正好落在插入点上时，sticksAfterInsertion 决定跟随到插入内容之后还是留在前面。
    private static func map(_ position: Int, through edits: [Edit], sticksAfterInsertion: Bool) -> Int {
        var delta = 0
        for edit in edits {
            let insertLength = (edit.insert as NSString).length
            if position < edit.location { break }
            if edit.removeLength == 0, position == edit.location {
                if sticksAfterInsertion { delta += insertLength }
                break
            }
            if position < edit.location + edit.removeLength {
                // 落在被删除的文字里：移到删除处
                return edit.location + delta + (sticksAfterInsertion ? insertLength : 0)
            }
            delta += insertLength - edit.removeLength
        }
        return position + delta
    }
}
