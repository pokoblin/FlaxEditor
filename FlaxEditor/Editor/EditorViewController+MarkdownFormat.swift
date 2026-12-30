import AppKit
import EditorCore

/// 「格式 › Markdown」和右键菜单里的格式命令
extension EditorViewController {
    static let markdownBlockStyles: [MarkdownFormat.BlockStyle] = [
        .heading(1), .heading(2), .heading(3), .heading(0), .bulletedList, .numberedList, .taskList, .quote,
    ]

    /// 菜单项的 tag 是 InlineStyle.allCases 里的序号
    @objc func toggleMarkdownStyle(_ sender: NSMenuItem) {
        let styles = MarkdownFormat.InlineStyle.allCases
        guard styles.indices.contains(sender.tag) else { return }
        applyMarkdown(MarkdownFormat.toggle(styles[sender.tag], in: textView.text, at: textView.cursorSelections), sender)
    }

    /// 菜单项的 tag 是 markdownBlockStyles 里的序号
    @objc func applyMarkdownBlockStyle(_ sender: NSMenuItem) {
        guard Self.markdownBlockStyles.indices.contains(sender.tag) else { return }
        applyMarkdown(MarkdownFormat.apply(Self.markdownBlockStyles[sender.tag], in: textView.text, at: textView.cursorSelections), sender)
    }

    @objc func insertMarkdownLink(_ sender: NSMenuItem) {
        applyMarkdown(MarkdownFormat.link(in: textView.text, at: textView.cursorSelections), sender)
    }

    private func applyMarkdown(_ edit: MultiCursor.Edit?, _ sender: NSMenuItem) {
        guard isMarkdown, let edit else { return NSSound.beep() }
        textView.applyEdit(edit, actionName: sender.title)
    }

    func validateMarkdownFormatCommand(_ menuItem: NSMenuItem) -> Bool? {
        switch menuItem.action {
        case #selector(toggleMarkdownStyle(_:)), #selector(applyMarkdownBlockStyle(_:)), #selector(insertMarkdownLink(_:)):
            return isMarkdown && textView.isEditable && scrollView.superview != nil
        default:
            return nil
        }
    }
}
