import AppKit

/// 独立窗口（系统标签）里最近关闭的文件，供 ⇧⌘T 重新打开。
/// 项目窗口有自己的关闭栈（TabList.closed），由 ProjectWindowController.reopenClosedTab 处理
final class ClosedDocumentStack {
    static let shared = ClosedDocumentStack()

    private static let limit = 20
    /// 最近关闭的在后；location 为关闭时的光标位置
    private var entries: [(url: URL, location: Int)] = []

    var isEmpty: Bool { entries.isEmpty }

    func start() {
        NotificationCenter.default.addObserver(self, selector: #selector(windowWillClose(_:)), name: NSWindow.willCloseNotification, object: nil)
    }

    /// 未命名文档此时已存成草稿（Document.canClose），也有了 fileURL；从未保存又被丢弃的不记
    @objc private func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              let controller = window.windowController as? DocumentWindowController,
              let url = (controller.document as? Document)?.fileURL else { return }
        let path = url.standardizedFileURL.path
        entries.removeAll { $0.url.standardizedFileURL.path == path }
        entries.append((url, controller.editor?.textView.selectedRange().location ?? 0))
        if entries.count > Self.limit { entries.removeFirst(entries.count - Self.limit) }
    }

    /// 重新打开最近关闭、仍然存在且没有再打开的文件；新窗口按 tabbingMode 并入当前窗口的标签
    func reopen() -> Bool {
        while let entry = entries.popLast() {
            guard FileManager.default.fileExists(atPath: entry.url.path),
                  NSDocumentController.shared.document(for: entry.url) == nil else { continue }
            NSDocumentController.shared.openDocument(withContentsOf: entry.url, display: true) { document, _, error in
                if let error, (error as? CocoaError)?.code != .userCancelled { NSApp.presentError(error) }
                guard entry.location > 0, let document = document as? Document else { return }
                let editor = document.windowControllers.lazy.compactMap { ($0 as? DocumentWindowController)?.editor }.first
                    ?? ProjectWindowController.owner(of: document)?.existingEditor(for: document)
                DispatchQueue.main.async { editor?.reveal(range: NSRange(location: entry.location, length: 0)) }
            }
            return true
        }
        return false
    }
}
