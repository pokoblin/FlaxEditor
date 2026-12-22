import AppKit
import EditorCore
import UniformTypeIdentifiers

/// 粘贴、拖入图片到 Markdown 文档
extension EditorViewController {
    /// 剪贴板里的图片：文件，或只有图像数据（截图、浏览器里复制的图片）
    private enum ImageContent {
        case files([URL])
        case png(Data)
    }

    func canInsertImages(from pasteboard: NSPasteboard) -> Bool {
        guard isMarkdown else { return false }
        if let urls = Self.fileURLs(on: pasteboard) { return urls.allSatisfy(Self.isImage) }
        return Self.hasOnlyImageData(pasteboard)
    }

    func insertImages(from pasteboard: NSPasteboard) {
        guard isMarkdown, let content = Self.imageContent(of: pasteboard) else { return NSSound.beep() }
        guard document.fileURL == nil else { return insert(content) }
        guard let window = view.window else { return }
        // 没有存过的文档没有「旁边」：先存，再接着插入
        let alert = NSAlert()
        alert.messageText = String(localized: "Save the document before adding images")
        alert.informativeText = String(localized: "Images are stored in a folder next to the document.")
        alert.addButton(withTitle: String(localized: "Save…"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn, let self else { return }
            let reply = SaveReply { [weak self] saved in
                if saved { self?.insert(content) }
            }
            DispatchQueue.main.async {
                self.document.save(withDelegate: reply, didSave: #selector(SaveReply.document(_:didSave:contextInfo:)), contextInfo: nil)
            }
        }
    }

    // MARK: 读取

    private static func fileURLs(on pasteboard: NSPasteboard) -> [URL]? {
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return urls.isEmpty ? nil : urls
    }

    private static func isImage(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true
    }

    /// 表格、富文本也会附带一张图：有文字时按文字粘贴，除非文字只是图片的网址
    private static func hasOnlyImageData(_ pasteboard: NSPasteboard) -> Bool {
        guard pasteboard.availableType(from: [.png, .tiff]) != nil else { return false }
        guard let text = pasteboard.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return true }
        return !text.contains(where: \.isWhitespace) && ["http://", "https://", "data:image/"].contains(where: text.hasPrefix)
    }

    private static func imageContent(of pasteboard: NSPasteboard) -> ImageContent? {
        if let urls = fileURLs(on: pasteboard) { return .files(urls) }
        if let png = pasteboard.data(forType: .png) { return .png(png) }
        return pasteboard.data(forType: .tiff).flatMap(NSBitmapImageRep.init(data:))?
            .representation(using: .png, properties: [:]).map { .png($0) }
    }

    // MARK: 保存并插入

    private func insert(_ content: ImageContent) {
        guard let url = document.fileURL else { return }
        let directory = ProjectFiles.canonicalURL(url.deletingLastPathComponent())
        do {
            let links: [String]
            switch content {
            case .files(let files):
                links = try files.map { file in
                    let stored = try store(file, for: directory)
                    return MarkdownImage.link(path: MarkdownImage.relativePath(from: directory.path, to: stored.path),
                                              alt: file.deletingPathExtension().lastPathComponent)
                }
            case .png(let data):
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.dateFormat = "yyyyMMdd-HHmmss"
                let target = try freeURL(named: "image-\(formatter.string(from: Date())).png", in: directory)
                try data.write(to: target, options: .withoutOverwriting)
                links = [MarkdownImage.link(path: MarkdownImage.relativePath(from: directory.path, to: target.path), alt: "")]
            }
            textView.applyEdit(MultiCursor.insert(links.joined(separator: "\n"), at: textView.cursorSelections),
                               actionName: String(localized: "Insert Image"))
        } catch {
            presentError(error)
        }
    }

    /// 已经在文档所在文件夹或项目里的图片直接引用，其余复制到 assets
    private func store(_ file: URL, for directory: URL) throws -> URL {
        let source = ProjectFiles.canonicalURL(file)
        let root = ProjectWindowController.project(containing: directory)?.rootURL ?? directory
        if ProjectFiles.path(source.path, isInside: root.path) || ProjectFiles.path(source.path, isInside: directory.path) { return source }
        let folder = directory.appendingPathComponent(MarkdownImage.folderName, isDirectory: true)
        // 同一张图再插一次：用已经复制过的那份
        let existing = folder.appendingPathComponent(source.lastPathComponent)
        if FileManager.default.contentsEqual(atPath: source.path, andPath: existing.path) { return existing }
        let target = try freeURL(named: source.lastPathComponent, in: directory)
        try FileManager.default.copyItem(at: source, to: target)
        return target
    }

    private func freeURL(named name: String, in directory: URL) throws -> URL {
        let folder = directory.appendingPathComponent(MarkdownImage.folderName, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(MarkdownImage.uniqueName(name) {
            FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path)
        })
    }
}

/// 接 save(withDelegate:) 的回调；AppKit 不持有 delegate，回调前自己留着
private final class SaveReply: NSObject {
    private static var pending: Set<SaveReply> = []
    private let completion: (Bool) -> Void

    init(_ completion: @escaping (Bool) -> Void) {
        self.completion = completion
        super.init()
        Self.pending.insert(self)
    }

    @objc func document(_ document: NSDocument, didSave: Bool, contextInfo: UnsafeMutableRawPointer?) {
        Self.pending.remove(self)
        completion(didSave)
    }
}
