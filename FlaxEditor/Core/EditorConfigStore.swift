import AppKit
import EditorCore

/// 读取各级目录的 .editorconfig，并在新建、修改、删除后让打开着的文档更新
final class EditorConfigStore {
    static let shared = EditorConfigStore()
    static let fileName = ".editorconfig"

    /// 分辨文件有没有变过（nil 表示没有这个文件）
    private struct Signature: Equatable {
        let inode: UInt64, size: Int64, seconds: Int, nanoseconds: Int
    }

    private var cache: [String: (signature: Signature?, file: EditorConfigFile?)] = [:]
    /// 路径 → 监视它的 kqueue 源；inode 变了（文件被整个换掉）要重新打开
    private var watches: [String: (inode: UInt64, source: DispatchSourceFileSystemObject)] = [:]
    private var watchUpdateScheduled = false
    private var checkWork: DispatchWorkItem?
    private var wasEnabled = EditorSettings.shared.usesEditorConfig
    /// 正常的 .editorconfig 只有几 KB
    private static let maxSize: Int64 = 1_000_000

    private init() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(settingsDidChange(_:)), name: .editorSettingsDidChange, object: nil)
        center.addObserver(self, selector: #selector(applicationDidBecomeActive(_:)), name: NSApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(documentWillClose(_:)), name: .documentWillClose, object: nil)
    }

    private var documents: [Document] { NSDocumentController.shared.documents.compactMap { $0 as? Document } }

    // MARK: 读取

    /// 对这个文件生效的设置，和一路查过的目录；设置里关掉时为空
    func resolve(_ url: URL) -> (properties: EditorConfigProperties, directories: [String]) {
        guard EditorSettings.shared.usesEditorConfig, url.isFileURL else { return (EditorConfigProperties(), []) }
        return EditorConfigProperties.resolve(path: url.standardizedFileURL.path) { self.load($0) }
    }

    private func load(_ directory: String) -> EditorConfigFile? {
        let path = Self.configPath(in: directory)
        let signature = Self.signature(path)
        if let cached = cache[directory], cached.signature == signature { return cached.file }
        var file: EditorConfigFile?
        if signature != nil, let data = FileManager.default.contents(atPath: path) {
            file = EditorConfigFile(String(decoding: data, as: UTF8.self))
        }
        cache[directory] = (signature, file)
        return file
    }

    private static func configPath(in directory: String) -> String {
        (directory as NSString).appendingPathComponent(fileName)
    }

    /// 只认普通文件（管道之类读起来会卡住）
    private static func signature(_ path: String) -> Signature? {
        var info = stat()
        guard stat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size <= maxSize else { return nil }
        return Signature(inode: info.st_ino, size: info.st_size, seconds: info.st_mtimespec.tv_sec, nanoseconds: info.st_mtimespec.tv_nsec)
    }

    // MARK: 变化

    @objc private func settingsDidChange(_ notification: Notification) {
        guard EditorSettings.shared.usesEditorConfig != wasEnabled else { return }
        wasEnabled.toggle()
        documents.forEach { $0.refreshConventions() }
    }

    /// 没有监视的目录（见 isProtected）里的变化在切回来时补上
    @objc private func applicationDidBecomeActive(_ notification: Notification) {
        checkForChanges()
    }

    @objc private func documentWillClose(_ notification: Notification) {
        setNeedsWatchUpdate()
    }

    /// 查过的 .editorconfig 有变化时更新受影响的文档
    func checkForChanges() {
        let documents = documents
        let changed = Set(documents.flatMap(\.editorConfigDirectories)).filter { directory in
            cache[directory].map { $0.signature != Self.signature(Self.configPath(in: directory)) } ?? true
        }
        for document in documents where document.editorConfigDirectories.contains(where: changed.contains) {
            document.refreshConventions()
        }
        updateWatches()
    }

    private func scheduleCheck() {
        checkWork?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.checkForChanges() }
        checkWork = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: item)
    }

    // MARK: 监视

    func setNeedsWatchUpdate() {
        guard !watchUpdateScheduled else { return }
        watchUpdateScheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.watchUpdateScheduled = false
            self?.updateWatches()
        }
    }

    /// 目录的变化能看出 .editorconfig 新建、删除、被整个换掉；原地改写只有监视文件本身才知道
    private func updateWatches() {
        var wanted: [String: UInt64] = [:]
        let directories = Set(documents.flatMap(\.editorConfigDirectories))
        for directory in directories {
            let config = Self.configPath(in: directory)
            if let signature = Self.signature(config) { wanted[config] = signature.inode }
            var info = stat()
            if !Self.isProtected(directory), stat(directory, &info) == 0 { wanted[directory] = info.st_ino }
        }
        for (path, watch) in watches where wanted[path] != watch.inode {
            watch.source.cancel()
            watches[path] = nil
        }
        for (path, inode) in wanted where watches[path] == nil {
            let descriptor = open(path, O_EVTONLY | O_CLOEXEC)
            guard descriptor >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .extend, .rename, .delete], queue: .main)
            source.setEventHandler { [weak self] in self?.scheduleCheck() }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            watches[path] = (inode, source)
        }
        cache = cache.filter { directories.contains($0.key) }
    }

    /// 访问要系统授权的位置：只为了监视就弹出授权提示不合适，除非已经作为项目打开
    private static func isProtected(_ directory: String) -> Bool {
        let home = NSHomeDirectory()
        let places = ["Documents", "Desktop", "Downloads", "Library/Mobile Documents"].map { "\(home)/\($0)" } + ["/Volumes", "/Network"]
        guard places.contains(where: { directory == $0 || directory.hasPrefix($0 + "/") }) else { return false }
        return ProjectWindowController.project(containing: URL(fileURLWithPath: directory)) == nil
    }
}
