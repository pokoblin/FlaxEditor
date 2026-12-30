import AppKit
import EditorCore

/// 设置导出 / 导入 / 恢复默认
enum SettingsTransfer {
    typealias Kind = SettingsArchive.ValueKind
    private typealias Key = EditorSettings.Key

    /// 参与导出导入（也是 iCloud 同步）的偏好字段及类型（窗口状态、查找选项、历史记录不算设置，不导出；
    /// 更新设置 SU* 由每台 Mac 自己决定，也不在这里；格式化命令会被执行，单独处理，见 SettingsArchive.Formatting）
    static let schema: [String: Kind] = [
        Key.theme: .string, Key.fontName: .string, Key.fontSize: .number, Key.fontWeight: .integer,
        Key.lineHeight: .number, Key.tabWidth: .integer, Key.insertsSpaces: .bool, Key.detectsIndentation: .bool, Key.usesEditorConfig: .bool,
        Key.wrapsLines: .bool, Key.showsLineNumbers: .bool, Key.showsGitChanges: .bool, Key.showsGitStatus: .bool, Key.highlightsCurrentLine: .bool,
        Key.showsInvisibles: .bool, Key.marksHiddenCharacters: .bool, Key.showsIndentGuides: .bool, Key.showsStickyScroll: .bool, Key.typewriterScrolling: .bool, Key.dimsOtherParagraphs: .bool, Key.keepsDailySnapshots: .bool, Key.reflowWidth: .integer, Key.showsStatistics: .bool, Key.statisticsMetric: .string, Key.smartIndent: .bool, Key.continuesMarkdownLists: .bool, Key.autoPairBrackets: .bool, Key.surroundSelection: .bool,
        Key.trimsTrailingWhitespace: .bool, Key.ensuresFinalNewline: .bool,
        Key.followsSystemAppearance: .bool, Key.lightTheme: .string, Key.darkTheme: .string,
        Key.launchBehavior: .string, Key.closesWindowWithLastTab: .bool, Key.untitledCloseBehavior: .string,
        Key.newDocumentEncoding: .integer, Key.newDocumentEncodingName: .string, Key.newDocumentLineEnding: .integer, Key.prefersGB18030: .bool,
        Key.extensionOverrides: .stringMap,
        Key.completionEnabled: .bool, Key.completionMinPrefix: .integer, Key.completionAcceptsReturn: .bool,
        Key.completionInStringsAndComments: .bool,
        Key.highlightsSelectionInstances: .bool, Key.selectionInstancePartial: .bool,
        Key.selectionInstanceMinLength: .integer, Key.selectionInstanceDelay: .number,
        Key.selectionInstanceCaseSensitive: .bool, Key.usesTreeSitter: .bool,
        Key.markdownLoadsRemoteImages: .bool,
        ProjectWindowController.previewTabsKey: .bool, "fontPickerMonospacedOnly": .bool,
    ]

    private static var supportDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FlaxEditor", isDirectory: true)
    }

    // MARK: 导出

    /// includingFormatting：带上格式化命令（只有导出文件时；同步不带）
    static func makeArchive(includingFiles: Bool, includingFormatting: Bool = false) -> SettingsArchive {
        let defaults = UserDefaults.standard
        var preferences: [String: SettingsArchive.Value] = [:]
        // 跟随系统外观时当前主题是按亮暗派生的：不放进归档，否则一亮一暗两台 Mac 的同步会来回覆盖
        let followsSystem = defaults.bool(forKey: Key.followsSystemAppearance)
        for (key, kind) in schema where !(followsSystem && key == Key.theme) {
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
        let settings = EditorSettings.shared
        let formatting = includingFormatting && (settings.formatsOnSave || !settings.formatCommands.isEmpty)
            ? SettingsArchive.Formatting(onSave: settings.formatsOnSave, commands: settings.formatCommands) : nil
        return SettingsArchive(preferences: preferences, shortcuts: ShortcutManager.shared.overrides.storage,
                               theme: followsSystem ? nil : EditorSettings.shared.theme.name, files: files,
                               appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                               formatting: formatting)
    }

    static func export(from window: NSWindow?) {
        let panel = NSSavePanel()
        panel.title = String(localized: "Export Settings")
        panel.nameFieldStringValue = String(localized: "FlaxEditor Settings.json")
        panel.allowedContentTypes = [.json]
        let include = NSButton(checkboxWithTitle: String(localized: "Include custom theme, syntax and snippet files"), target: nil, action: nil)
        include.state = .on
        let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 36))
        include.frame.origin = NSPoint(x: 16, y: 9)
        include.sizeToFit()
        accessory.addSubview(include)
        panel.accessoryView = accessory
        let completion: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                let data = try makeArchive(includingFiles: include.state == .on, includingFormatting: true).encoded()
                try data.write(to: url, options: .atomic)
            } catch {
                showAlert(String(localized: "Couldn’t Export"), error.localizedDescription, in: window)
            }
        }
        if let window { panel.beginSheetModal(for: window, completionHandler: completion) } else { completion(panel.runModal()) }
    }

    // MARK: 导入

    static func importSettings(into window: NSWindow?) {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Import Settings")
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
            let data = try Data(contentsOf: url)
            let formatting = try SettingsArchive.decode(data, schema: schema).archive.formatting
            confirmFormatting(formatting, in: window) { importsFormatting in
                importData(data, importsFormatting: importsFormatting, window: window)
            }
        } catch {
            showImportError(error, in: window)
        }
    }

    /// 文件里有本机没有的格式化命令时先列出来让用户确认；不确认就不导入这部分
    private static func confirmFormatting(_ formatting: SettingsArchive.Formatting?, in window: NSWindow?, completion: @escaping (Bool) -> Void) {
        guard let formatting else { return completion(false) }
        let current = EditorSettings.shared.formatCommands
        let new = formatting.commands.filter { current[$0.key] != $0.value }.sorted { $0.key < $1.key }
        // 没有新命令，也不会让已有的命令开始自动运行：不用问
        guard !new.isEmpty || (formatting.onSave && !EditorSettings.shared.formatsOnSave && !current.isEmpty) else { return completion(true) }

        let alert = NSAlert()
        alert.messageText = String(localized: "Import format commands too?")
        alert.informativeText = String(localized: "These commands will run on this Mac when you format or save a file. Import them only if you trust where the settings file came from.")
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 420, height: 110))
        text.isEditable = false
        text.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        text.string = (new.isEmpty ? current.sorted { $0.key < $1.key } : new).map { "\($0.key): \($0.value)" }.joined(separator: "\n")
        text.autoresizingMask = [.width]
        let scroll = NSScrollView(frame: text.frame)
        scroll.borderType = .bezelBorder
        scroll.hasVerticalScroller = true
        scroll.documentView = text
        alert.accessoryView = scroll
        alert.addButton(withTitle: String(localized: "Don’t Import Commands"))
        alert.addButton(withTitle: String(localized: "Import Commands"))
        let handler: (NSApplication.ModalResponse) -> Void = { response in
            // 等这个面板收起再继续，后面还要弹结果
            DispatchQueue.main.async { completion(response == .alertSecondButtonReturn) }
        }
        if let window { alert.beginSheetModal(for: window, completionHandler: handler) } else { handler(alert.runModal()) }
    }

    private static func importData(_ data: Data, importsFormatting: Bool, window: NSWindow?) {
        do {
            let summary = try apply(data, importsFormatting: importsFormatting)
            showAlert(String(localized: "Settings Imported"), summary, in: window)
        } catch {
            showImportError(error, in: window)
        }
    }

    private static func showImportError(_ error: Error, in window: NSWindow?) {
        showAlert(String(localized: "Couldn’t Import"), (error as? SettingsArchive.ImportError)?.description ?? error.localizedDescription, in: window)
    }

    /// 应用导入的设置，返回给用户看的摘要。
    /// mirroring：同步时让本机与之一致，文件里没有的偏好恢复默认（文件只增不删）。
    /// importsFormatting：用户确认过，连格式化命令一起导入（同步时总是不导入）。
    /// removingFiles：上次同步时还有、这份归档里已没有的文件（别的 Mac 删了），本机也删掉
    @discardableResult
    static func apply(_ data: Data, mirroring: Bool = false, importsFormatting: Bool = false, removingFiles: Set<String> = []) throws -> String {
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
        var removed = 0
        for path in removingFiles.sorted() where archive.files[path] == nil && SettingsArchive.isAllowedFilePath(path) {
            if (try? FileManager.default.removeItem(at: supportDirectory.appendingPathComponent(path))) != nil { removed += 1 }
        }
        if written > 0 || removed > 0 {
            ThemeStore.shared.reload()
            SyntaxStore.shared.reload()
        }

        if mirroring {
            for key in schema.keys where archive.preferences[key] == nil { defaults.removeObject(forKey: key) }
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
        // 旧版导出的只有按下标记的新文档编码：让它生效
        if archive.preferences[Key.newDocumentEncoding] != nil, archive.preferences[Key.newDocumentEncodingName] == nil {
            defaults.removeObject(forKey: Key.newDocumentEncodingName)
        }
        if archive.preferences[EditorSettings.Key.theme] == nil, let theme = archive.theme {
            defaults.set(theme, forKey: EditorSettings.Key.theme)
        }
        // 旧归档只写了主题、没写是否跟随系统：照它的主题显示，不被「跟随系统」的默认值盖住
        if archive.preferences[Key.theme] != nil || archive.theme != nil, archive.preferences[Key.followsSystemAppearance] == nil {
            defaults.set(false, forKey: Key.followsSystemAppearance)
        }
        if importsFormatting, let formatting = archive.formatting {
            let commands = (defaults.dictionary(forKey: Key.formatCommands) as? [String: String] ?? [:]).merging(formatting.commands) { $1 }
            defaults.set(commands, forKey: Key.formatCommands)
            defaults.set(formatting.onSave, forKey: Key.formatsOnSave)
        }
        if archive.preferences[EditorSettings.Key.extensionOverrides] != nil { SyntaxStore.shared.reload() }
        ShortcutManager.shared.replace(with: archive.shortcuts)
        EditorSettings.shared.reloadFromDefaults()

        var lines = [String(localized: "\(archive.preferences.count) preferences, \(archive.shortcuts.count) custom shortcuts")]
        if written > 0 { lines.append(String(localized: "Wrote \(written) theme / syntax / snippet files (files with the same name were replaced)")) }
        if !failed.isEmpty {
            let names = ListFormatter.localizedString(byJoining: failed)
            lines.append(String(localized: "Couldn’t write: \(names)"))
        }
        if !result.skipped.isEmpty {
            let shown = ListFormatter.localizedString(byJoining: Array(result.skipped.prefix(8)))
            let count = result.skipped.count
            lines.append(count > 8 ? String(localized: "Skipped \(count) unknown or invalid items: \(shown), and more") : String(localized: "Skipped \(count) unknown or invalid items: \(shown)"))
        }
        if let version = archive.appVersion { lines.append(String(localized: "Exported from FlaxEditor \(version)")) }
        return lines.joined(separator: "\n")
    }

    // MARK: 恢复默认

    static func confirmResetToDefaults(in window: NSWindow?) {
        let alert = NSAlert()
        alert.messageText = String(localized: "Restore all settings to their defaults?")
        alert.informativeText = String(localized: "Fonts, themes, editing options and custom shortcuts will be reset. Your custom theme, syntax and snippet files won’t be deleted.")
        alert.addButton(withTitle: String(localized: "Restore Defaults"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        let handler: (NSApplication.ModalResponse) -> Void = { response in
            if response == .alertFirstButtonReturn { resetToDefaults() }
        }
        if let window { alert.beginSheetModal(for: window, completionHandler: handler) } else { handler(alert.runModal()) }
    }

    static func resetToDefaults() {
        let defaults = UserDefaults.standard
        for key in Array(schema.keys) + [Key.formatsOnSave, Key.formatCommands] { defaults.removeObject(forKey: key) }
        EditorSettings.shared.useThemeDefaults(.flaxBloom)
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
