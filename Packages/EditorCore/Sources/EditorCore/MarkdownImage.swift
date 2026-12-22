import Foundation

/// 往 Markdown 里插入图片：存放位置、文件名和链接写法
public enum MarkdownImage {
    /// 文档旁边存放图片的文件夹
    public static let folderName = "assets"

    /// 从 directory 到 file 的相对路径（两者都是绝对路径）
    public static func relativePath(from directory: String, to file: String) -> String {
        let base = (directory as NSString).pathComponents
        let target = (file as NSString).pathComponents
        var common = 0
        while common < base.count, common < target.count - 1, base[common] == target[common] { common += 1 }
        return (Array(repeating: "..", count: base.count - common) + target[common...]).joined(separator: "/")
    }

    /// 链接地址里会破坏 Markdown 或 URL 的字符写成百分号编码，中文等照原样
    public static func destination(for path: String) -> String {
        var result = ""
        for scalar in path.unicodeScalars {
            if scalar.value <= 0x20 || scalar.value == 0x7F || "%()<>#?\\\"".unicodeScalars.contains(scalar) {
                result += String(format: "%%%02X", scalar.value)
            } else {
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    public static func link(path: String, alt: String) -> String {
        var escaped = ""
        for character in alt.replacingOccurrences(of: "\n", with: " ") {
            if "[]\\".contains(character) { escaped.append("\\") }
            escaped.append(character)
        }
        return "![\(escaped)](\(destination(for: path)))"
    }

    /// 不和已有文件重名的文件名：image.png、image-2.png…
    public static func uniqueName(_ name: String, exists: (String) -> Bool) -> String {
        guard exists(name) else { return name }
        let stem = (name as NSString).deletingPathExtension
        let suffix = (name as NSString).pathExtension.isEmpty ? "" : "." + (name as NSString).pathExtension
        var number = 2
        while exists("\(stem)-\(number)\(suffix)") { number += 1 }
        return "\(stem)-\(number)\(suffix)"
    }
}
