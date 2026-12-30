import AppKit
import EditorCore

/// [[文件名]] 链接：在项目文件夹里（独立窗口的文档则在它所在的文件夹里）找文件并打开
extension EditorViewController {
    private var wikiProject: ProjectWindowController? {
        ProjectWindowController.owner(of: document) ?? document.fileURL.flatMap { ProjectWindowController.project(containing: $0) }
    }

    /// 能链接到的文件（相对路径），以及本文档自己的相对路径
    func wikiFiles(_ completion: @escaping (_ files: [String], _ source: String?) -> Void) {
        findWikiFiles { _, files, source in completion(files, source) }
    }

    private func findWikiFiles(_ completion: @escaping (_ root: URL, _ files: [String], _ source: String?) -> Void) {
        let url = document.fileURL.map(ProjectFiles.canonicalURL)
        if let project = wikiProject {
            let root = ProjectFiles.canonicalURL(project.rootURL)
            let prefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
            let source = url.flatMap { $0.path.hasPrefix(prefix) ? String($0.path.dropFirst(prefix.count)) : nil }
            return project.fileList { completion(root, $0, source) }
        }
        guard let url else { return completion(URL(fileURLWithPath: "/"), [], nil) }
        // 独立文档只看同一个文件夹，不往下找（可能是主目录）
        let folder = url.deletingLastPathComponent()
        completion(folder, ProjectFiles.contents(of: folder).filter { !$0.isDirectory }.map(\.name), url.lastPathComponent)
    }

    func openWikiLink(at location: Int) -> Bool {
        guard isMarkdown, let link = WikiLink.link(in: textView.text, at: location) else { return false }
        openWikiLink(target: link.target, heading: link.heading)
        return true
    }

    func openWikiLink(target: String, heading: String?) {
        guard !target.isEmpty else { return heading.map { Self.reveal(heading: $0, in: document, editor: self) } ?? () }
        findWikiFiles { [weak self] root, files, source in
            guard let self, let file = WikiLink.resolve(target, from: source, files: files) else { return NSSound.beep() }
            let url = root.appendingPathComponent(file)
            guard Self.isText(url) else { return MarkdownPreviewController.openLinkedFile(url) }
            self.openLinkedDocument(url, then: heading.map { heading in { Self.reveal(heading: heading, in: $0, editor: nil) } })
        }
    }

    private static func isText(_ url: URL) -> Bool {
        if WikiLink.markdownExtensions.contains(url.pathExtension.lowercased()) { return true }
        return (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType?.conforms(to: .text) == true
    }

    private static func reveal(heading: String, in document: Document, editor: EditorViewController?) {
        guard let range = WikiLink.headingRange(named: heading, in: document.textStorage.string as NSString) else { return NSSound.beep() }
        if let editor { editor.reveal(range: range) } else { document.reveal(range.location) }
    }
}
