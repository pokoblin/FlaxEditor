import AppKit

/// 独立窗口（系统标签）里最近关闭的文档，供 ⇧⌘T 重新打开。
/// 项目窗口有自己的关闭栈（TabList.closed），由 ProjectWindowController.reopenClosedTab 处理；
/// 项目窗口整个关掉时被丢弃的未命名文本也记在这里。只在内存里，退出 App 就没了
final class ClosedDocumentStack {
    static let shared = ClosedDocumentStack()

    /// 有文件的记路径；没保存就丢弃的未命名文档记下文本
    private enum Content {
        case file(URL)
        case text(String)
    }

    private static let limit = 20
    /// 最近关闭的在后；location 为关闭时的光标位置
    private var entries: [(content: Content, location: Int)] = []

    var isEmpty: Bool { entries.isEmpty }

    func start() {
        NotificationCenter.default.addObserver(self, selector: #selector(windowWillClose(_:)), name: NSWindow.willCloseNotification, object: nil)
    }

    /// 存成草稿或另存过的文档此时已有 fileURL；选了不保存的未命名文档记下文本
    @objc private func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              let controller = window.windowController as? DocumentWindowController,
              let document = controller.document as? Document else { return }
        let location = controller.editor?.textView.selectedRange().location ?? 0
        if let url = document.fileURL {
            let path = url.standardizedFileURL.path
            entries.removeAll { entry in
                if case .file(let other) = entry.content { return other.standardizedFileURL.path == path }
                return false
            }
            append(.file(url), location: location)
        } else {
            recordDiscarded(document.textStorage.string, location: location)
        }
    }

    /// 记下没保存就关掉的未命名文本（全是空白的不记）
    func recordDiscarded(_ text: String, location: Int = 0) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        append(.text(text), location: location)
    }

    private func append(_ content: Content, location: Int) {
        entries.append((content, location))
        if entries.count > Self.limit { entries.removeFirst(entries.count - Self.limit) }
    }

    /// 重新打开最近关闭、仍然存在且没有再打开的文件，或把丢弃的文本放回新的未命名文档；
    /// 新窗口按 tabbingMode 并入当前窗口的标签
    func reopen() -> Bool {
        while let entry = entries.popLast() {
            switch entry.content {
            case .file(let url):
                guard FileManager.default.fileExists(atPath: url.path),
                      NSDocumentController.shared.document(for: url) == nil else { continue }
                NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { document, _, error in
                    if let error, (error as? CocoaError)?.code != .userCancelled { NSApp.presentError(error) }
                    (document as? Document).map { Self.reveal(entry.location, in: $0) }
                }
            case .text(let text):
                let controller = NSDocumentController.shared
                guard let type = controller.defaultType,
                      let document = try? controller.makeUntitledDocument(ofType: type) as? Document else { return false }
                controller.addDocument(document)
                document.restoreUnsavedText(text)
                document.makeWindowControllers()
                document.showWindows()
                Self.reveal(entry.location, in: document)
            }
            return true
        }
        return false
    }

    private static func reveal(_ location: Int, in document: Document) {
        guard location > 0 else { return }
        let editor = document.windowControllers.lazy.compactMap { ($0 as? DocumentWindowController)?.editor }.first
            ?? ProjectWindowController.owner(of: document)?.existingEditor(for: document)
        DispatchQueue.main.async { editor?.reveal(range: NSRange(location: min(location, document.textStorage.length), length: 0)) }
    }
}
