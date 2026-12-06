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
