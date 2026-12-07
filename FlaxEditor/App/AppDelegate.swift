import AppKit
import EditorCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private let settings = EditorSettings.shared

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make()
        NSApp.windowsMenu = NSApp.mainMenu?.item(withTag: MainMenu.windowMenuTag)?.submenu
        if let menu = NSApp.mainMenu { ShortcutManager.shared.install(on: menu) }
        // 自定义语法、主题要在打开文件前加载
        SyntaxStore.shared.start()
        ThemeStore.shared.startWatching()
        settings.observeSystemAppearance()
        // 字体族列表在后台读好，打开设置时直接用
        FontCatalog.shared.load()
    }

    private var isLaunching = true

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
        if settings.launchBehavior == .restoreWindows { restoreWindows() }
        DispatchQueue.main.async { self.isLaunching = false }
    }

    /// 启动时是否新建空白文档（按设置；之后点 Dock 图标时照常新建）
    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        guard isLaunching else { return true }
        switch settings.launchBehavior {
        case .newDocument: return true
        case .nothing: return false
        case .restoreWindows: return !restoredAnything
        }
    }

    // MARK: 恢复上次的窗口

    private static let lastWindowsKey = "lastWindows"
    private var restoredAnything = false

    func applicationWillTerminate(_ notification: Notification) {
        recordOpenWindows()
        ProjectWindowController.saveAllSessions()
    }

    /// 记下打开的项目文件夹和独立窗口里的文件（按窗口前后顺序）
    private func recordOpenWindows() {
        var entries: [[String: String]] = []
        for window in NSApp.orderedWindows.reversed() {
            if let project = window.windowController as? ProjectWindowController {
                entries.append(["folder": project.rootURL.path])
            } else if let controller = window.windowController as? DocumentWindowController,
                      let url = (controller.document as? NSDocument)?.fileURL {
                entries.append(["file": url.path])
            }
        }
        UserDefaults.standard.set(entries, forKey: Self.lastWindowsKey)
    }

    private func restoreWindows() {
        let entries = UserDefaults.standard.array(forKey: Self.lastWindowsKey) as? [[String: String]] ?? []
        for entry in entries {
            if let folder = entry["folder"], FileManager.default.fileExists(atPath: folder) {
                ProjectWindowController.open(folder: URL(fileURLWithPath: folder))
                restoredAnything = true
            } else if let file = entry["file"], FileManager.default.fileExists(atPath: file) {
                NSDocumentController.shared.openDocument(withContentsOf: URL(fileURLWithPath: file), display: true) { _, _, _ in }
                restoredAnything = true
            }
        }
    }

    // MARK: 设置

    @objc func showSettings(_ sender: Any?) {
        SettingsWindowController.shared.show()
    }

    @objc func showAppearanceSettings(_ sender: Any?) {
        SettingsWindowController.shared.show(pane: 2)
    }

    @objc func toggleInvisibles(_ sender: Any?) {
        settings.showsInvisibles.toggle()
    }

    @objc func toggleIndentGuides(_ sender: Any?) {
        settings.showsIndentGuides.toggle()
    }

    @objc func toggleStatistics(_ sender: Any?) {
        settings.showsStatistics.toggle()
    }

    @objc func toggleSelectionInstances(_ sender: Any?) {
        settings.highlightsSelectionInstances.toggle()
    }

    @objc func toggleFollowSystemAppearance(_ sender: Any?) {
        settings.followsSystemAppearance.toggle()
    }

    /// ⌘W 的默认处理（独立窗口、面板）：关闭窗口。项目窗口里由 ProjectWindowController 改为关闭标签
    @objc func closeTabOrWindow(_ sender: Any?) {
        (NSApp.keyWindow ?? NSApp.mainWindow)?.performClose(sender)
    }

    @objc func togglePreviewTabs(_ sender: Any?) {
        ProjectWindowController.previewTabsEnabled.toggle()
    }

    private lazy var commandPalette = CommandPaletteController()

    @objc func showCommandPalette(_ sender: Any?) {
        commandPalette.show()
    }

    // MARK: 全局显示设置（无窗口时也可用）

    @objc func toggleWrapsLines(_ sender: Any?) {
        settings.wrapsLines.toggle()
    }

    @objc func toggleLineNumbers(_ sender: Any?) {
        settings.showsLineNumbers.toggle()
    }

    @objc func selectTheme(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        settings.followsSystemAppearance = false
        settings.themeName = name
    }

    @objc func increaseFontSize(_ sender: Any?) {
        settings.fontSize += 1
    }

    @objc func decreaseFontSize(_ sender: Any?) {
        settings.fontSize -= 1
    }

    @objc func resetFontSize(_ sender: Any?) {
        settings.fontSize = EditorSettings.defaultFontSize
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(closeTabOrWindow(_:)):
            menuItem.title = String(localized: "Close")
            return NSApp.keyWindow != nil || NSApp.mainWindow != nil
        case #selector(togglePreviewTabs(_:)):
            menuItem.state = ProjectWindowController.previewTabsEnabled ? .on : .off
        case #selector(toggleWrapsLines(_:)):
            menuItem.state = settings.wrapsLines ? .on : .off
        case #selector(toggleLineNumbers(_:)):
            menuItem.state = settings.showsLineNumbers ? .on : .off
        case #selector(selectTheme(_:)):
            menuItem.state = !settings.followsSystemAppearance && (menuItem.representedObject as? String) == settings.themeName ? .on : .off
        case #selector(toggleFollowSystemAppearance(_:)):
            menuItem.state = settings.followsSystemAppearance ? .on : .off
        case #selector(toggleInvisibles(_:)):
            menuItem.state = settings.showsInvisibles ? .on : .off
        case #selector(toggleIndentGuides(_:)):
            menuItem.state = settings.showsIndentGuides ? .on : .off
        case #selector(toggleStatistics(_:)):
            menuItem.state = settings.showsStatistics ? .on : .off
        case #selector(toggleSelectionInstances(_:)):
            menuItem.state = settings.highlightsSelectionInstances ? .on : .off
        case #selector(increaseFontSize(_:)):
            return settings.fontSize < EditorSettings.fontSizeRange.upperBound
        case #selector(decreaseFontSize(_:)):
            return settings.fontSize > EditorSettings.fontSizeRange.lowerBound
        default:
            break
        }
        return true
    }
}
