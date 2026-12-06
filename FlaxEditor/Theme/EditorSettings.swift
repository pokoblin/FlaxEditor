import AppKit

extension Notification.Name {
    static let editorSettingsDidChange = Notification.Name("FlaxEditorSettingsDidChange")
}

/// 全局编辑器设置（UserDefaults 持久化，修改后广播通知）
final class EditorSettings {
    static let shared = EditorSettings()

    private let defaults = UserDefaults.standard

    private init() {
        defaults.register(defaults: [
            Key.theme: Theme.system.name,
            Key.fontSize: 12.0,
            Key.wrapsLines: true,
            Key.showsLineNumbers: true,
            Key.tabWidth: 4,
        ])
    }

    private enum Key {
        static let theme = "theme"
        static let fontSize = "fontSize"
        static let wrapsLines = "wrapsLines"
        static let showsLineNumbers = "showsLineNumbers"
        static let tabWidth = "tabWidth"
    }

    var themeName: String {
        get { defaults.string(forKey: Key.theme) ?? Theme.system.name }
        set { defaults.set(newValue, forKey: Key.theme); notify() }
    }

    var theme: Theme { Theme.all.first { $0.name == themeName } ?? .system }

    static let fontSizeRange: ClosedRange<CGFloat> = 8...36
    static let defaultFontSize: CGFloat = 12

    var fontSize: CGFloat {
        get { CGFloat(defaults.double(forKey: Key.fontSize)) }
        set {
            let clamped = min(max(newValue, Self.fontSizeRange.lowerBound), Self.fontSizeRange.upperBound)
            defaults.set(Double(clamped), forKey: Key.fontSize)
            notify()
        }
    }

    var font: NSFont { .monospacedSystemFont(ofSize: fontSize, weight: .regular) }

    var wrapsLines: Bool {
        get { defaults.bool(forKey: Key.wrapsLines) }
        set { defaults.set(newValue, forKey: Key.wrapsLines); notify() }
    }

    var showsLineNumbers: Bool {
        get { defaults.bool(forKey: Key.showsLineNumbers) }
        set { defaults.set(newValue, forKey: Key.showsLineNumbers); notify() }
    }

    var tabWidth: Int {
        get { max(1, defaults.integer(forKey: Key.tabWidth)) }
        set { defaults.set(newValue, forKey: Key.tabWidth); notify() }
    }

    private func notify() {
        NotificationCenter.default.post(name: .editorSettingsDidChange, object: self)
    }
}
