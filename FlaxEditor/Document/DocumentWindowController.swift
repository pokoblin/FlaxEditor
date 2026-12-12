import AppKit

final class DocumentWindowController: NSWindowController {
    init(document: Document) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 860, height: 620),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 360, height: 200)
        window.tabbingMode = .preferred
        window.tabbingIdentifier = "FlaxEditorDocument"
        super.init(window: window)

        contentViewController = SplitEditorViewController(primary: EditorViewController(document: document))
        window.setContentSize(NSSize(width: 860, height: 620))
        shouldCascadeWindows = true
        window.center()
    }

    /// 窗口的主编辑器（分屏时为左 / 上那一栏）
    var editor: EditorViewController? { (contentViewController as? SplitEditorViewController)?.primary }

    /// 系统标签栏的「+」和 ⌘T：新建文档，作为本窗口的标签打开（tabbingMode 为 preferred）
    override func newWindowForTab(_ sender: Any?) {
        NSDocumentController.shared.newDocument(sender)
    }

    /// 把文件夹拖进单文件窗口的编辑区：以这个文件夹打开项目窗口。
    /// 当前文件就在文件夹里时转成项目窗口的标签，空白的未命名文档直接关掉，其他情况保留原窗口
    func openDroppedFolders(_ folders: [URL]) {
        folders.forEach { ProjectWindowController.open(folder: $0) }
        guard let document = document as? Document else { return }
        if let url = document.fileURL, let project = ProjectWindowController.project(containing: url) {
            project.show(document)
            document.removeWindowController(self)
            window?.close()
        } else if document.fileURL == nil, !document.isDocumentEdited, document.textStorage.length == 0 {
            document.close()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
