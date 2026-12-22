import Foundation

/// 设置导出文件（JSON）：偏好、自定义快捷键、当前主题，可选附带用户主题 / 语法 / 片段文件。
/// 导入时校验格式与版本，偏好按给定的字段表逐项检查类型，认不出或类型不对的跳过
public struct SettingsArchive: Equatable {
    public static let format = "FlaxEditor.settings"
    public static let currentVersion = 1

    /// 偏好字段的值类型
    public enum ValueKind: Sendable {
        case bool, integer, number, string
        /// 字符串 → 字符串的字典（如扩展名映射）
        case stringMap
    }

    public enum Value: Equatable {
        case bool(Bool), integer(Int), number(Double), string(String), stringMap([String: String])
    }

    /// 保存时格式化的设置。命令会在导入的 Mac 上执行，所以单独放：不进 iCloud 同步，导入前要用户确认
    public struct Formatting: Equatable {
        public var onSave: Bool
        /// 语言名 → 命令
        public var commands: [String: String]

        public init(onSave: Bool, commands: [String: String]) {
            self.onSave = onSave
            self.commands = commands
        }
    }

    public var preferences: [String: Value]
    public var shortcuts: [String: String]
    public var theme: String?
    /// 附带的文件：相对路径（如 Themes/My.json）→ 内容
    public var files: [String: String]
    public var appVersion: String?
    public var formatting: Formatting?

    public init(preferences: [String: Value] = [:], shortcuts: [String: String] = [:], theme: String? = nil,
                files: [String: String] = [:], appVersion: String? = nil, formatting: Formatting? = nil) {
        self.preferences = preferences
        self.shortcuts = shortcuts
        self.theme = theme
        self.files = files
        self.appVersion = appVersion
        self.formatting = formatting
    }

    public enum ImportError: Error, Equatable, CustomStringConvertible {
        case notJSON
        case wrongFormat
        case newerVersion(Int)

        public var description: String {
            switch self {
            case .notJSON: return L("The file isn’t valid JSON")
            case .wrongFormat: return L("This isn’t a settings file exported by FlaxEditor")
            case .newerVersion(let version): return L("The settings file comes from a newer version (format %lld). Please update FlaxEditor first.", version)
            }
        }
    }

    /// 允许附带的文件夹（导入时只写进这些子文件夹，文件名不能含路径）
    public static let fileFolders = ["Themes", "Syntaxes", "Snippets", "MultipleReplace"]

    // MARK: 导出

    public func encoded(exportedAt date: Date = Date()) throws -> Data {
        var root: [String: Any] = [
            "format": Self.format,
            "version": Self.currentVersion,
            "exportedAt": ISO8601DateFormatter().string(from: date),
            "preferences": preferences.mapValues { value -> Any in
                switch value {
                case .bool(let v): return v
                case .integer(let v): return v
                case .number(let v): return v
                case .string(let v): return v
                case .stringMap(let v): return v
                }
            },
            "shortcuts": shortcuts,
        ]
        if let theme { root["theme"] = theme }
        if let appVersion { root["appVersion"] = appVersion }
        if !files.isEmpty { root["files"] = files }
        if let formatting { root["formatting"] = ["onSave": formatting.onSave, "commands": formatting.commands] as [String: Any] }
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }

    // MARK: 导入

    public struct ImportResult: Equatable {
        public var archive: SettingsArchive
        /// 跳过的字段（未知或类型不对），给用户看
        public var skipped: [String]
        /// 导出时间（同步时比较新旧用）
        public var exportedAt: Date? = nil
    }

    public static func decode(_ data: Data, schema: [String: ValueKind]) throws -> ImportResult {
        guard let object = try? JSONSerialization.jsonObject(with: data), let root = object as? [String: Any] else {
            throw ImportError.notJSON
        }
        guard root["format"] as? String == format else { throw ImportError.wrongFormat }
        let version = (root["version"] as? NSNumber)?.intValue ?? 0
        guard version >= 1 else { throw ImportError.wrongFormat }
        guard version <= currentVersion else { throw ImportError.newerVersion(version) }

        var archive = SettingsArchive(appVersion: root["appVersion"] as? String)
        var skipped: [String] = []
        for (key, raw) in (root["preferences"] as? [String: Any] ?? [:]).sorted(by: { $0.key < $1.key }) {
            guard let kind = schema[key], let value = convert(raw, to: kind) else {
                skipped.append(key)
                continue
            }
            archive.preferences[key] = value
        }
        for (id, raw) in root["shortcuts"] as? [String: Any] ?? [:] {
            if let text = raw as? String { archive.shortcuts[id] = text } else { skipped.append("shortcuts.\(id)") }
        }
        archive.theme = root["theme"] as? String
        for (path, raw) in root["files"] as? [String: Any] ?? [:] {
            guard let content = raw as? String, isAllowedFilePath(path) else {
                skipped.append("files.\(path)")
                continue
            }
            archive.files[path] = content
        }
        if let raw = root["formatting"] {
            if let map = raw as? [String: Any], case .stringMap(let commands)? = convert(map["commands"] ?? [String: Any](), to: .stringMap) {
                var onSave = false
                if let value = map["onSave"], case .bool(let flag)? = convert(value, to: .bool) { onSave = flag }
                archive.formatting = Formatting(onSave: onSave, commands: commands)
            } else {
                skipped.append("formatting")
            }
        }
        let exportedAt = (root["exportedAt"] as? String).flatMap { ISO8601DateFormatter().date(from: $0) }
        return ImportResult(archive: archive, skipped: skipped.sorted(), exportedAt: exportedAt)
    }

    /// 只接受「文件夹/文件名.json」，文件夹在白名单里，文件名不含路径和上级目录
    public static func isAllowedFilePath(_ path: String) -> Bool {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, fileFolders.contains(String(parts[0])) else { return false }
        let name = String(parts[1])
        return !name.isEmpty && !name.hasPrefix(".") && name.hasSuffix(".json") && !name.contains("\\")
    }

    private static func convert(_ raw: Any, to kind: ValueKind) -> Value? {
        switch kind {
        case .bool:
            // JSON 里的 true/false 是 NSNumber(bool)，数字不能冒充布尔值
            guard let number = raw as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
            return .bool(number.boolValue)
        case .integer:
            guard let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
            let double = number.doubleValue
            guard double.rounded() == double, abs(double) < 1e9 else { return nil }
            return .integer(Int(double))
        case .number:
            guard let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
            return .number(number.doubleValue)
        case .string:
            return (raw as? String).map(Value.string)
        case .stringMap:
            guard let map = raw as? [String: Any] else { return nil }
            var result: [String: String] = [:]
            for (key, value) in map {
                guard let string = value as? String else { return nil }
                result[key] = string
            }
            return .stringMap(result)
        }
    }
}
