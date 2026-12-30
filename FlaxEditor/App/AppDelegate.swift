import AppKit
import EditorCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private let settings = EditorSettings.shared

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make()
        NSApp.windowsMenu = NSApp.mainMenu?.item(withTag: MainMenu.windowMenuTag)?.submenu
        NSApp.helpMenu = NSApp.mainMenu?.item(withTag: MainMenu.helpMenuTag)?.submenu
        if let menu = NSApp.mainMenu { ShortcutManager.shared.install(on: menu) }
        // 自定义语法、主题要在打开文件前加载
        SyntaxStore.shared.start()
        ThemeStore.shared.startWatching()
        settings.observeSystemAppearance()
        settings.applyWindowRestorationPreference()
        // 字体族列表在后台读好，打开设置时直接用
        FontCatalog.shared.load()
        ClosedDocumentStack.shared.start()
        SystemTabContextMenu.install()
    }

    private var isLaunching = true

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
        if settings.launchBehavior == .restoreWindows { restoreLegacyWindows() }
        DispatchQueue.main.async { self.isLaunching = false }
        SettingsSyncController.shared.start()
        UpdateController.shared.start()
    }

    /// 启动时是否新建空白文档（按设置；之后点 Dock 图标时照常新建）。
    /// 「恢复上次的窗口」由系统窗口恢复完成，恢复出窗口时系统不会再来问
    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        guard isLaunching else { return true }
        switch settings.launchBehavior {
        case .newDocument: return true
        case .nothing: return false
        case .restoreWindows: return !restoredLegacyWindows
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        (NSDocumentController.shared as? DocumentController)?.flushFormatting()
        ProjectWindowController.saveAllSessions()
        SettingsSyncController.shared.syncBeforeTerminate()
    }

    // MARK: 旧版本的窗口记录

    /// 0.14 及以前退出时记下的窗口列表；换成系统窗口恢复后只在第一次启动时用一次
    private static let legacyWindowsKey = "lastWindows"
    private var restoredLegacyWindows = false

    private func restoreLegacyWindows() {
        let defaults = UserDefaults.standard
        guard let entries = defaults.array(forKey: Self.legacyWindowsKey) as? [[String: String]] else { return }
        defaults.removeObject(forKey: Self.legacyWindowsKey)
        // 系统已经恢复出窗口时不再重复打开
        guard NSDocumentController.shared.documents.isEmpty,
              !NSApp.windows.contains(where: { $0.windowController is ProjectWindowController }) else { return }
        for entry in entries {
            if let folder = entry["folder"], FileManager.default.fileExists(atPath: folder) {
                ProjectWindowController.open(folder: URL(fileURLWithPath: folder))
                restoredLegacyWindows = true
            } else if let file = entry["file"], FileManager.default.fileExists(atPath: file) {
                NSDocumentController.shared.openDocument(withContentsOf: URL(fileURLWithPath: file), display: true) { _, _, _ in }
                restoredLegacyWindows = true
            }
        }
    }

    // MARK: 更新

    @objc func checkForUpdates(_ sender: Any?) {
        UpdateController.shared.checkForUpdates()
    }

    // MARK: 设置

    @objc func showSettings(_ sender: Any?) {
        SettingsWindowController.shared.show()
    }

    @objc func showAppearanceSettings(_ sender: Any?) {
        SettingsWindowController.shared.show(pane: AppearanceSettingsPane.self)
    }

    @objc func toggleInvisibles(_ sender: Any?) {
        settings.showsInvisibles.toggle()
    }

    @objc func toggleIndentGuides(_ sender: Any?) {
        settings.showsIndentGuides.toggle()
    }

    @objc func toggleStickyScroll(_ sender: Any?) {
        settings.showsStickyScroll.toggle()
    }

    @objc func toggleReadOnly(_ sender: Any?) {
        settings.isReadOnly.toggle()
    }

    @objc func toggleTypewriterScrolling(_ sender: Any?) {
        settings.typewriterScrolling.toggle()
    }

    @objc func toggleDimsOtherParagraphs(_ sender: Any?) {
        settings.dimsOtherParagraphs.toggle()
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

    /// ⇧⌘T 的默认处理：重新打开独立窗口里最近关闭的文件（项目窗口由 ProjectWindowController 处理）
    @objc func reopenClosedTab(_ sender: Any?) {
        if !ClosedDocumentStack.shared.reopen() { NSSound.beep() }
    }

    // MARK: 新建标签 / 窗口

    /// ⌘T 的默认处理：新建文档。独立窗口的 tabbingMode 为 preferred，新文档作为当前窗口的标签打开；
    /// 项目窗口里由 ProjectWindowController 改为新建未命名标签
    @objc func newTab(_ sender: Any?) {
        NSDocumentController.shared.newDocument(sender)
    }

    /// ⇧⌘N：新建文档，放在单独的窗口里（不并入已有窗口的标签）
    @objc func newWindow(_ sender: Any?) {
        let controller = NSDocumentController.shared
        guard let type = controller.defaultType,
              let document = try? controller.makeUntitledDocument(ofType: type) else { return NSSound.beep() }
        controller.addDocument(document)
        document.makeWindowControllers()
        let windows = document.windowControllers.compactMap(\.window)
        windows.forEach { $0.tabbingMode = .disallowed }
        document.showWindows()
        windows.forEach { $0.tabbingMode = .preferred }
    }

    /// ⌘1…⌘9 的默认处理：独立窗口的系统标签（项目窗口由 ProjectWindowController 处理）
    @objc func selectTabByNumber(_ sender: NSMenuItem) {
        guard let window = NSApp.keyWindow, let index = Self.systemTabIndex(sender.tag, in: window) else { return NSSound.beep() }
        window.tabbedWindows?[index].makeKeyAndOrderFront(nil)
    }

    private static func systemTabIndex(_ number: Int, in window: NSWindow) -> Int? {
        guard let tabs = window.tabbedWindows, tabs.count > 1 else { return nil }
        let index = number == 9 ? tabs.count - 1 : number - 1
        return index < tabs.count ? index : nil
    }

    // MARK: 快速打开（不在项目窗口时）：在已打开的标签中搜索

    private var openTabWindows: [String: NSWindow] = [:]
    private lazy var tabSearch = QuickOpenPanelController(
        placeholder: String(localized: "Search open tabs"),
        status: { String(localized: "\($0) tabs") },
        onOpen: { [weak self] label in self?.openTabWindows[label]?.makeKeyAndOrderFront(nil) })

    /// ⌘P 的默认处理（项目窗口里由 ProjectWindowController 搜索文件夹中的文件）
    @objc func quickOpen(_ sender: Any?) {
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow else { return NSSound.beep() }
        let windows = Self.documentWindows()
        // 当前标签排在最后，回车默认切到最近用过的另一个
        let ordered = windows.filter { $0 !== window } + windows.filter { $0 === window }
        var labels: [String] = []
        openTabWindows = [:]
        for tabWindow in ordered {
            guard let document = tabWindow.windowController?.document as? NSDocument else { continue }
            var label: String = document.fileURL.map { ($0.path as NSString).abbreviatingWithTildeInPath } ?? (document.displayName ?? "")
            var number = 2
            while openTabWindows[label] != nil { label = "\(label) (\(number))"; number += 1 }
            openTabWindows[label] = tabWindow
            labels.append(label)
        }
        tabSearch.files = labels
        tabSearch.show(attachedTo: window)
    }

    /// 独立窗口（及其系统标签），按最近使用的顺序
    private static func documentWindows() -> [NSWindow] {
        // 没选中的系统标签不在 orderedWindows 里：按窗口顺序展开各自的标签组，最后补上其余的
        var result: [NSWindow] = []
        for window in NSApp.orderedWindows + NSApp.windows {
            for member in [window] + (window.tabbedWindows ?? [])
            where member.windowController is DocumentWindowController && !result.contains(member) {
                result.append(member)
            }
        }
        return result
    }

    /// 选两个文件对比；只选一个时与当前文档对比
    @objc func compareFiles(_ sender: Any?) {
        let current = NSDocumentController.shared.currentDocument as? Document
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = current.map { String(localized: "Choose a file to compare with “\($0.displayName ?? "")”, or two files to compare.") }
            ?? String(localized: "Choose two files to compare.")
        panel.prompt = String(localized: "Compare")
        guard panel.runModal() == .OK else { return }
        let urls = panel.urls
        if urls.count >= 2 {
            DiffWindowController.show(left: .file(urls[0]), right: .file(urls[1]))
        } else if let url = urls.first, let current {
            DiffWindowController.show(left: .file(url), right: .document(current))
        }
    }

    @objc func showHelp(_ sender: Any?) {
        if let url = URL(string: "https://github.com/pokoblin/FlaxEditor#readme") { NSWorkspace.shared.open(url) }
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
        case #selector(checkForUpdates(_:)):
            return UpdateController.shared.canCheckForUpdates
        case #selector(closeTabOrWindow(_:)):
            menuItem.title = String(localized: "Close")
            return NSApp.keyWindow != nil || NSApp.mainWindow != nil
        case #selector(quickOpen(_:)):
            return !Self.documentWindows().isEmpty
        case #selector(reopenClosedTab(_:)):
            return !ClosedDocumentStack.shared.isEmpty
        case #selector(selectTabByNumber(_:)):
            return NSApp.keyWindow.flatMap { Self.systemTabIndex(menuItem.tag, in: $0) } != nil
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
        case #selector(toggleStickyScroll(_:)):
            menuItem.state = settings.showsStickyScroll ? .on : .off
        case #selector(toggleReadOnly(_:)):
            menuItem.state = settings.isReadOnly ? .on : .off
        case #selector(toggleTypewriterScrolling(_:)):
            menuItem.state = settings.typewriterScrolling ? .on : .off
        case #selector(toggleDimsOtherParagraphs(_:)):
            menuItem.state = settings.dimsOtherParagraphs ? .on : .off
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
