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
