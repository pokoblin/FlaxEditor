import AppKit

extension EditorViewController {
    /// 当前编辑内容与磁盘上的版本对比
    @objc func compareWithSaved(_ sender: Any?) {
        guard document.fileURL != nil else { return NSSound.beep() }
        DiffWindowController.show(left: .savedVersion(document), right: .document(document))
    }
}

extension EditorViewController {
    /// 版本历史：选系统保存的旧版本，与当前内容对比，可还原
    @objc func showVersionHistory(_ sender: Any?) {
        guard document.fileURL != nil else { return NSSound.beep() }
        DiffWindowController.showHistory(of: document)
    }
}
