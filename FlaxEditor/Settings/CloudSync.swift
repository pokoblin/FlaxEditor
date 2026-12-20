import AppKit
import EditorCore
import os

/// iCloud Drive 里的 FlaxEditor 文件夹。App 没有 iCloud 容器（ad-hoc 签名拿不到 entitlement），
/// 直接读写 ~/Library/Mobile Documents/com~apple~CloudDocs，由系统的 iCloud Drive 负责同步
enum ICloudDrive {
    static var root: URL {
        // 测试用：启动参数 -FlaxICloudDriveRoot <文件夹> 换成本地文件夹，模拟两台 Mac 共用一个 iCloud Drive
        if let path = UserDefaults.standard.string(forKey: "FlaxICloudDriveRoot") {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
    }

    /// 这台 Mac 打开了 iCloud Drive
    static var isAvailable: Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    static var folder: URL { root.appendingPathComponent("FlaxEditor", isDirectory: true) }
    static var settingsFile: URL { folder.appendingPathComponent("Settings.json") }
    static var draftsFolder: URL { folder.appendingPathComponent("Drafts", isDirectory: true) }

    /// 「优化 Mac 储存空间」会把文件换成 .xxx.icloud 占位：请求下载，下载完文件夹监视会再触发
    static func requestDownloadIfEvicted(_ url: URL) -> Bool {
        let placeholder = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).icloud")
        guard !FileManager.default.fileExists(atPath: url.path),
              FileManager.default.fileExists(atPath: placeholder.path) else { return false }
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        return true
    }
}

// MARK: - 设置同步

/// 设置同步：本机设置（偏好、快捷键、自定义主题 / 语法 / 片段文件）整份写到 iCloud Drive/FlaxEditor/Settings.json，
/// 其他 Mac 读到更新就整份套用。按内容摘要判断哪边改过，两边都改过时较新的为准
final class SettingsSyncController {
    static let shared = SettingsSyncController()

    private enum Key {
        static let enabled = "syncsSettingsViaICloudDrive"
        static let lastSynced = "settingsSync.lastSyncedDigest"
        static let lastLocal = "settingsSync.lastLocalDigest"
        static let localChangedAt = "settingsSync.localChangedAt"
        static let lastSyncDate = "settingsSync.lastSyncDate"
        /// 上次同步完成时的主题 / 语法 / 片段文件（判断别的 Mac 删了哪些）
        static let lastSyncedFiles = "settingsSync.lastSyncedFiles"
    }

    private let defaults = UserDefaults.standard
    private let log = Logger(subsystem: "FlaxEditor", category: "SettingsSync")
    private var observers: [NSObjectProtocol] = []
    private var folderSource: DispatchSourceFileSystemObject?
    private var timer: Timer?
    private var pending: DispatchWorkItem?
    private var isSyncing = false

    /// 上次同步出错的原因（设置面板显示）
    private(set) var lastError: String?
    var lastSyncDate: Date? { defaults.object(forKey: Key.lastSyncDate) as? Date }

    var isEnabled: Bool {
        get { defaults.bool(forKey: Key.enabled) }
        set {
            guard newValue != isEnabled else { return }
            defaults.set(newValue, forKey: Key.enabled)
            if newValue {
                // 重新打开时按「第一次」处理：加入云端已有的设置
                defaults.removeObject(forKey: Key.lastSynced)
                start()
            } else {
                stop()
            }
        }
    }

    func start() {
        guard isEnabled, ICloudDrive.isAvailable, observers.isEmpty else { return }
        let center = NotificationCenter.default
        // 同步自己写偏好（含套用云端设置）时也会发通知：那时不再排队
        // 观察者都在主队列上回调
        let schedule: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isSyncing else { return }
                self.scheduleSync()
            }
        }
        // 窗口位置、查找历史等也会写偏好：只有参与同步的偏好真的变了才排队
        preferenceSnapshot = currentPreferenceSnapshot()
        let preferencesChanged: @Sendable (Notification) -> Void = { [weak self] notification in
            MainActor.assumeIsolated {
                guard let self, !self.isSyncing else { return }
                let snapshot = self.currentPreferenceSnapshot()
                guard !snapshot.isEqual(self.preferenceSnapshot) else { return }
                self.preferenceSnapshot = snapshot
                self.scheduleSync()
            }
        }
        observers = [
            center.addObserver(forName: UserDefaults.didChangeNotification, object: defaults, queue: .main, using: preferencesChanged),
            center.addObserver(forName: .shortcutsDidChange, object: nil, queue: .main, using: schedule),
            center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.sync() } },
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.sync() } },
        ]
        // 主题 / 语法 / 片段文件改动不发通知：定时补一次
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.sync() } }
        watchFolder()
        sync()
    }

    func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        timer?.invalidate()
        timer = nil
        folderSource?.cancel()
        folderSource = nil
        pending?.cancel()
        pending = nil
    }

    private var preferenceSnapshot: NSDictionary = [:]

    private func currentPreferenceSnapshot() -> NSDictionary {
        var values: [String: Any] = [:]
        for key in SettingsTransfer.schema.keys { values[key] = defaults.object(forKey: key) }
        values[EditorSettings.Key.followsSystemAppearance] = defaults.object(forKey: EditorSettings.Key.followsSystemAppearance)
        return values as NSDictionary
    }

    private func scheduleSync(after delay: TimeInterval = 2) {
        pending?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.sync() }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    /// 别的 Mac 写入后 iCloud Drive 会替换文件夹里的文件
    private func watchFolder() {
        try? FileManager.default.createDirectory(at: ICloudDrive.folder, withIntermediateDirectories: true)
        let fd = open(ICloudDrive.folder.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        source.setEventHandler { [weak self] in self?.scheduleSync(after: 1) }
        source.setCancelHandler { close(fd) }
        source.resume()
        folderSource = source
    }

    /// 比较本机和云端，按需上传或下载（主线程）
    func sync() {
        guard isEnabled, ICloudDrive.isAvailable, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        pending?.cancel()

        let archive = SettingsTransfer.makeArchive(includingFiles: true)
        let local = SettingsSync.digest(of: archive)
        if local != defaults.string(forKey: Key.lastLocal) {
            defaults.set(local, forKey: Key.lastLocal)
            defaults.set(Date(), forKey: Key.localChangedAt)
        }

        let url = ICloudDrive.settingsFile
        if ICloudDrive.requestDownloadIfEvicted(url) { return }
        var remoteData: Data?
        var remote: SettingsArchive.ImportResult?
        do {
            if let data = try coordinatedRead(url) {
                remoteData = data
                remote = try SettingsArchive.decode(data, schema: SettingsTransfer.schema)
            }
        } catch {
            // 读不了（没授权访问 iCloud Drive、文件损坏或来自更新的版本）：不覆盖云端
            return fail(error)
        }

        let remoteDigest = remote.map { SettingsSync.digest(of: $0.archive) }
        let action = SettingsSync.decide(local: local, remote: remoteDigest,
                                         lastSynced: defaults.string(forKey: Key.lastSynced),
                                         localChangedAt: defaults.object(forKey: Key.localChangedAt) as? Date,
                                         remoteChangedAt: remote?.exportedAt)
        do {
            switch action {
            case .none:
                if defaults.string(forKey: Key.lastSynced) != local { defaults.set(local, forKey: Key.lastSynced) }
                let files = archive.files.keys.sorted()
                if defaults.stringArray(forKey: Key.lastSyncedFiles) != files { defaults.set(files, forKey: Key.lastSyncedFiles) }
                lastError = nil
                return
            case .upload:
                try FileManager.default.createDirectory(at: ICloudDrive.folder, withIntermediateDirectories: true)
                try coordinatedWrite(archive.encoded(), to: url)
                defaults.set(local, forKey: Key.lastSynced)
                defaults.set(archive.files.keys.sorted(), forKey: Key.lastSyncedFiles)
                log.info("uploaded settings")
            case .download:
                guard let remoteData, let remoteDigest, let remote else { return }
                // 上次同步时两边都有、现在云端没有的文件是别的 Mac 删掉的：本机也删，免得又被传回去
                let previous = Set(defaults.stringArray(forKey: Key.lastSyncedFiles) ?? [])
                try SettingsTransfer.apply(remoteData, mirroring: true, removingFiles: previous.subtracting(remote.archive.files.keys))
                defaults.set(remoteDigest, forKey: Key.lastSynced)
                defaults.set(remote.archive.files.keys.sorted(), forKey: Key.lastSyncedFiles)
                // 套用后的本机设置算作已知状态；本机多出的文件（云端没有）下次会补传上去
                defaults.set(SettingsSync.digest(of: SettingsTransfer.makeArchive(includingFiles: true)), forKey: Key.lastLocal)
                log.info("applied settings from iCloud Drive")
            }
            defaults.set(Date(), forKey: Key.lastSyncDate)
            lastError = nil
        } catch {
            fail(error)
        }
    }

    private func fail(_ error: Error) {
        lastError = (error as? SettingsArchive.ImportError)?.description ?? error.localizedDescription
        log.error("settings sync failed: \(error.localizedDescription, privacy: .public)")
    }

    private func coordinatedRead(_ url: URL) throws -> Data? {
        var result: Result<Data?, Error> = .success(nil)
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &coordinationError) { url in
            guard FileManager.default.fileExists(atPath: url.path) else { return }
            result = Result { try Data(contentsOf: url) }
        }
        if let coordinationError, (coordinationError.domain, coordinationError.code) != (NSCocoaErrorDomain, NSFileReadNoSuchFileError) {
            throw coordinationError
        }
        return try result.get()
    }

    private func coordinatedWrite(_ data: Data, to url: URL) throws {
        var result: Result<Void, Error> = .success(())
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { url in
            result = Result { try data.write(to: url, options: .atomic) }
        }
        if let coordinationError { throw coordinationError }
        try result.get()
    }
}

// MARK: - 草稿

/// 设置选了草稿时，关闭没保存过的新文档不再询问，存进 iCloud Drive/FlaxEditor/Drafts（同 macOS 对 iCloud 文稿 App 的草稿处理）
enum DraftStore {
    /// 设置「关闭未命名文档时」选了存成草稿
    static var isEnabled: Bool { EditorSettings.shared.untitledCloseBehavior == .saveDraft }

    /// 这份文档关闭时可以存成草稿：开着、iCloud Drive 可用、未命名、改过且不全是空白
    static func canSave(_ document: Document) -> Bool {
        isEnabled && ICloudDrive.isAvailable && document.fileURL == nil && document.isDocumentEdited
            && !document.textStorage.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 以第一行文字命名，按语法取扩展名，保存后文档指向草稿文件
    static func save(_ document: Document, completion: @escaping (Bool) -> Void) {
        let folder = ICloudDrive.draftsFolder
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            return completion(false)
        }
        let existing = Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
        let base = DraftNaming.baseName(from: document.textStorage.string, fallback: String(localized: "Untitled"))
        let ext = document.syntax?.extensions.min { ($0.count, $0) < ($1.count, $1) } ?? "txt"
        let url = folder.appendingPathComponent(DraftNaming.uniqueFileName(base: base, extension: ext, existing: existing))
        let type = document.fileType ?? NSDocumentController.shared.defaultType ?? "public.plain-text"
        document.save(to: url, ofType: type, for: .saveAsOperation) { error in
            completion(error == nil)
        }
    }
}
