import AppKit

/// 只读锁定时撤销和重做也不能改动文本
final class LockableUndoManager: UndoManager {
    private var isLocked: Bool { EditorSettings.shared.isReadOnly }

    override var canUndo: Bool { !isLocked && super.canUndo }
    override var canRedo: Bool { !isLocked && super.canRedo }
    override func undo() { if !isLocked { super.undo() } }
    override func redo() { if !isLocked { super.redo() } }
    override func undoNestedGroup() { if !isLocked { super.undoNestedGroup() } }
}

extension EditorViewController {
    /// 只读时停用会改动文本的菜单命令
    func validateReadOnlyCommand(_ menuItem: NSMenuItem) -> Bool? {
        guard !textView.isEditable else { return nil }
        switch menuItem.action {
        case #selector(sortLinesAscending(_:)), #selector(sortLinesDescending(_:)), #selector(sortLinesByPattern(_:)),
             #selector(removeDuplicateLines(_:)), #selector(removeAdjacentDuplicateLines(_:)), #selector(reverseLines(_:)), #selector(shuffleLines(_:)),
             #selector(moveLinesUp(_:)), #selector(moveLinesDown(_:)), #selector(duplicateLines(_:)), #selector(deleteLines(_:)),
             #selector(joinLines(_:)), #selector(reflowParagraph(_:)), #selector(trimTrailingWhitespace(_:)), #selector(removeBlankLines(_:)),
             #selector(filterLines(_:)), #selector(indentLines(_:)), #selector(outdentLines(_:)), #selector(filterThroughShell(_:)),
             #selector(convertToUppercase(_:)), #selector(convertToLowercase(_:)), #selector(convertToCapitalized(_:)),
             #selector(convertToCamelCase(_:)), #selector(convertToSnakeCase(_:)), #selector(convertToKebabCase(_:)),
             #selector(insertSnippetFromMenu(_:)):
            return false
        default:
            return nil
        }
    }
}
