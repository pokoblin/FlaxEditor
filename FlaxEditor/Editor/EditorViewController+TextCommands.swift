import AppKit
import EditorCore

/// 「文本」菜单：批量行操作、大小写转换。计算交给 EditorCore 的纯函数，这里只负责应用结果（一步撤销）。
extension EditorViewController {
    private enum SortDefaults {
        static let ignoresCase = "sortIgnoresCase"
        static let numeric = "sortNumeric"
    }

    private var text: String { textView.string }
    /// 多光标时是全部光标，否则是原生选区
    private var selections: [NSRange] { textView.cursorSelections.map(\.range) }

    private var sortOptions: LineSortOptions {
        let defaults = UserDefaults.standard
        defaults.register(defaults: [SortDefaults.ignoresCase: false, SortDefaults.numeric: true])
        return LineSortOptions(ignoresCase: defaults.bool(forKey: SortDefaults.ignoresCase),
                               numeric: defaults.bool(forKey: SortDefaults.numeric))
    }

    /// 应用编辑结果；没有变化时提示音
    func apply(_ result: EditingResult?, actionName: String) {
        guard let result, textView.isEditable else { NSSound.beep(); return }
        textView.replace(ranges: result.replacements.map(\.range),
                         with: result.replacements.map(\.string),
                         selectedRanges: result.selectedRanges,
                         actionName: actionName)
        if let first = result.selectedRanges.first { textView.scrollRangeToVisible(first) }
    }

    // MARK: 排序

    @objc func sortLinesAscending(_ sender: Any?) {
        apply(LineProcessing.sortLines(text, selectedRanges: selections, options: sortOptions), actionName: "升序排序")
    }

    @objc func sortLinesDescending(_ sender: Any?) {
        var options = sortOptions
        options.descending = true
        apply(LineProcessing.sortLines(text, selectedRanges: selections, options: options), actionName: "降序排序")
    }

    @objc func toggleSortIgnoresCase(_ sender: Any?) {
        UserDefaults.standard.set(!sortOptions.ignoresCase, forKey: SortDefaults.ignoresCase)
    }

    @objc func toggleSortNumeric(_ sender: Any?) {
        UserDefaults.standard.set(!sortOptions.numeric, forKey: SortDefaults.numeric)
    }

    @objc func sortLinesByPattern(_ sender: Any?) {
        guard let window = view.window else { return }
        let lines = LineProcessing.targetLines(text, selectedRanges: selections)
        let sheet = PatternSortSheetController(lines: lines) { [weak self] pattern in
            guard let self else { return }
            self.apply(LineProcessing.sortLines(self.text, selectedRanges: self.selections, pattern: pattern), actionName: "按模式排序")
        }
        sheet.beginSheet(for: window)
    }

    // MARK: 去重 / 顺序

    @objc func removeDuplicateLines(_ sender: Any?) {
        apply(LineProcessing.removeDuplicateLines(text, selectedRanges: selections), actionName: "删除重复行")
    }

    @objc func removeAdjacentDuplicateLines(_ sender: Any?) {
        apply(LineProcessing.removeDuplicateLines(text, selectedRanges: selections, adjacentOnly: true), actionName: "删除相邻重复行")
    }

    @objc func reverseLines(_ sender: Any?) {
        apply(LineProcessing.reverseLines(text, selectedRanges: selections), actionName: "反转行序")
    }

    @objc func shuffleLines(_ sender: Any?) {
        apply(LineProcessing.shuffleLines(text, selectedRanges: selections), actionName: "打乱行序")
    }

    // MARK: 行编辑

    @objc func moveLinesUp(_ sender: Any?) {
        apply(LineProcessing.moveLinesUp(text, selectedRanges: selections), actionName: "上移行")
    }

    @objc func moveLinesDown(_ sender: Any?) {
        apply(LineProcessing.moveLinesDown(text, selectedRanges: selections), actionName: "下移行")
    }

    @objc func duplicateLines(_ sender: Any?) {
        apply(LineProcessing.duplicateLines(text, selectedRanges: selections), actionName: "复制行")
    }

    @objc func deleteLines(_ sender: Any?) {
        apply(LineProcessing.deleteLines(text, selectedRanges: selections), actionName: "删除行")
    }

    @objc func joinLines(_ sender: Any?) {
        apply(LineProcessing.joinLines(text, selectedRanges: selections), actionName: "合并行")
    }

    // MARK: 清理 / 过滤

    @objc func trimTrailingWhitespace(_ sender: Any?) {
        apply(LineProcessing.trimTrailingWhitespace(text, selectedRanges: selections), actionName: "删除行尾空白")
    }

    @objc func removeBlankLines(_ sender: Any?) {
        apply(LineProcessing.removeBlankLines(text, selectedRanges: selections), actionName: "删除空行")
    }

    @objc func filterLines(_ sender: Any?) {
        guard let window = view.window else { return }
        let sheet = FilterLinesSheetController(
            preview: { [weak self] regex in
                guard let self else { return (0, 0) }
                return LineProcessing.filterPreview(self.text, selectedRanges: self.selections, regex: regex)
            },
            completion: { [weak self] regex, keep in
                guard let self else { return }
                self.apply(LineProcessing.filterLines(self.text, selectedRanges: self.selections, regex: regex, keepMatches: keep),
                           actionName: "过滤行")
            }
        )
        sheet.beginSheet(for: window)
    }

    // MARK: 注释 / 缩进

    @objc func toggleComment(_ sender: Any?) {
        let syntax = document.syntax
        apply(CodeEditing.toggleComment(text, selectedRanges: selections,
                                        lineComment: syntax?.lineComment,
                                        blockComment: syntax?.blockComment.map { ($0.begin, $0.end) }),
              actionName: "切换注释")
    }

    @objc func indentLines(_ sender: Any?) {
        apply(CodeEditing.indent(text, selectedRanges: selections, unit: indentUnit), actionName: "增加缩进")
    }

    @objc func outdentLines(_ sender: Any?) {
        apply(CodeEditing.outdent(text, selectedRanges: selections, tabWidth: EditorSettings.shared.tabWidth), actionName: "减少缩进")
    }

    /// 缩进单位：文中以制表符缩进的行多于以空格缩进的行时用制表符，否则用 tabWidth 个空格
    var indentUnit: String {
        if let cache = indentUnitCache, Date().timeIntervalSince(cache.date) < 2 { return cache.unit }
        let unit = computeIndentUnit()
        indentUnitCache = (unit, Date())
        return unit
    }

    private func computeIndentUnit() -> String {
        var tabs = 0, spaces = 0
        (text as NSString).enumerateLines { line, stop in
            if line.hasPrefix("\t") { tabs += 1 } else if line.hasPrefix("  ") { spaces += 1 }
            if tabs + spaces >= 500 { stop.pointee = true }
        }
        return tabs > spaces ? "\t" : String(repeating: " ", count: EditorSettings.shared.tabWidth)
    }

    // MARK: Shell 过滤

    @objc func filterThroughShell(_ sender: Any?) {
        guard let window = view.window, textView.isEditable else { NSSound.beep(); return }
        let string = text as NSString
        let selection = textView.selectedRange()
        let target = selection.length > 0 ? selection : NSRange(location: 0, length: string.length)
        let original = string.substring(with: target)
        let directory = ProjectWindowController.owner(of: document)?.rootURL
            ?? document.fileURL?.deletingLastPathComponent()
        let sheet = ShellFilterSheetController(input: original, scope: selection.length > 0 ? "选区" : "全文",
                                               directory: directory) { [weak self] output in
            guard let self else { return }
            // sheet 期间文本不会被改动，这里再核对一次以防万一
            guard (self.text as NSString).length >= NSMaxRange(target),
                  (self.text as NSString).substring(with: target) == original else { NSSound.beep(); return }
            let length = (output as NSString).length
            let newSelection = selection.length > 0
                ? NSRange(location: target.location, length: length)
                : NSRange(location: min(selection.location, length), length: 0)
            self.textView.replace(ranges: [target], with: [output], selectedRanges: [newSelection], actionName: "Shell 过滤")
            self.textView.scrollRangeToVisible(newSelection)
        }
        sheet.beginSheet(for: window)
    }

    // MARK: 大小写

    @objc func convertToUppercase(_ sender: Any?) { changeCase(.upper, "转为大写") }
    @objc func convertToLowercase(_ sender: Any?) { changeCase(.lower, "转为小写") }
    @objc func convertToCapitalized(_ sender: Any?) { changeCase(.capitalized, "首字母大写") }
    @objc func convertToCamelCase(_ sender: Any?) { changeCase(.camel, "转为 camelCase") }
    @objc func convertToSnakeCase(_ sender: Any?) { changeCase(.snake, "转为 snake_case") }
    @objc func convertToKebabCase(_ sender: Any?) { changeCase(.kebab, "转为 kebab-case") }

    private func changeCase(_ textCase: TextCase, _ actionName: String) {
        apply(LineProcessing.changeCase(text, selectedRanges: selections, to: textCase), actionName: actionName)
    }

    // MARK: 校验

    /// 「文本」菜单项的校验；返回 nil 表示不是文本命令
    func validateTextCommand(_ menuItem: NSMenuItem) -> Bool? {
        switch menuItem.action {
        case #selector(toggleSortIgnoresCase(_:)):
            menuItem.state = sortOptions.ignoresCase ? .on : .off
        case #selector(toggleSortNumeric(_:)):
            menuItem.state = sortOptions.numeric ? .on : .off
        case #selector(toggleComment(_:)):
            return textView.isEditable && (document.syntax?.lineComment != nil || document.syntax?.blockComment != nil)
        default:
            return nil
        }
        return true
    }
}
