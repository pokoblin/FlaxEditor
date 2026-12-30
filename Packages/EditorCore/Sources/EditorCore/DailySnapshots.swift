import CryptoKit
import Foundation

/// 每日快照：每个文件每天留一份保存过的内容，只存在本机。
/// 目录结构：根目录 / 文件路径的摘要 / 2026-12-30.txt（UTF-8、换行为 LF），另有 path.txt 记原路径
public struct DailySnapshots: Sendable {
    public struct Snapshot: Equatable, Sendable {
        public let url: URL
        /// 当天零点（本地时区）
        public let day: Date
        public let modified: Date
    }

    /// 只留最近这么多份
    public static let keptDays = 60
    /// 超过这么大的文件不留（字节）
    public static let sizeLimit = 5_000_000

    public let root: URL
    private let calendar: Calendar

    public init(root: URL, calendar: Calendar = .current) {
        self.root = root
        self.calendar = calendar
    }

    /// 某个文件的快照所在的文件夹
    public func directory(for file: URL) -> URL {
        let digest = SHA256.hash(data: Data(file.standardizedFileURL.path.utf8))
        return root.appendingPathComponent(digest.prefix(16).map { String(format: "%02x", $0) }.joined(), isDirectory: true)
    }

    /// 从新到旧
    public func snapshots(of file: URL) -> [Snapshot] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory(for: file), includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return urls.compactMap { url -> Snapshot? in
            guard url.pathExtension == "txt", let day = day(named: url.deletingPathExtension().lastPathComponent) else { return nil }
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? day
            return Snapshot(url: url, day: day, modified: modified)
        }.sorted { $0.day > $1.day }
    }

    /// 记下今天的内容（一天里后来的保存覆盖前面的），并删掉过旧的。内容和上一份相同时不另存
    public func record(_ text: String, for file: URL, now: Date = Date()) throws {
        let data = Data(text.utf8)
        guard !data.isEmpty, data.count <= Self.sizeLimit else { return }
        let directory = directory(for: file), existing = snapshots(of: file), name = name(of: now)
        if let latest = existing.first, latest.url.deletingPathExtension().lastPathComponent != name,
           (try? Data(contentsOf: latest.url)) == data { return }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try Data(file.standardizedFileURL.path.utf8).write(to: directory.appendingPathComponent("path.txt"), options: .atomic)
        try data.write(to: directory.appendingPathComponent(name + ".txt"), options: .atomic)
        for old in snapshots(of: file).dropFirst(Self.keptDays) { try? FileManager.default.removeItem(at: old.url) }
    }

    /// 文件改名或移动后，快照跟过去；新位置已有快照时不动
    public func move(from old: URL, to new: URL) {
        let source = directory(for: old), target = directory(for: new)
        guard source != target, FileManager.default.fileExists(atPath: source.path),
              !FileManager.default.fileExists(atPath: target.path) else { return }
        guard (try? FileManager.default.moveItem(at: source, to: target)) != nil else { return }
        try? Data(new.standardizedFileURL.path.utf8).write(to: target.appendingPathComponent("path.txt"), options: .atomic)
    }

    private func name(of date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private func day(named name: String) -> Date? {
        let parts = name.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, name.count == 10 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}
