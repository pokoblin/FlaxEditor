import Foundation

/// 命令行工具 flax 交给 App 的打开请求。
/// 文件内容是一串以 NUL 结尾的字段：标识、wait 或空，然后每个文件三个字段（绝对路径、行、列，行列可以为空）
public struct OpenRequest: Equatable {
    public struct Item: Equatable {
        public var path: String
        public var line: Int?
        public var column: Int?

        public init(path: String, line: Int? = nil, column: Int? = nil) {
            self.path = path
            self.line = line
            self.column = column
        }
    }

    public static let fileExtension = "flaxopen"
    static let signature = "flaxopen 1"

    public var waits: Bool
    public var items: [Item]

    public static func parse(_ data: Data) -> OpenRequest? {
        guard let text = String(data: data, encoding: .utf8), text.hasSuffix("\0") else { return nil }
        let fields = text.dropLast().split(separator: "\0", omittingEmptySubsequences: false).map(String.init)
        guard fields.count >= 5, fields[0] == signature, (fields.count - 2) % 3 == 0 else { return nil }
        let items = stride(from: 2, to: fields.count, by: 3).map {
            Item(path: fields[$0], line: Int(fields[$0 + 1]), column: Int(fields[$0 + 2]))
        }
        guard items.allSatisfy({ $0.path.hasPrefix("/") }) else { return nil }
        return OpenRequest(waits: fields[1] == "wait", items: items)
    }
}
