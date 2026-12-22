import AppKit

/// 文件树里的改名和移到废纸篓：打开着的文档要跟着处理
extension ProjectWindowController {
    /// 这个文件，或这个文件夹里面，所有打开着的文档（不论在哪个窗口）
    private static func openDocuments(at url: URL) -> [(document: Document, url: URL)] {
        let path = ProjectFiles.canonicalURL(url).path
        return NSDocumentController.shared.documents.compactMap { document in
            guard let document = document as? Document, let file = document.fileURL.map(ProjectFiles.canonicalURL),
                  ProjectFiles.path(file.path, isInside: path) else { return nil }
            return (document, file)
        }
    }

    static func moveFile(from old: URL, to new: URL) throws {
        let oldPath = ProjectFiles.canonicalURL(old).path
        let documents = openDocuments(at: old)
        try FileManager.default.moveItem(at: old, to: new)
        let newPath = ProjectFiles.canonicalURL(new).path
        // 标签、标题、语法都跟着 fileURL 的变化更新
        for (document, url) in documents {
            document.fileURL = URL(fileURLWithPath: newPath + url.path.dropFirst(oldPath.count))
        }
    }

    func trashFile(_ url: URL) {
        let documents = Self.openDocuments(at: url).map(\.document)
        // 当前编码存不了的改动：先问要不要存
        if let document = documents.first(where: { $0.unencodableText != nil }) {
            document.canClose { [weak self] shouldClose in
                guard shouldClose else { return }
                Self.closeWithoutSaving(document)
                self?.trashFile(url)
            }
            return
        }
        // 先存盘，从废纸篓放回来时内容是最新的
        Self.save(documents.filter(\.isDocumentEdited)) { [weak self] error in
            guard let self else { return }
            if let error { return self.present(error) }
            // 先关文档再移走：开着的文档会跟着文件进废纸篓，之后自动保存还会再写出来
            let files = documents.compactMap(\.fileURL)
            documents.forEach(Self.closeWithoutSaving)
            do {
                try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            } catch {
                files.forEach { self.openFile($0) }
                self.present(error)
            }
            self.filesDidChange(directories: [url.deletingLastPathComponent().path], needsRescan: false)
        }
    }

    private static func closeWithoutSaving(_ document: Document) {
        if let project = owner(of: document), let id = project.tabID(of: document) {
            project.finishClose(id, discard: true, keepsWindow: true)
        } else {
            document.close()
        }
    }

    private static func save(_ documents: [Document], completion: @escaping (Error?) -> Void) {
        guard let first = documents.first else { return completion(nil) }
        first.autosave(withImplicitCancellability: false) { error in
            DispatchQueue.main.async {
                if let error { completion(error) } else { save(Array(documents.dropFirst()), completion: completion) }
            }
        }
    }

    private func present(_ error: Error) {
        guard let window else { return }
        presentError(error, modalFor: window, delegate: nil, didPresent: nil, contextInfo: nil)
    }
}
