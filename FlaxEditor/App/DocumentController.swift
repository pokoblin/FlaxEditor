import AppKit

/// 文件夹走项目窗口；项目文件夹内的文件在对应项目窗口中打开
final class DocumentController: NSDocumentController {
    override func openDocument(withContentsOf url: URL, display displayDocument: Bool,
                               completionHandler: @escaping (NSDocument?, Bool, Error?) -> Void) {
        // 命令行工具 flax 递过来的请求，不是要编辑的文件
        if CommandLineTool.handle(url) {
            completionHandler(nil, false, CocoaError(.userCancelled))
            return
        }
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
            ProjectWindowController.open(folder: url)
            completionHandler(nil, false, CocoaError(.userCancelled))
            return
        }
        guard displayDocument, let project = ProjectWindowController.project(containing: url) else {
            return super.openDocument(withContentsOf: url, display: displayDocument) { document, wasOpen, error in
                // 只在分屏里打开过的文档没有窗口：这次要显示就给它建窗口
                if displayDocument, wasOpen, let document = document as? Document, document.windowControllers.isEmpty,
                   ProjectWindowController.owner(of: document) == nil {
                    document.makeWindowControllers()
                    document.showWindows()
                }
                completionHandler(document, wasOpen, error)
            }
        }
        super.openDocument(withContentsOf: url, display: false) { document, wasOpen, error in
            if let document = document as? Document { project.show(document) }
            completionHandler(document, wasOpen, error)
        }
    }

    /// 全部保存也算手动保存，要格式化和整理。系统的 saveAllDocuments 对支持自动保存的文档走自动保存，
    /// 用它做动作的菜单项还会被系统隐藏（快捷键也跟着失效），所以另起一个动作，逐个执行 ⌘S
    @objc func saveAllEdited(_ sender: Any?) {
        for document in documents where document.isDocumentEdited { document.save(sender) }
    }

    /// 退出前逐个询问：不再等格式化命令，正等着的保存马上完成
    override func reviewUnsavedDocuments(withAlertTitle title: String?, cancellable: Bool, delegate: Any?,
                                         didReviewAllSelector: Selector?, contextInfo: UnsafeMutableRawPointer?) {
        flushFormatting()
        super.reviewUnsavedDocuments(withAlertTitle: title, cancellable: cancellable, delegate: delegate,
                                     didReviewAllSelector: didReviewAllSelector, contextInfo: contextInfo)
    }

    func flushFormatting() {
        for case let document as Document in documents { document.flushFormatting() }
    }

    @objc func openFolder(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = String(localized: "Open")
        panel.message = String(localized: "Choose a folder to open as a project")
        panel.begin { response in
            guard response == .OK else { return }
            panel.urls.forEach { ProjectWindowController.open(folder: $0) }
        }
    }
}
