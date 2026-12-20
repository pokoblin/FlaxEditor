import AppKit
import EditorCore

/// 「文本 › Git 改动」：在改动之间跳转、查看某一处的差异、还原某一处或整个文件、与上次提交比较
extension EditorViewController {
    /// 光标所在行
    private var cursorLine: Int { lineIndex.line(at: min(textView.selectedRange().location, document.textStorage.length)) }

    /// 改动开始的那一行（纯删除时是删除点之后那一行，删在末尾时是最后一行）
    private func firstLine(of hunk: GitHunk) -> Int {
        min(hunk.currentLines.lowerBound, max(0, lineIndex.count - 1))
    }

    private func hunksOrBeep() -> (base: String, current: String, hunks: [GitHunk])? {
        guard let result = gitGutter.currentHunks(), !result.hunks.isEmpty else {
            NSSound.beep()
            return nil
        }
        return result
    }

    @objc func nextGitChange(_ sender: Any?) { moveToGitChange(forward: true) }
    @objc func previousGitChange(_ sender: Any?) { moveToGitChange(forward: false) }

    /// 跳到下一处 / 上一处改动（到头后回绕）；浮层开着时跟着换内容
    private func moveToGitChange(forward: Bool, from line: Int? = nil) {
        guard let changes = hunksOrBeep() else { return }
        let hunks = changes.hunks
        let line = line ?? cursorLine
        let index: Int
        if forward {
            index = hunks.firstIndex { firstLine(of: $0) > line } ?? 0
        } else {
            index = hunks.lastIndex { firstLine(of: $0) < line } ?? hunks.count - 1
        }
        let target = firstLine(of: hunks[index])
        let start = lineIndex.start(ofLine: target)
        folding.reveal(NSRange(location: start, length: 0))
        textView.setSelectedRange(NSRange(location: start, length: 0))
        textView.scrollRangeToVisible(NSRange(location: start, length: 0))
        if gitChangePopover?.isShown == true { presentGitChange(index, in: changes) }
    }

    @objc func showGitChangeAtCursor(_ sender: Any?) { showGitChange(atLine: cursorLine) }

    /// 点了行号栏上的标记，或菜单「显示改动」
    func showGitChange(atLine line: Int) {
        guard let changes = gitGutter.currentHunks(),
              let index = changes.hunks.firstIndex(where: { $0.touches(line: line) }) else { return NSSound.beep() }
        presentGitChange(index, in: changes)
    }

    private func presentGitChange(_ index: Int, in changes: (base: String, current: String, hunks: [GitHunk])) {
        let hunk = changes.hunks[index]
        let line = firstLine(of: hunk)
        // 浮层挂在行号栏上那一行的位置（先确保那一行在可见区里）；行号栏隐藏时挂在那一行的开头
        let start = lineIndex.start(ofLine: line)
        textView.scrollRangeToVisible(NSRange(location: start, length: 0))
        let anchorView: NSView, anchor: NSRect, edge: NSRectEdge
        if let ruler = scrollView.verticalRulerView as? LineNumberRulerView, scrollView.rulersVisible,
           var rect = ruler.rect(forLine: line) {
            rect.size.width = LineNumberRulerView.gitColumnWidth + 2
            (anchorView, anchor, edge) = (ruler, rect, .maxX)
        } else {
            guard let layoutManager = textView.layoutManager, let container = textView.textContainer else { return }
            let glyphs = layoutManager.glyphRange(forCharacterRange: NSRange(location: start, length: 0), actualCharacterRange: nil)
            var rect = layoutManager.boundingRect(forGlyphRange: glyphs, in: container)
            rect.origin.x += textView.textContainerOrigin.x
            rect.origin.y += textView.textContainerOrigin.y
            rect.size = NSSize(width: 1, height: max(rect.height, 1))
            (anchorView, anchor, edge) = (textView, rect, .maxY)
        }

        let controller = (gitChangePopover?.contentViewController as? GitChangeViewController) ?? GitChangeViewController()
        controller.onPrevious = { [weak self] in self?.moveToGitChange(forward: false, from: line) }
        controller.onNext = { [weak self] in self?.moveToGitChange(forward: true, from: line) }
        controller.onRevert = { [weak self] in
            self?.gitChangePopover?.close()
            self?.revert(hunk, base: changes.base, current: changes.current)
        }
        let theme = EditorSettings.shared.theme
        controller.show(base: GitGutter.baseText(of: hunk, base: changes.base),
                        current: GitGutter.currentText(of: hunk, current: changes.current),
                        kind: hunk.kind, index: index, count: changes.hunks.count,
                        theme: theme, font: EditorSettings.shared.font)
        let popover = gitChangePopover ?? NSPopover()
        // 点编辑区就关；切到别的 App 时不关
        popover.behavior = .semitransient
        popover.animates = false
        popover.contentViewController = controller
        popover.appearance = NSAppearance(named: theme.isDark ? .darkAqua : .aqua)
        popover.contentSize = controller.view.fittingSize
        gitChangePopover = popover
        popover.show(relativeTo: anchor, of: anchorView, preferredEdge: edge)
    }

    @objc func revertGitChange(_ sender: Any?) {
        guard let changes = hunksOrBeep() else { return }
        let line = cursorLine
        guard let hunk = changes.hunks.first(where: { $0.touches(line: line) }) else { return NSSound.beep() }
        revert(hunk, base: changes.base, current: changes.current)
    }

    /// 把一处改动换回上次提交的原文（一步撤销）
    private func revert(_ hunk: GitHunk, base: String, current: String) {
        // 文本在浮层打开后又改过：按现在的文本重算这一处
        var hunk = hunk, current = current
        if current != document.textStorage.string {
            current = document.textStorage.string
            guard let fresh = GitGutter.hunks(base: base, current: current).first(where: { $0.touches(line: firstLine(of: hunk)) })
            else { return NSSound.beep() }
            hunk = fresh
        }
        let edit = GitGutter.revert(hunk, base: base, current: current)
        let caret = NSRange(location: edit.range.location, length: 0)
        textView.replace(ranges: [edit.range], with: [edit.replacement], selectedRanges: [caret],
                         actionName: String(localized: "Revert Change"))
        textView.scrollRangeToVisible(caret)
    }

    @objc func revertFileToLastCommit(_ sender: Any?) {
        guard hunksOrBeep() != nil, let window = view.window, let base = gitGutter.headText() else { return }
        let alert = NSAlert()
        alert.messageText = String(localized: "Revert “\(document.displayName ?? "")” to the last commit?")
        alert.informativeText = String(localized: "Every change since the last commit will be replaced. You can undo this with Edit › Undo.")
        alert.addButton(withTitle: String(localized: "Revert"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            let edit = GitGutter.revertAll(base: base, current: self.document.textStorage.string)
            let caret = NSRange(location: edit.range.location, length: 0)
            self.textView.replace(ranges: [edit.range], with: [edit.replacement], selectedRanges: [caret],
                                  actionName: String(localized: "Revert to Last Commit"))
            self.textView.scrollRangeToVisible(caret)
        }
    }

    @objc func compareWithLastCommit(_ sender: Any?) {
        guard let head = gitGutter.headText() else { return NSSound.beep() }
        DiffWindowController.show(left: .gitHead(head, document), right: .document(document))
    }
}
