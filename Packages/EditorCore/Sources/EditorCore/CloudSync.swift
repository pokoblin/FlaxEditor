import CryptoKit
import Foundation

/// 经 iCloud Drive 同步设置时的取舍：比较本机、云端和上次同步的内容摘要决定上传还是下载
public enum SettingsSync {
    public enum Action: Equatable {
        case none, upload, download
    }

    /// 设置内容的摘要：不含导出时间、版本号和不同步的格式化命令，同样的设置在不同 Mac 上得到同样的值
    public static func digest(of archive: SettingsArchive) -> String {
        var archive = archive
        archive.appVersion = nil
        archive.formatting = nil
        let data = (try? archive.encoded(exportedAt: Date(timeIntervalSince1970: 0))) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// - Parameters:
    ///   - local: 本机当前设置的摘要
    ///   - remote: 云端文件的摘要；nil 表示云端还没有
    ///   - lastSynced: 上次同步完成时两边一致的摘要；nil 表示本机第一次同步
    ///   - localChangedAt: 本机设置最近一次改动的时间
    ///   - remoteChangedAt: 云端文件的写入时间
    public static func decide(local: String, remote: String?, lastSynced: String?,
                              localChangedAt: Date?, remoteChangedAt: Date?) -> Action {
        guard let remote else { return .upload }
        guard remote != local else { return .none }
        // 第一次打开同步：加入云端已有的设置
        guard let lastSynced else { return .download }
        switch (local != lastSynced, remote != lastSynced) {
        case (false, true): return .download
        case (true, false): return .upload
        case (true, true):
            // 两边都改过：较新的为准
            guard let remoteChangedAt else { return .upload }
            guard let localChangedAt else { return .download }
            return remoteChangedAt > localChangedAt ? .download : .upload
        case (false, false): return .none
        }
    }
}

/// 关闭未保存的新文档时存进草稿文件夹用的文件名
public enum DraftNaming {
    /// 取第一行非空文字作文件名（去掉 Markdown 标题符号和路径字符，最多 40 个字符）；没有文字时用 fallback
    public static func baseName(from text: String, fallback: String) -> String {
        let line = text.split(whereSeparator: \.isNewline)
            .lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
        var name = line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)
        name = String(name.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }.map(Character.init))
        name = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        if name.count > 40 { name = String(name.prefix(40)).trimmingCharacters(in: .whitespaces) }
        while name.hasPrefix(".") { name.removeFirst() }
        return name.isEmpty ? fallback : name
    }

    /// 文件夹里不重名的文件名：name.ext、name 2.ext、name 3.ext…（比较时不分大小写）
    public static func uniqueFileName(base: String, extension ext: String, existing: Set<String>) -> String {
        let taken = Set(existing.map { $0.lowercased() })
        let suffix = ext.isEmpty ? "" : ".\(ext)"
        var candidate = base + suffix
        var index = 2
        while taken.contains(candidate.lowercased()) {
            candidate = "\(base) \(index)\(suffix)"
            index += 1
        }
        return candidate
    }
}
