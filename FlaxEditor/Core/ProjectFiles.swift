import Foundation

/// 目录中的一项
nonisolated struct FileEntry: Equatable {
    let url: URL
    let name: String
    let isDirectory: Bool
}

/// 项目目录扫描：忽略规则、排序、列目录、递归列出全部文件
nonisolated enum ProjectFiles {
    /// 侧栏、快速打开、文件夹内搜索都会跳过的名称
    static let ignoredNames: Set<String> = [
        ".git", ".svn", ".hg", ".DS_Store",
        "node_modules", "build", "DerivedData", ".build", ".swiftpm",
        "Pods", "xcuserdata", ".idea", ".vscode-test", "__pycache__",
    ]

    static func isIgnored(name: String) -> Bool {
        ignoredNames.contains(name)
    }

    /// 目录在前，再按 Finder 规则排序名称
    static func sorted(_ entries: [FileEntry]) -> [FileEntry] {
        entries.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory { return lhs.isDirectory }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    /// 列出目录的直接子项（已过滤、已排序）
    static func contents(of directory: URL) -> [FileEntry] {
        let keys: [URLResourceKey] = [.isDirectoryKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: keys, options: []
        ) else { return [] }
        let entries = urls.compactMap { url -> FileEntry? in
            let name = url.lastPathComponent
            guard !isIgnored(name: name) else { return nil }
            let isDirectory = (try? url.resourceValues(forKeys: Set(keys)))?.isDirectory ?? false
            return FileEntry(url: url, name: name, isDirectory: isDirectory)
        }
        return sorted(entries)
    }

    /// 递归列出全部文件，返回相对 root 的路径（用 / 分隔）
    static func allFiles(in root: URL, limit: Int = 50_000, isCancelled: () -> Bool = { false }) -> [String] {
        let rootPath = root.path.hasSuffix("/") ? root.path : root.path + "/"
        guard let enumerator = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isDirectoryKey], options: []
        ) else { return [] }

        var result: [String] = []
        while let url = enumerator.nextObject() as? URL {
            if result.count >= limit || isCancelled() { break }
            if isIgnored(name: url.lastPathComponent) {
                enumerator.skipDescendants()
                continue
            }
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true { continue }
            let path = url.path
            guard path.hasPrefix(rootPath) else { continue }
            result.append(String(path.dropFirst(rootPath.count)))
        }
        return result
    }

    /// 规范化的真实路径（解析符号链接，保留 /private 前缀，与 FSEvents、目录枚举给出的路径一致）
    static func canonicalURL(_ url: URL) -> URL {
        let standardized = url.standardizedFileURL
        guard let resolved = realpath(standardized.path, nil) else { return standardized }
        defer { free(resolved) }
        return URL(fileURLWithPath: String(cString: resolved), isDirectory: standardized.hasDirectoryPath)
    }

    /// child 是否位于 root 之内（含 root 自身）
    static func path(_ child: String, isInside root: String) -> Bool {
        child == root || child.hasPrefix(root.hasSuffix("/") ? root : root + "/")
    }
}
