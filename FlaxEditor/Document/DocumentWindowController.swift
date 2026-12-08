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

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
