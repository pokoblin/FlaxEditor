import AppKit
import EditorCore

/// 批量文本：「文本 › 变换」、包裹选区、转到行、字数统计、多重替换的编辑器一侧
extension EditorViewController {
    private var currentText: String { textView.string }
    private var currentSelections: [NSRange] { textView.cursorSelections.map(\.range) }

    /// 主窗口里正在编辑的编辑器（多重替换面板等不在响应链上的窗口用）
    static var current: EditorViewController? {
        guard let window = NSApp.mainWindow ?? NSApp.keyWindow else { return nil }
        var responder = window.firstResponder
        while let next = responder {
            if let editor = next as? EditorViewController { return editor }
            responder = next.nextResponder
        }
        func search(_ controller: NSViewController?) -> EditorViewController? {
            guard let controller else { return nil }
            if let editor = controller as? EditorViewController, !editor.view.isHiddenOrHasHiddenAncestor { return editor }
            for child in controller.children { if let found = search(child) { return found } }
            return nil
        }
        return search(window.contentViewController)
    }

    // MARK: 字符变换

    @objc func transformText(_ sender: Any?) {
        guard let item = sender as? NSMenuItem, TextTransform.allCases.indices.contains(item.tag) else { return }
        let kind = TextTransform.allCases[item.tag]
        runTransform(actionName: item.title) { try TextTransforms.transform($0, kind) }
    }

    @objc func formatJSON(_ sender: Any?) {
        let unit = indentUnit
        runTransform(actionName: String(localized: "Format JSON")) { try TextTransforms.formatJSON($0, indent: unit) }
    }

    @objc func minifyJSON(_ sender: Any?) {
        runTransform(actionName: String(localized: "Minify JSON")) { try TextTransforms.formatJSON($0, indent: nil) }
    }

    @objc func formatXML(_ sender: Any?) {
        let unit = indentUnit
        runTransform(actionName: String(localized: "Format XML")) { try TextTransforms.formatXML($0, indent: unit) }
    }

    @objc func minifyXML(_ sender: Any?) {
        runTransform(actionName: String(localized: "Minify XML")) { try TextTransforms.formatXML($0, indent: nil) }
    }

    /// 有选区时变换选中文字，否则全文；出错时不改原文并提示位置
    private func runTransform(actionName: String, _ transform: (String) throws -> String) {
        do {
            apply(try TextTransforms.apply(currentText, selectedRanges: currentSelections, transform), actionName: actionName)
        } catch let error as TextTransformError {
            showTransformError(error)
        } catch {
            NSSound.beep()
        }
    }

    private func showTransformError(_ error: TextTransformError) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "The text wasn’t changed")
        var detail = error.message
        if let offset = error.offset {
            let text = currentText as NSString
            let location = min(offset, text.length)
            let index = LineIndex(string: text)
            let line = index.line(at: location)
            let column = text.substring(with: NSRange(location: index.start(ofLine: line), length: location - index.start(ofLine: line))).count + 1
            detail += "\n" + String(localized: "Line \(line + 1), column \(column)")
            textView.setSelectedRange(NSRange(location: location, length: 0))
            textView.scrollRangeToVisible(NSRange(location: location, length: 0))
        }
        alert.informativeText = detail
        if let window = view.window { alert.beginSheetModal(for: window) } else { alert.runModal() }
    }

    // MARK: 行变换

    @objc func convertIndentationToSpaces(_ sender: Any?) {
        apply(TextTransforms.convertIndentation(currentText, selectedRanges: currentSelections, toSpaces: true, tabWidth: EditorSettings.shared.tabWidth),
              actionName: String(localized: "Convert Indentation to Spaces"))
    }

    @objc func convertIndentationToTabs(_ sender: Any?) {
        apply(TextTransforms.convertIndentation(currentText, selectedRanges: currentSelections, toSpaces: false, tabWidth: EditorSettings.shared.tabWidth),
              actionName: String(localized: "Convert Indentation to Tabs"))
    }

    @objc func mergeBlankLines(_ sender: Any?) {
        apply(TextTransforms.mergeBlankLines(currentText, selectedRanges: currentSelections), actionName: String(localized: "Merge Blank Lines"))
    }

    @objc func sortLinesByLength(_ sender: Any?) {
        apply(TextTransforms.sortByLength(currentText, selectedRanges: currentSelections), actionName: String(localized: "Sort by Length"))
    }

    @objc func sortLinesByLengthDescending(_ sender: Any?) {
        apply(TextTransforms.sortByLength(currentText, selectedRanges: currentSelections, descending: true), actionName: String(localized: "Sort by Length, Longest First"))
    }

    @objc func addLinePrefixSuffix(_ sender: Any?) {
        guard let window = view.window else { return }
        AffixSheetController { [weak self] prefix, suffix, skipEmpty in
            guard let self else { return }
            self.apply(TextTransforms.addAffixes(self.currentText, selectedRanges: self.currentSelections, prefix: prefix, suffix: suffix, skipEmpty: skipEmpty),
                       actionName: String(localized: "Add Prefix / Suffix"))
        }.beginSheet(for: window)
    }

    @objc func numberLines(_ sender: Any?) {
        guard let window = view.window else { return }
        NumberLinesSheetController { [weak self] numbering in
            guard let self else { return }
            self.apply(TextTransforms.numberLines(self.currentText, selectedRanges: self.currentSelections, numbering: numbering),
                       actionName: String(localized: "Number Lines"))
        }.beginSheet(for: window)
    }

    /// 统计重复行，结果在新的未命名文档里打开
    @objc func countDuplicateLines(_ sender: Any?) {
        let result = TextTransforms.countDuplicateLines(currentText, selectedRanges: currentSelections)
        guard let document = try? NSDocumentController.shared.openUntitledDocumentAndDisplay(true) as? Document else { return }
        let storage = document.textStorage
        storage.replaceCharacters(in: NSRange(location: 0, length: storage.length), with: result)
        // 新文档里的结果不是用户打的字，也要算作改动，关闭时才会提示保存
        document.updateChangeCount(.changeDone)
    }

    // MARK: 包裹选区

    @objc func wrapSelection(_ sender: Any?) {
        guard let opening = (sender as? NSMenuItem)?.representedObject as? String else { return }
        wrap(prefix: opening, suffix: TextTransforms.closing(for: opening))
    }

    @objc func wrapSelectionCustom(_ sender: Any?) {
        guard let window = view.window else { return }
        WrapSheetController { [weak self] prefix, suffix in self?.wrap(prefix: prefix, suffix: suffix) }.beginSheet(for: window)
    }

    private func wrap(prefix: String, suffix: String) {
        apply(TextTransforms.wrap(currentText, selectedRanges: currentSelections, prefix: prefix, suffix: suffix),
              actionName: String(localized: "Wrap Selection"))
    }

    // MARK: 转到行

    @objc func goToLine(_ sender: Any?) {
        guard let window = view.window else { return }
        let text = currentText as NSString
        let lines = LineIndex(string: text).count
        GoToLineSheetController(lineCount: lines) { [weak self] line, column in
            guard let self else { return }
            let location = GoToLine.location(line: line, column: column, in: self.currentText as NSString)
            let range = NSRange(location: location, length: 0)
            self.folding.reveal(range)
            self.view.window?.makeFirstResponder(self.textView)
            self.textView.setSelectedRange(range)
            self.textView.scrollRangeToVisible(range)
            self.textView.showFindIndicator(for: (self.currentText as NSString).lineRange(for: range))
        }.beginSheet(for: window)
    }

    // MARK: 字数统计

    @objc func cycleStatisticsMetric(_ sender: Any?) {
        let order = ["characters", "words", "lines", "bytes"]
        let index = order.firstIndex(of: EditorSettings.shared.statisticsMetric) ?? 0
        EditorSettings.shared.statisticsMetric = order[(index + 1) % order.count]
    }

    /// 重新统计（选区变化、编辑、设置变化时调用；大文件推迟到停顿之后）
    func scheduleStatistics() {
        statisticsWork?.cancel()
        let settings = EditorSettings.shared
        guard settings.showsStatistics else { statusBar.setStatistics(nil); return }
        let metric = settings.statisticsMetric
        statisticsCounter.increment()
        let counter = statisticsCounter
        let current = counter.value
        let length = document.textStorage.length
        // 全文拷贝放到防抖之后：连续按键、移动光标时不必每次都拷一遍
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, counter.value == current else { return }
                let storage = self.document.textStorage
                let selected = self.currentSelections.filter { $0.length > 0 && NSMaxRange($0) <= storage.length }
                let ns = storage.string as NSString
                let text = selected.isEmpty
                    ? ns.copy() as! NSString as String
                    : selected.map { ns.substring(with: $0) }.joined(separator: "\n")
                let isSelection = !selected.isEmpty
                DispatchQueue.global(qos: .utility).async { [weak self] in
                    guard let stats = TextStatistics.count(text, isCancelled: { counter.value != current }) else { return }
                    DispatchQueue.main.async {
                        guard let self, counter.value == current else { return }
                        self.statusBar.setStatistics(Self.statisticsText(stats, metric: metric, selection: isSelection))
                    }
                }
            }
        }
        statisticsWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (length > 200_000 ? 0.4 : 0.05), execute: work)
    }

    static func statisticsText(_ stats: TextStatistics, metric: String, selection: Bool) -> String {
        let text: String
        switch metric {
        case "characters":
            text = stats.characters == 1 ? String(localized: "1 character") : String(localized: "\(stats.characters.formatted()) characters")
        case "lines":
            text = stats.lines == 1 ? String(localized: "1 line") : String(localized: "\(stats.lines.formatted()) lines")
        case "bytes":
            text = stats.bytes == 1 ? String(localized: "1 byte") : String(localized: "\(stats.bytes.formatted()) bytes")
        default:
            text = stats.words == 1 ? String(localized: "1 word") : String(localized: "\(stats.words.formatted()) words")
        }
        return selection ? String(localized: "Selection: \(text)") : text
    }

    // MARK: 多重替换

    @objc func showMultipleReplace(_ sender: Any?) {
        MultipleReplacePanelController.shared.showWindow(nil)
    }

    /// 选区（多重替换「仅选区」用）
    var hasSelection: Bool { currentSelections.contains { $0.length > 0 } }

    /// 多重替换「高亮」：标出每条规则的匹配，返回每条规则的命中数和错误
    func previewMultipleReplace(_ rules: [ReplaceRule], inSelection: Bool) -> (counts: [Int?], errors: [Int: String]) {
        let (ranges, errors) = MultipleReplace.matches(in: currentText, rules: rules, selectedRanges: currentSelections, inSelection: inSelection)
        clearFindHighlights()
        batchHighlights = ranges.flatMap { $0 }.sorted { $0.location < $1.location }
        if let first = batchHighlights.first { textView.scrollRangeToVisible(first) }
        let counts: [Int?] = rules.indices.map { index in
            rules[index].isEnabled && !rules[index].find.isEmpty && errors[index] == nil ? ranges[index].count : nil
        }
        return (counts, errors)
    }

    /// 多重替换「全部替换」：整组一步撤销
    func performMultipleReplace(_ rules: [ReplaceRule], inSelection: Bool) -> MultipleReplace.Outcome {
        let outcome = MultipleReplace.replaceAll(in: currentText, rules: rules, selectedRanges: currentSelections, inSelection: inSelection)
        batchHighlights = []
        if let result = outcome.result {
            apply(result, actionName: String(localized: "Multiple Replace"))
        }
        return outcome
    }

    func clearMultipleReplaceHighlights() {
        guard !batchHighlights.isEmpty else { return }
        batchHighlights = []
    }

    // MARK: 校验

    func validateBatchCommand(_ menuItem: NSMenuItem) -> Bool? {
        switch menuItem.action {
        case #selector(transformText(_:)), #selector(formatJSON(_:)), #selector(minifyJSON(_:)), #selector(formatXML(_:)), #selector(minifyXML(_:)),
             #selector(convertIndentationToSpaces(_:)), #selector(convertIndentationToTabs(_:)), #selector(mergeBlankLines(_:)),
             #selector(sortLinesByLength(_:)), #selector(sortLinesByLengthDescending(_:)), #selector(addLinePrefixSuffix(_:)),
             #selector(numberLines(_:)), #selector(wrapSelection(_:)), #selector(wrapSelectionCustom(_:)):
            return textView.isEditable
        default:
            return nil
        }
    }
}
