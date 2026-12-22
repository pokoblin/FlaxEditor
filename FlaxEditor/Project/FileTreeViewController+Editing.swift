import AppKit

/// 正在输入的名称：新建的文件 / 文件夹（node.isDraft），或改名
struct NameEdit {
    let node: FileNode
    var isCancelled = false
}

/// 文件树：回车改名，⌘⌫ 移到废纸篓
final class FileOutlineView: NSOutlineView {
    var onRename: (() -> Void)?
    var onTrash: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        switch (event.keyCode, flags) {
        case (36, []), (76, []): onRename?()
        case (51, .command): onTrash?()
        default: super.keyDown(with: event)
        }
    }
}

// MARK: - 新建、改名、移到废纸篓

extension FileTreeViewController: NSTextFieldDelegate {
    @objc func newFile(_ sender: Any?) { beginCreating(isDirectory: false, in: targetDirectory) }
    @objc func newFolder(_ sender: Any?) { beginCreating(isDirectory: true, in: targetDirectory) }

    @objc func renameClicked(_ sender: Any?) {
        if let node = clickedNode { beginRenaming(node) }
    }

    @objc func trashClicked(_ sender: Any?) {
        if let node = clickedNode { confirmTrash(node) }
    }

    func renameSelected() {
        if let node = selectedNode { beginRenaming(node) } else { NSSound.beep() }
    }

    func trashSelected() {
        if let node = selectedNode { confirmTrash(node) } else { NSSound.beep() }
    }

    /// 在右键点到的文件夹里新建；点到文件时在它旁边，点到空白处时在项目根目录
    private var targetDirectory: FileNode {
        guard let node = clickedNode else { return root }
        return node.isDirectory ? node : node.parent ?? root
    }

    private func beginCreating(isDirectory: Bool, in parent: FileNode, name: String = "") {
        guard nameEdit == nil else { return }
        let draft = FileNode(url: parent.url.appendingPathComponent("\u{0}"), name: "", isDirectory: isDirectory, isDraft: true, parent: parent)
        nameEdit = NameEdit(node: draft)
        // nameEdit 设好后，读目录时会把这一行放在最前面
        loadChildren(of: parent)
        let expanded = expandedPaths()
        outlineView.reloadItem(item(for: parent), reloadChildren: true)
        if parent !== root { outlineView.expandItem(parent) }
        restoreExpanded(expanded)
        beginEditing(draft, text: name)
    }

    private func beginRenaming(_ node: FileNode, name: String? = nil) {
        guard nameEdit == nil else { return }
        nameEdit = NameEdit(node: node)
        beginEditing(node, text: name ?? node.name)
    }

    private func beginEditing(_ node: FileNode, text: String) {
        let row = outlineView.row(forItem: node)
        guard row >= 0, let window = view.window else { return finishEditing(name: "") }
        outlineView.scrollRowToVisible(row)
        guard let field = (outlineView.view(atColumn: 0, row: row, makeIfNecessary: true) as? NSTableCellView)?.textField else {
            return finishEditing(name: "")
        }
        field.stringValue = text
        field.isEditable = true
        field.delegate = self
        field.drawsBackground = true
        field.backgroundColor = .textBackgroundColor
        field.textColor = .textColor
        window.makeFirstResponder(field)
        // 只选中扩展名前面的部分
        let stem = node.isDirectory ? text : (text as NSString).deletingPathExtension
        field.currentEditor()?.selectedRange = NSRange(location: 0, length: (stem as NSString).length)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(NSResponder.cancelOperation(_:)), nameEdit != nil else { return false }
        nameEdit?.isCancelled = true
        view.window?.makeFirstResponder(outlineView)
        return true
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        guard nameEdit != nil, let field = notification.object as? NSTextField else { return }
        finishEditing(name: field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// 收起输入框，按输入的名称新建或改名；空名称、没变或按了 Esc 时什么也不做
    private func finishEditing(name: String) {
        guard let edit = nameEdit else { return }
        nameEdit = nil
        let node = edit.node
        let parent = node.parent ?? root
        var moved: (old: String, new: String)?
        var created: URL?
        var failure: Error?
        if !edit.isCancelled, !name.isEmpty, node.isDraft || name != node.name {
            let target = parent.url.appendingPathComponent(name, isDirectory: node.isDirectory)
            do {
                try validate(name, at: target, replacing: node)
                if !node.isDraft {
                    try onMoveFile?(node.url, target)
                    moved = (node.path, target.path)
                } else if node.isDirectory {
                    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
                    created = target
                } else {
                    try Data().write(to: target, options: .withoutOverwriting)
                    created = target
                }
            } catch {
                failure = error
            }
        }

        var expanded = expandedPaths()
        if let moved {
            // 改名的文件夹和里面展开着的文件夹保持展开
            expanded = Set(expanded.map { ProjectFiles.path($0, isInside: moved.old) ? moved.new + $0.dropFirst(moved.old.count) : $0 })
        }
        let pending = deferredRefresh ?? ([], false)
        deferredRefresh = nil
        refresh(directories: Array(pending.directories.union([parent.path])), needsRescan: pending.needsRescan)
        restoreExpanded(expanded)
        reloadVisibleRows()

        if let moved, let node = findLoadedNode(path: moved.new) { select(node) }
        if let created {
            if let node = findLoadedNode(path: created.path) { select(node) }
            if !node.isDirectory { onPinFile?(created) }
        }
        // 回车或 Esc 收起输入框后焦点落在窗口上：还给文件树（点了别处、打开了新文件时不抢）
        if let window = view.window, window.firstResponder === window { window.makeFirstResponder(outlineView) }
        if let failure { report(failure, retrying: node, in: parent, name: name) }
    }

    private func validate(_ name: String, at target: URL, replacing node: FileNode) throws {
        guard !name.contains("/"), name != ".", name != ".." else {
            throw CocoaError(.fileWriteInvalidFileName, userInfo: [
                NSLocalizedDescriptionKey: String(localized: "“\(name)” can’t be used as a name"),
                NSLocalizedRecoverySuggestionErrorKey: "",
            ])
        }
        // 只改大小写时，目标在不区分大小写的磁盘上就是它自己
        let isItself = !node.isDraft && target.path.compare(node.path, options: .caseInsensitive) == .orderedSame
            && ProjectFiles.canonicalURL(target).path == ProjectFiles.canonicalURL(node.url).path
        guard isItself || (try? FileManager.default.attributesOfItem(atPath: target.path)) == nil else {
            throw CocoaError(.fileWriteFileExists, userInfo: [
                NSLocalizedDescriptionKey: String(localized: "“\(name)” already exists in this folder"),
                NSLocalizedRecoverySuggestionErrorKey: "",
            ])
        }
    }

    /// 说明原因，然后带着刚才输入的名称回到输入框
    private func report(_ error: Error, retrying node: FileNode, in parent: FileNode, name: String) {
        guard let window = view.window else { return }
        let alert = NSAlert(error: error)
        alert.beginSheetModal(for: window) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                if node.isDraft {
                    self.beginCreating(isDirectory: node.isDirectory, in: parent, name: name)
                } else if let current = self.findLoadedNode(path: node.path) {
                    self.beginRenaming(current, name: name)
                }
            }
        }
    }

    private func confirmTrash(_ node: FileNode) {
        guard nameEdit == nil, let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = String(localized: "Move “\(node.name)” to the Trash?")
        alert.addButton(withTitle: String(localized: "Move to Trash"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        let url = node.url
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            DispatchQueue.main.async { self?.onTrashFile?(url) }
        }
    }
}
