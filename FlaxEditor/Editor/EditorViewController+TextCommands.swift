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
        guard textView.replace(ranges: result.replacements.map(\.range),
                               with: result.replacements.map(\.string),
                               actionName: actionName) else { return }
        // 经 setCursorSelections 设选区：多个光标保持为多光标（直接设 selectedRanges 会把空选区合并成一个）
        if !result.selectedRanges.isEmpty {
            textView.setCursorSelections(result.selectedRanges.map { TextSelection(range: $0) }, scroll: false)
        }
        if let first = result.selectedRanges.first { textView.scrollRangeToVisible(first) }
    }

    // MARK: 排序

    @objc func sortLinesAscending(_ sender: Any?) {
        apply(LineProcessing.sortLines(text, selectedRanges: selections, options: sortOptions), actionName: String(localized: "Sort Ascending"))
    }

    @objc func sortLinesDescending(_ sender: Any?) {
        var options = sortOptions
        options.descending = true
        apply(LineProcessing.sortLines(text, selectedRanges: selections, options: options), actionName: String(localized: "Sort Descending"))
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
            self.apply(LineProcessing.sortLines(self.text, selectedRanges: self.selections, pattern: pattern), actionName: String(localized: "Sort by Pattern"))
        }
        sheet.beginSheet(for: window)
    }

    // MARK: 去重 / 顺序

    @objc func removeDuplicateLines(_ sender: Any?) {
        apply(LineProcessing.removeDuplicateLines(text, selectedRanges: selections), actionName: String(localized: "Delete Duplicate Lines"))
    }

    @objc func removeAdjacentDuplicateLines(_ sender: Any?) {
        apply(LineProcessing.removeDuplicateLines(text, selectedRanges: selections, adjacentOnly: true), actionName: String(localized: "Delete Adjacent Duplicate Lines"))
    }

    @objc func reverseLines(_ sender: Any?) {
        apply(LineProcessing.reverseLines(text, selectedRanges: selections), actionName: String(localized: "Reverse Lines"))
    }

    @objc func shuffleLines(_ sender: Any?) {
        apply(LineProcessing.shuffleLines(text, selectedRanges: selections), actionName: String(localized: "Shuffle Lines"))
    }

    // MARK: 行编辑

    @objc func moveLinesUp(_ sender: Any?) {
        apply(LineProcessing.moveLinesUp(text, selectedRanges: selections), actionName: String(localized: "Move Lines Up"))
    }

    @objc func moveLinesDown(_ sender: Any?) {
        apply(LineProcessing.moveLinesDown(text, selectedRanges: selections), actionName: String(localized: "Move Lines Down"))
    }

    @objc func duplicateLines(_ sender: Any?) {
        apply(LineProcessing.duplicateLines(text, selectedRanges: selections), actionName: String(localized: "Duplicate Lines"))
    }

    @objc func deleteLines(_ sender: Any?) {
        apply(LineProcessing.deleteLines(text, selectedRanges: selections), actionName: String(localized: "Delete Lines"))
    }

    @objc func joinLines(_ sender: Any?) {
        apply(LineProcessing.joinLines(text, selectedRanges: selections), actionName: String(localized: "Join Lines"))
    }

    /// ⌃Q：按设置里的宽度重排段落；代码文件里只排注释
    @objc func reflowParagraph(_ sender: Any?) {
        let syntax = document.syntax
        let prose = syntax == nil || ["Markdown", "LaTeX"].contains(syntax?.name ?? "")
        let options = Reflow.Options(width: EditorSettings.shared.reflowWidth, tabWidth: EditorSettings.shared.tabWidth,
                                     lineComment: syntax?.lineComment, hasBlockComment: syntax?.blockComment != nil,
                                     markdown: syntax?.name == "Markdown", commentsOnly: !prose)
        apply(Reflow.reflow(text, selectedRanges: selections, options: options), actionName: String(localized: "Reflow Paragraph"))
    }

    // MARK: 清理 / 过滤

    @objc func trimTrailingWhitespace(_ sender: Any?) {
        apply(LineProcessing.trimTrailingWhitespace(text, selectedRanges: selections), actionName: String(localized: "Trim Trailing Whitespace"))
    }

    @objc func removeBlankLines(_ sender: Any?) {
        apply(LineProcessing.removeBlankLines(text, selectedRanges: selections), actionName: String(localized: "Delete Blank Lines"))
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
                           actionName: String(localized: "Filter Lines"))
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
              actionName: String(localized: "Toggle Comment"))
    }

    @objc func indentLines(_ sender: Any?) {
        apply(CodeEditing.indent(text, selectedRanges: selections, unit: indentUnit), actionName: String(localized: "Indent"))
    }

    @objc func outdentLines(_ sender: Any?) {
        apply(CodeEditing.outdent(text, selectedRanges: selections, tabWidth: EditorSettings.shared.tabWidth), actionName: String(localized: "Outdent"))
    }

    /// 缩进单位：按设置用空格或制表符；开了「自动判断」时按文件里已有的缩进
    var indentUnit: String {
        // 文本没变就一直用缓存（行号栏、缩进参考线每次绘制都会来取）；变了也最多每 2 秒重新判断一次
        if let cache = indentUnitCache, cache.generation == document.textGeneration || Date().timeIntervalSince(cache.date) < 2 {
            return cache.unit
        }
        let settings = EditorSettings.shared
        let detected = settings.detectsIndentation ? Indentation.detect(text as NSString) : nil
        let usesTabs = detected.map { $0 == .tabs } ?? !settings.insertsSpaces
        let unit = usesTabs ? "\t" : String(repeating: " ", count: settings.tabWidth)
        indentUnitCache = (unit, Date(), document.textGeneration)
        return unit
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
        let sheet = ShellFilterSheetController(input: original, scope: selection.length > 0 ? String(localized: "The selection") : String(localized: "The whole text"),
                                               directory: directory) { [weak self] output in
            guard let self else { return }
            // sheet 期间文本不会被改动，这里再核对一次以防万一
            guard (self.text as NSString).length >= NSMaxRange(target),
                  (self.text as NSString).substring(with: target) == original else { NSSound.beep(); return }
            let length = (output as NSString).length
            let newSelection = selection.length > 0
                ? NSRange(location: target.location, length: length)
                : NSRange(location: min(selection.location, length), length: 0)
            self.textView.replace(ranges: [target], with: [output], selectedRanges: [newSelection], actionName: String(localized: "Shell Filter"))
            self.textView.scrollRangeToVisible(newSelection)
        }
        sheet.beginSheet(for: window)
    }

    // MARK: 大小写

    @objc func convertToUppercase(_ sender: Any?) { changeCase(.upper, String(localized: "Make Uppercase")) }
    @objc func convertToLowercase(_ sender: Any?) { changeCase(.lower, String(localized: "Make Lowercase")) }
    @objc func convertToCapitalized(_ sender: Any?) { changeCase(.capitalized, String(localized: "Capitalize")) }
    @objc func convertToCamelCase(_ sender: Any?) { changeCase(.camel, String(localized: "Convert to camelCase")) }
    @objc func convertToSnakeCase(_ sender: Any?) { changeCase(.snake, String(localized: "Convert to snake_case")) }
    @objc func convertToKebabCase(_ sender: Any?) { changeCase(.kebab, String(localized: "Convert to kebab-case")) }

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
