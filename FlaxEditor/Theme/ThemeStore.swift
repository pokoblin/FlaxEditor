import AppKit
import EditorCore

extension Notification.Name {
    /// 用户主题列表变化（导入、复制、删除、编辑、文件夹里的文件改动）
    static let themesDidChange = Notification.Name("FlaxThemesDidChange")
}

/// 用户主题：~/Library/Application Support/FlaxEditor/Themes/*.json，文件夹改动后自动重新读取
final class ThemeStore {
    static let shared = ThemeStore()
    static let userPrefix = "user:"

    private(set) var userThemes: [Theme] = []
    /// 读取失败的文件及原因
    private(set) var errors: [String] = []
    private var watcher: FileWatcher?

    var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FlaxEditor/Themes", isDirectory: true)
    }

    private init() {
        load()
    }

    /// 开始监听主题文件夹（文件夹不存在时先建好）
    func startWatching() {
        guard watcher == nil else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        watcher = FileWatcher(path: directory.path) { [weak self] _, _ in self?.reload() }
    }

    func reload() {
        load()
        NotificationCenter.default.post(name: .themesDidChange, object: self)
        EditorSettings.shared.themesDidReload()
    }

    private func load() {
        let files = ((try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension.lowercased() == "json" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        var themes: [Theme] = []
        var errors: [String] = []
        for url in files {
            do {
                let file = try ThemeFile.decode(Data(contentsOf: url))
                themes.append(Theme(file: file, name: Self.userPrefix + url.lastPathComponent))
            } catch {
                errors.append(String(localized: "\(url.lastPathComponent): couldn’t be read (\(error.localizedDescription))"))
            }
        }
        userThemes = themes
        self.errors = errors
    }

    /// 用户主题对应的文件
    func fileURL(of theme: Theme) -> URL? {
        guard !theme.isBuiltIn else { return nil }
        return directory.appendingPathComponent(String(theme.name.dropFirst(Self.userPrefix.count)))
    }

    /// 保存为用户主题文件，返回主题 name（已存在同名文件时加序号）
    @discardableResult
    func add(_ file: ThemeFile) throws -> String {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var title = file.name
        var url = directory.appendingPathComponent(ThemeFile.fileName(for: title))
        var counter = 2
        let titles = Set(Theme.all.map(\.title))
        while FileManager.default.fileExists(atPath: url.path) || titles.contains(title) {
            title = "\(file.name) \(counter)"
            url = directory.appendingPathComponent(ThemeFile.fileName(for: title))
            counter += 1
        }
        var file = file
        file.name = title
        try file.encoded().write(to: url, options: .atomic)
        reload()
        return Self.userPrefix + url.lastPathComponent
    }

    /// 改写用户主题的某个颜色
    func update(_ theme: Theme, key: String, color: NSColor) throws {
        guard let url = fileURL(of: theme) else { return }
        var file = (try? ThemeFile.decode(Data(contentsOf: url))) ?? theme.file(named: theme.title)
        file.colors[key] = color.hexString
        try file.encoded().write(to: url, options: .atomic)
        reload()
    }

    func delete(_ theme: Theme) throws {
        guard let url = fileURL(of: theme) else { return }
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
        reload()
    }
}
