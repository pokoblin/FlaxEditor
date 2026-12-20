import AppKit
import EditorCore

/// 括号配对高亮、跳到匹配括号、选中括号内容，以及代码折叠命令
extension EditorViewController {
    // MARK: 括号

    /// 单个光标紧挨括号时高亮它和它的配对（跳过注释、字符串）
    func updateBracketHighlight() {
        let selection = textView.selectedRange()
        guard textView.multiSelections == nil, selection.length == 0 else {
            textView.bracketHighlight = nil
            return
        }
        let text = document.textStorage.string as NSString
        let skipping = highlighter?.protectedRanges ?? []
        guard let match = BracketMatcher.match(in: text, caret: selection.location, skipping: skipping) else {
            textView.bracketHighlight = nil
            return
        }
        if let partner = match.partner {
            textView.bracketHighlight = ([NSRange(location: match.bracket, length: 1), NSRange(location: partner, length: 1)], false)
        } else {
            textView.bracketHighlight = ([NSRange(location: match.bracket, length: 1)], true)
        }
    }

    /// ⌃M：光标紧挨括号时跳到配对括号旁，否则跳到包住光标的开括号
    @objc func jumpToMatchingBracket(_ sender: Any?) {
        let text = document.textStorage.string as NSString
        let selection = textView.selectedRange()
        let skipping = highlighter?.protectedRanges ?? []
        var target: Int?
        if selection.length == 0, let match = BracketMatcher.match(in: text, caret: selection.location, skipping: skipping),
           let partner = match.partner {
            // 光标在括号左边就落到配对的左边，在右边就落到配对的右边
            target = match.bracket == selection.location ? partner : partner + 1
        } else if let pair = BracketMatcher.enclosingPair(of: selection, in: text, skipping: skipping) {
            target = pair.open
        }
        guard let target else { NSSound.beep(); return }
        folding.reveal(NSRange(location: target, length: 0))
        textView.setSelectedRange(NSRange(location: target, length: 0))
        textView.scrollRangeToVisible(NSRange(location: target, length: 0))
    }

    /// ⇧⌘B：选中括号里的内容；已经选中时扩到包括括号，再按扩到外一层
    @objc func selectInsideBrackets(_ sender: Any?) {
        let text = document.textStorage.string as NSString
        let selection = textView.selectedRange()
        let skipping = highlighter?.protectedRanges ?? []
        guard let pair = BracketMatcher.enclosingPair(of: selection, in: text, skipping: skipping) else { NSSound.beep(); return }
        let inner = NSRange(location: pair.open + 1, length: pair.close - pair.open - 1)
        let target = inner == selection ? NSRange(location: pair.open, length: pair.close - pair.open + 1) : inner
        folding.reveal(target)
        textView.setSelectedRange(target)
        textView.scrollRangeToVisible(target)
    }

    // MARK: 折叠

    @objc func foldCurrentBlock(_ sender: Any?) {
        let caret = textView.selectedRange().location
        // 已折叠的块里再按折叠外一层
        let candidates = folding.regions.filter { region in
            region.headerStart <= caret && caret <= NSMaxRange(region.range) && !folding.isFolded(headerStart: region.headerStart)
        }
        guard let region = candidates.max(by: { $0.headerStart < $1.headerStart }) else { NSSound.beep(); return }
        folding.fold(region)
        if caret > region.range.location {
            textView.setSelectedRange(NSRange(location: region.range.location, length: 0))
        }
        textView.scrollRangeToVisible(NSRange(location: region.headerStart, length: 0))
    }

    @objc func unfoldCurrentBlock(_ sender: Any?) {
        let caret = textView.selectedRange().location
        guard let region = folding.foldedRegion(at: caret) else { NSSound.beep(); return }
        folding.unfold(region)
    }

    @objc func foldAllBlocks(_ sender: Any?) {
        let caret = textView.selectedRange().location
        folding.foldAll()
        // 光标被藏起来时移到所在块的首行末尾
        if let hidden = folding.hiddenRange(containing: caret), caret > hidden.location {
            textView.setSelectedRange(NSRange(location: hidden.location, length: 0))
        }
    }

    @objc func unfoldAllBlocks(_ sender: Any?) {
        folding.unfoldAll()
    }

    func validateFoldingCommand(_ menuItem: NSMenuItem) -> Bool? {
        switch menuItem.action {
        case #selector(foldCurrentBlock(_:)), #selector(foldAllBlocks(_:)):
            return !folding.regions.isEmpty
        case #selector(unfoldCurrentBlock(_:)), #selector(unfoldAllBlocks(_:)):
            return folding.hasFolds
        default:
            return nil
        }
    }
}
