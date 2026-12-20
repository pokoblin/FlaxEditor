import AppKit
import Sparkle

extension Notification.Name {
    /// 检查更新结束（上次检查时间变了）或更新设置改动
    nonisolated static let updateStatusDidChange = Notification.Name("FlaxUpdateStatusDidChange")
}

/// 自动升级（Sparkle 2）：feed 是 GitHub 最新正式 Release 里的 appcast.xml，地址和公钥见 Info.plist 的 SU* 键。
/// 只有正式 bundle id 的 Release 构建才启动更新器，免得 Debug 构建和测试副本把自己“升级”成正式版；
/// 测试升级流程时可用 `defaults write <bundle id> FlaxUpdaterTesting -bool YES` 让测试副本也启动。
/// 这些设置（SU* 键）只存本机，不参与 iCloud 同步和设置导入导出（SettingsTransfer.schema 里没有它们）
final class UpdateController: NSObject, SPUUpdaterDelegate {
    static let shared = UpdateController()

    private static let releaseBundleIdentifier = "local.flaxeditor.FlaxEditor"
    private static let testingKey = "FlaxUpdaterTesting"

    private var controller: SPUStandardUpdaterController?

    /// 这个构建是否启用了更新器
    var isAvailable: Bool { controller != nil }

    private var updater: SPUUpdater? { controller?.updater }

    override private init() {
        super.init()
        #if DEBUG
        let enabled = false
        #else
        let enabled = Bundle.main.bundleIdentifier == Self.releaseBundleIdentifier
            || UserDefaults.standard.bool(forKey: Self.testingKey)
        #endif
        if enabled {
            controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
        }
    }

    /// 启动后台定期检查（applicationDidFinishLaunching 里调用）
    func start() {
        controller?.startUpdater()
    }

    var canCheckForUpdates: Bool { updater?.canCheckForUpdates ?? false }

    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    var automaticallyChecksForUpdates: Bool {
        get { updater?.automaticallyChecksForUpdates ?? false }
        set {
            updater?.automaticallyChecksForUpdates = newValue
            NotificationCenter.default.post(name: .updateStatusDidChange, object: nil)
        }
    }

    var automaticallyDownloadsUpdates: Bool {
        get { updater?.automaticallyDownloadsUpdates ?? false }
        set {
            updater?.automaticallyDownloadsUpdates = newValue
            NotificationCenter.default.post(name: .updateStatusDidChange, object: nil)
        }
    }

    var lastUpdateCheckDate: Date? { updater?.lastUpdateCheckDate }

    // MARK: SPUUpdaterDelegate

    nonisolated func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
        NotificationCenter.default.post(name: .updateStatusDidChange, object: nil)
    }
}
