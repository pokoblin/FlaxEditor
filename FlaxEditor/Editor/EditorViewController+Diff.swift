import AppKit

extension EditorViewController {
    /// 当前编辑内容与磁盘上的版本对比
    @objc func compareWithSaved(_ sender: Any?) {
        guard document.fileURL != nil else { return NSSound.beep() }
        DiffWindowController.show(left: .savedVersion(document), right: .document(document))
    }
}
