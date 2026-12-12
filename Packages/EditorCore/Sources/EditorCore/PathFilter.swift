import Foundation

/// 文件夹搜索的文件过滤：逗号分隔的通配符，! 开头的为排除。
///
/// - 不含 / 的模式匹配文件名或路径中的任意一级目录名：`*.swift`、`Tests`
/// - 含 / 的模式匹配整个相对路径，`**` 跨越任意层目录：`Sources/**/*.swift`
/// - 没有包含模式时包含全部文件；排除优先
public struct PathFilter: Equatable, Sendable {
    public let includes: [String]
    public let excludes: [String]

    public init(_ text: String) {
        var includes: [String] = [], excludes: [String] = []
        for part in text.split(separator: ",") {
            var pattern = part.trimmingCharacters(in: .whitespaces)
            let isExclude = pattern.hasPrefix("!")
            if isExclude { pattern.removeFirst() }
            while pattern.hasPrefix("./") { pattern.removeFirst(2) }
            if pattern.hasSuffix("/") { pattern.removeLast() }
            guard !pattern.isEmpty else { continue }
            if isExclude { excludes.append(pattern) } else { includes.append(pattern) }
        }
        self.includes = includes
        self.excludes = excludes
    }

    public var isEmpty: Bool { includes.isEmpty && excludes.isEmpty }

    /// relativePath：相对文件夹的路径，以 / 分隔
    public func accepts(_ relativePath: String) -> Bool {
        if excludes.contains(where: { Self.matches($0, relativePath) }) { return false }
        return includes.isEmpty || includes.contains { Self.matches($0, relativePath) }
    }

    static func matches(_ pattern: String, _ path: String) -> Bool {
        let components = path.split(separator: "/").map(String.init)
        if !pattern.contains("/") {
            return components.contains { glob(pattern, $0) }
        }
        let parts = pattern.split(separator: "/").map(String.init)
        // 模式匹配路径开头的若干级时也算（目录模式匹配其下所有文件）
        return matchParts(parts[...], components[...], allowPrefix: true)
    }

    private static func matchParts(_ pattern: ArraySlice<String>, _ path: ArraySlice<String>, allowPrefix: Bool) -> Bool {
        guard let head = pattern.first else { return path.isEmpty || allowPrefix }
        if head == "**" {
            let rest = pattern.dropFirst()
            var index = path.startIndex
            while true {
                if matchParts(rest, path[index...], allowPrefix: allowPrefix) { return true }
                if index == path.endIndex { return false }
                index += 1
            }
        }
        guard let first = path.first, glob(head, first) else { return false }
        return matchParts(pattern.dropFirst(), path.dropFirst(), allowPrefix: allowPrefix)
    }

    /// 单级通配：* 任意多个字符，? 一个字符，[abc] 字符集
    static func glob(_ pattern: String, _ name: String) -> Bool {
        fnmatch(pattern, name, 0) == 0
    }
}
