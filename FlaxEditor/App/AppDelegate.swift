import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private let settings = EditorSettings.shared

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make()
        NSApp.windowsMenu = NSApp.mainMenu?.item(withTag: MainMenu.windowMenuTag)?.submenu
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        ProjectWindowController.saveAllSessions()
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
            menuItem.title = "关闭"
            return NSApp.keyWindow != nil || NSApp.mainWindow != nil
        case #selector(togglePreviewTabs(_:)):
            menuItem.state = ProjectWindowController.previewTabsEnabled ? .on : .off
        case #selector(toggleWrapsLines(_:)):
            menuItem.state = settings.wrapsLines ? .on : .off
        case #selector(toggleLineNumbers(_:)):
            menuItem.state = settings.showsLineNumbers ? .on : .off
        case #selector(selectTheme(_:)):
            menuItem.state = (menuItem.representedObject as? String) == settings.themeName ? .on : .off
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
