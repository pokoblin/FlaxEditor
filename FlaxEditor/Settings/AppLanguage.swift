import AppKit

/// 界面语言：跟随系统，或指定本应用的 AppleLanguages（重新启动后生效）
enum AppLanguage {
    /// 支持的语言（按显示顺序），名称用各语言自己的写法
    static let supported: [(code: String, name: String)] = [
        ("en", "English"),
        ("ja", "日本語"),
        ("zh-Hans", "简体中文"),
        ("zh-Hant", "繁體中文"),
        ("ko", "한국어"),
        ("fr", "Français"),
        ("de", "Deutsch"),
        ("es", "Español"),
        ("it", "Italiano"),
        ("pt-BR", "Português (Brasil)"),
        ("ru", "Русский"),
    ]

    private static let key = "AppleLanguages"

    /// 当前选择；空字符串表示跟随系统
    static var selected: String {
        get {
            let domain = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
            return (domain[key] as? [String])?.first.flatMap { code in supported.first { $0.code == code }?.code } ?? ""
        }
        set {
            if newValue.isEmpty {
                UserDefaults.standard.removeObject(forKey: key)
            } else {
                UserDefaults.standard.set([newValue], forKey: key)
            }
        }
    }

    /// 选好后询问是否立即重新启动
    static func confirmRestart(in window: NSWindow?) {
        let alert = NSAlert()
        alert.messageText = String(localized: "The new language will be used after FlaxEditor restarts.")
        alert.addButton(withTitle: String(localized: "Restart Now"))
        alert.addButton(withTitle: String(localized: "Later"))
        let handler: (NSApplication.ModalResponse) -> Void = { response in
            if response == .alertFirstButtonReturn { restart() }
        }
        if let window { alert.beginSheetModal(for: window, completionHandler: handler) } else { handler(alert.runModal()) }
    }

    /// 退出后由一个小脚本等本进程结束再打开应用；退出被取消（如有未保存文档时选了取消）就不会重新打开
    static func restart() {
        let pid = ProcessInfo.processInfo.processIdentifier
        let script = "for i in $(seq 1 300); do kill -0 \(pid) 2>/dev/null || { /usr/bin/open \"$0\"; exit 0; }; sleep 0.2; done"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script, Bundle.main.bundlePath]
        try? process.run()
        NSApp.terminate(nil)
    }
}
