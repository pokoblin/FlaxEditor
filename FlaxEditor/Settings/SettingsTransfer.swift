import AppKit
import EditorCore

/// 设置导出 / 导入 / 恢复默认
enum SettingsTransfer {
    typealias Kind = SettingsArchive.ValueKind
    private typealias Key = EditorSettings.Key

    /// 参与导出导入的偏好字段及类型（窗口状态、查找选项、历史记录不算设置，不导出）
    static let schema: [String: Kind] = [
        Key.theme: .string, Key.fontName: .string, Key.fontSize: .number, Key.fontWeight: .integer,
        Key.lineHeight: .number, Key.tabWidth: .integer, Key.insertsSpaces: .bool, Key.detectsIndentation: .bool,
        Key.wrapsLines: .bool, Key.showsLineNumbers: .bool, Key.highlightsCurrentLine: .bool,
        Key.showsInvisibles: .bool, Key.showsIndentGuides: .bool, Key.smartIndent: .bool, Key.autoPairBrackets: .bool,
        Key.trimsTrailingWhitespace: .bool, Key.ensuresFinalNewline: .bool,
        Key.followsSystemAppearance: .bool, Key.lightTheme: .string, Key.darkTheme: .string,
        Key.launchBehavior: .string, Key.closesWindowWithLastTab: .bool,
        Key.newDocumentEncoding: .integer, Key.newDocumentLineEnding: .integer, Key.prefersGB18030: .bool,
        Key.extensionOverrides: .stringMap,
        Key.completionEnabled: .bool, Key.completionMinPrefix: .integer, Key.completionAcceptsReturn: .bool,
        Key.completionInStringsAndComments: .bool,
        Key.highlightsSelectionInstances: .bool, Key.selectionInstancePartial: .bool,
        Key.selectionInstanceMinLength: .integer, Key.selectionInstanceDelay: .number,
        Key.selectionInstanceCaseSensitive: .bool,
        ProjectWindowController.previewTabsKey: .bool, "fontPickerMonospacedOnly": .bool,
    ]

    private static var supportDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FlaxEditor", isDirectory: true)
    }

    // MARK: 导出

    static func makeArchive(includingFiles: Bool) -> SettingsArchive {
        let defaults = UserDefaults.standard
        var preferences: [String: SettingsArchive.Value] = [:]
        for (key, kind) in schema {
            guard let raw = defaults.object(forKey: key) else { continue }
            switch kind {
            case .bool: if let v = raw as? Bool { preferences[key] = .bool(v) }
            case .integer: if let v = raw as? NSNumber { preferences[key] = .integer(v.intValue) }
            case .number: if let v = raw as? NSNumber { preferences[key] = .number(v.doubleValue) }
            case .string: if let v = raw as? String { preferences[key] = .string(v) }
            case .stringMap: if let v = raw as? [String: String] { preferences[key] = .stringMap(v) }
            }
        }
        var files: [String: String] = [:]
        if includingFiles {
            for folder in SettingsArchive.fileFolders {
                let directory = supportDirectory.appendingPathComponent(folder, isDirectory: true)
                let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
                for name in names where name.hasSuffix(".json") && !name.hasPrefix(".") {
                    if let text = try? String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8) {
                        files["\(folder)/\(name)"] = text
                    }
                }
            }
        }
        return SettingsArchive(preferences: preferences, shortcuts: ShortcutManager.shared.overrides.storage,
                               theme: EditorSettings.shared.theme.name, files: files,
                               appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
    }

    static func export(from window: NSWindow?) {
        let panel = NSSavePanel()
        panel.title = "导出设置"
        panel.nameFieldStringValue = "FlaxEditor 设置.json"
        panel.allowedContentTypes = [.json]
        let include = NSButton(checkboxWithTitle: "一并导出自定义主题、语法和片段文件", target: nil, action: nil)
        include.state = .on
        let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 36))
        include.frame.origin = NSPoint(x: 16, y: 9)
        include.sizeToFit()
        accessory.addSubview(include)
        panel.accessoryView = accessory
        let completion: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                let data = try makeArchive(includingFiles: include.state == .on).encoded()
                try data.write(to: url, options: .atomic)
            } catch {
                showAlert("导出失败", error.localizedDescription, in: window)
            }
        }
        if let window { panel.beginSheetModal(for: window, completionHandler: completion) } else { completion(panel.runModal()) }
    }

    // MARK: 导入

    static func importSettings(into window: NSWindow?) {
        let panel = NSOpenPanel()
        panel.title = "导入设置"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        let completion: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            // 面板收起后再弹结果
            DispatchQueue.main.async { importFile(url, window: window) }
        }
        if let window { panel.beginSheetModal(for: window, completionHandler: completion) } else { completion(panel.runModal()) }
    }

    static func importFile(_ url: URL, window: NSWindow?) {
        do {
            let summary = try apply(Data(contentsOf: url))
            showAlert("已导入设置", summary, in: window)
        } catch let error as SettingsArchive.ImportError {
            showAlert("无法导入", error.description, in: window)
        } catch {
            showAlert("无法导入", error.localizedDescription, in: window)
        }
    }

    /// 应用导入的设置，返回给用户看的摘要
    @discardableResult
    static func apply(_ data: Data) throws -> String {
        let result = try SettingsArchive.decode(data, schema: schema)
        let archive = result.archive
        let defaults = UserDefaults.standard

        // 先写文件，主题和语法读进来后再切主题
        var written = 0
        var failed: [String] = []
        for (path, content) in archive.files.sorted(by: { $0.key < $1.key }) {
            let url = supportDirectory.appendingPathComponent(path)
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try content.write(to: url, atomically: true, encoding: .utf8)
                written += 1
            } catch {
                failed.append(path)
            }
        }
        if written > 0 {
            ThemeStore.shared.reload()
            SyntaxStore.shared.reload()
        }

        for (key, value) in archive.preferences {
            switch value {
            case .bool(let v): defaults.set(v, forKey: key)
            case .integer(let v): defaults.set(v, forKey: key)
            case .number(let v): defaults.set(v, forKey: key)
            case .string(let v): defaults.set(v, forKey: key)
            case .stringMap(let v): defaults.set(v, forKey: key)
            }
        }
        if archive.preferences[EditorSettings.Key.theme] == nil, let theme = archive.theme {
            defaults.set(theme, forKey: EditorSettings.Key.theme)
        }
        if archive.preferences[EditorSettings.Key.extensionOverrides] != nil { SyntaxStore.shared.reload() }
        ShortcutManager.shared.replace(with: archive.shortcuts)
        EditorSettings.shared.reloadFromDefaults()

        var lines = ["偏好 \(archive.preferences.count) 项，自定义快捷键 \(archive.shortcuts.count) 个"]
        if written > 0 { lines.append("写入主题 / 语法 / 片段文件 \(written) 个（同名文件已覆盖）") }
        if !failed.isEmpty { lines.append("写入失败：\(failed.joined(separator: "、"))") }
        if !result.skipped.isEmpty {
            let shown = result.skipped.prefix(8).joined(separator: "、")
            lines.append("跳过不认识或格式不对的 \(result.skipped.count) 项：\(shown)\(result.skipped.count > 8 ? " 等" : "")")
        }
        if let version = archive.appVersion { lines.append("导出自 FlaxEditor \(version)") }
        return lines.joined(separator: "\n")
    }

    // MARK: 恢复默认

    static func confirmResetToDefaults(in window: NSWindow?) {
        let alert = NSAlert()
        alert.messageText = "把全部设置恢复为默认？"
        alert.informativeText = "字体、主题、编辑选项和自定义快捷键都会还原。你的自定义主题、语法和片段文件不会删除。"
        alert.addButton(withTitle: "恢复默认")
        alert.addButton(withTitle: "取消")
        let handler: (NSApplication.ModalResponse) -> Void = { response in
            if response == .alertFirstButtonReturn { resetToDefaults() }
        }
        if let window { alert.beginSheetModal(for: window, completionHandler: handler) } else { handler(alert.runModal()) }
    }

    static func resetToDefaults() {
        let defaults = UserDefaults.standard
        for key in schema.keys { defaults.removeObject(forKey: key) }
        SyntaxStore.shared.reload()
        ShortcutManager.shared.resetAll()
        EditorSettings.shared.reloadFromDefaults()
    }

    private static func showAlert(_ title: String, _ message: String, in window: NSWindow?) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        if let window { alert.beginSheetModal(for: window) } else { alert.runModal() }
    }
}
