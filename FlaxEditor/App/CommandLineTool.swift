import AppKit
import EditorCore

/// 命令行工具 flax：脚本在 App 的 Resources 里，安装时在 /usr/local/bin 建一个指向它的符号链接。
///
/// 脚本把要打开的文件写进临时目录的 .flaxopen 文件，再用 open -a 交给 App（不经过 Apple 事件，不会弹出自动化授权）。
/// 带 --wait 时 App 在旁边写下自己的进程号，等文件都关掉后删掉请求文件，脚本据此结束。
enum CommandLineTool {
    // MARK: 处理请求

    /// 等着关闭的文档：请求文件 → 还没关的文档
    private static var waiting: [URL: Set<ObjectIdentifier>] = [:]
    private static var closeObserver: Any?

    /// 是命令行请求就处理并返回 true
    static func handle(_ url: URL) -> Bool {
        guard url.pathExtension == OpenRequest.fileExtension,
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              (attributes[.ownerAccountID] as? NSNumber)?.uint32Value == getuid(),
              (attributes[.size] as? Int ?? .max) < 1_000_000,
              let request = (try? Data(contentsOf: url)).flatMap(OpenRequest.parse) else { return false }
        if request.waits {
            try? Data("\(getpid())".utf8).write(to: pidFile(for: url))
            waiting[url] = []
            observeClosing()
        } else {
            try? FileManager.default.removeItem(at: url)
        }
        // 文件夹先打开，里面的文件才会进它的项目窗口
        let items = request.items.map { (item: $0, isFolder: isFolder($0.path)) }
        for entry in items where entry.isFolder { ProjectWindowController.open(folder: URL(fileURLWithPath: entry.item.path)) }
        open(items.filter { !$0.isFolder }.map(\.item), request: request.waits ? url : nil)
        return true
    }

    private static func isFolder(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    /// 依次打开；全部打开后，没有要等的文档就马上结束
    private static func open(_ items: [OpenRequest.Item], request: URL?) {
        guard let item = items.first else {
            if let request { finishIfDone(request) }
            return
        }
        NSDocumentController.shared.openDocument(withContentsOf: URL(fileURLWithPath: item.path), display: true) { document, _, error in
            if let document = document as? Document {
                if let line = item.line {
                    document.reveal(GoToLine.location(line: line, column: item.column, in: document.textStorage.string as NSString))
                }
                if let request { waiting[request]?.insert(ObjectIdentifier(document)) }
            } else if let error, (error as? CocoaError)?.code != .userCancelled {
                NSApp.presentError(error)
            }
            open(Array(items.dropFirst()), request: request)
        }
    }

    private static func pidFile(for request: URL) -> URL { request.appendingPathExtension("pid") }

    private static func observeClosing() {
        guard closeObserver == nil else { return }
        closeObserver = NotificationCenter.default.addObserver(forName: .documentWillClose, object: nil, queue: nil) { notification in
            guard let document = notification.object as? Document else { return }
            let id = ObjectIdentifier(document)
            MainActor.assumeIsolated {
                for request in waiting.keys where waiting[request]?.remove(id) != nil { finishIfDone(request) }
            }
        }
    }

    private static func finishIfDone(_ request: URL) {
        guard waiting[request]?.isEmpty == true else { return }
        waiting[request] = nil
        try? FileManager.default.removeItem(at: request)
        try? FileManager.default.removeItem(at: pidFile(for: request))
    }

    // MARK: 安装

    private static let link = "/usr/local/bin/flax"
    private static var script: String? { Bundle.main.path(forResource: "flax", ofType: nil) }

    static var isInstalled: Bool {
        guard let script else { return false }
        return (try? FileManager.default.destinationOfSymbolicLink(atPath: link)) == script
    }

    static func toggleInstallation(in window: NSWindow?) {
        do {
            if isInstalled { try uninstall() } else { try install() }
        } catch let error as CocoaError where error.code == .userCancelled {
            return
        } catch {
            if let window { NSAlert(error: error).beginSheetModal(for: window) } else { NSApp.presentError(error) }
        }
    }

    private static func install() throws {
        guard let script else { throw CocoaError(.fileNoSuchFile) }
        // 从磁盘映像或隔离位置运行时路径是临时的，链接过去很快就失效
        guard !script.hasPrefix("/Volumes/"), !script.contains("/AppTranslocation/") else {
            throw failure(String(localized: "Move FlaxEditor to the Applications folder first"))
        }
        let manager = FileManager.default
        if (try? manager.attributesOfItem(atPath: link)) != nil {
            // 只替换指向（别处的）FlaxEditor 的链接
            guard let target = try? manager.destinationOfSymbolicLink(atPath: link), target.hasSuffix(".app/Contents/Resources/flax") else {
                throw failure(String(localized: "\(link) already exists and belongs to something else"))
            }
        }
        try run("/bin/mkdir -p /usr/local/bin && /bin/ln -sfn \(quoted(script)) \(link)")
    }

    private static func uninstall() throws {
        try run("/bin/rm -f \(link)")
    }

    /// 先直接执行；/usr/local/bin 通常归 root，不行再请系统要管理员授权
    private static func run(_ command: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", command]
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus == 0 { return }

        let literal = command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        var error: NSDictionary?
        NSAppleScript(source: "do shell script \"\(literal)\" with administrator privileges")?.executeAndReturnError(&error)
        guard let error else { return }
        if error[NSAppleScript.errorNumber] as? Int == -128 { throw CocoaError(.userCancelled) }
        throw failure(error[NSAppleScript.errorMessage] as? String ?? command)
    }

    private static func quoted(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func failure(_ message: String) -> Error {
        CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
