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

        contentViewController = EditorViewController(document: document)
        window.setContentSize(NSSize(width: 860, height: 620))
        shouldCascadeWindows = true
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
