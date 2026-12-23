import Foundation

/// 随应用附带的配色主题（Themes/*.json，与用户主题同格式）
public enum BuiltInThemes {
    /// 显示顺序：深色在前，浅色在后；文件名即主题标识
    public static let order = [
        "flax-graphite-dark", "flax-bloom-dark",
        "one-dark", "dracula", "monokai", "nord", "tokyo-night", "gruvbox-dark", "catppuccin-mocha", "solarized-dark", "github-dark",
        "flax-graphite-light", "flax-bloom-light",
        "github-light", "solarized-light", "one-light", "catppuccin-latte", "classic-light",
    ]

    public static var directory: URL? { Bundle.module.url(forResource: "Themes", withExtension: nil) }

    /// 按顺序读取；读不出的跳过
    public static func load() -> [(id: String, file: ThemeFile)] {
        guard let directory else { return [] }
        return order.compactMap { id in
            guard let data = try? Data(contentsOf: directory.appendingPathComponent(id + ".json")),
                  let file = try? ThemeFile.decode(data) else { return nil }
            return (id, file)
        }
    }
}
