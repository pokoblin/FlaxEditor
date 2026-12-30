import EditorCore
import Foundation

/// 每日快照（设置里打开后才记）：保存成功后在后台写入 ~/Library/Application Support/FlaxEditor/Snapshots
enum SnapshotStore {
    static let shared: DailySnapshots = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return DailySnapshots(root: base.appendingPathComponent("FlaxEditor/Snapshots", isDirectory: true))
    }()

    private static let queue = DispatchQueue(label: "FlaxEditor.Snapshots", qos: .utility)

    static func documentDidSave(_ document: Document) {
        guard EditorSettings.shared.keepsDailySnapshots, let url = document.fileURL else { return }
        let text = (document.textStorage.string as NSString).copy() as! NSString as String
        let store = shared
        queue.async { try? store.record(text, for: url) }
    }

    /// 文件改名或移动了（另存为时原文件还在，不算）
    static func fileDidMove(from old: URL, to new: URL) {
        let store = shared
        queue.async {
            if !FileManager.default.fileExists(atPath: old.path) { store.move(from: old, to: new) }
        }
    }
}
