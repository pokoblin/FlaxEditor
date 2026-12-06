import AppKit

/// 纯代码构建主菜单
enum MainMenu {
    static let windowMenuTag = 9000

    static func make() -> NSMenu {
        let main = NSMenu()
        main.addItem(submenuItem(appMenu()))
        main.addItem(submenuItem(fileMenu()))
        main.addItem(submenuItem(editMenu()))
        main.addItem(submenuItem(formatMenu()))
        main.addItem(submenuItem(viewMenu()))
        let window = submenuItem(windowMenu())
        window.tag = windowMenuTag
        main.addItem(window)
        return main
    }

    // MARK: 各菜单

    private static func appMenu() -> NSMenu {
        let name = ProcessInfo.processInfo.processName
        let menu = NSMenu(title: name)
        menu.addItem(item("关于 \(name)", #selector(NSApplication.orderFrontStandardAboutPanel(_:))))
        menu.addItem(.separator())
        let services = NSMenuItem(title: "服务", action: nil, keyEquivalent: "")
        services.submenu = NSMenu(title: "服务")
        NSApp.servicesMenu = services.submenu
        menu.addItem(services)
        menu.addItem(.separator())
        menu.addItem(item("隐藏 \(name)", #selector(NSApplication.hide(_:)), "h"))
        menu.addItem(item("隐藏其他", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]))
        menu.addItem(item("全部显示", #selector(NSApplication.unhideAllApplications(_:))))
        menu.addItem(.separator())
        menu.addItem(item("退出 \(name)", #selector(NSApplication.terminate(_:)), "q"))
        return menu
    }

    private static func fileMenu() -> NSMenu {
        let menu = NSMenu(title: "文件")
        menu.addItem(item("新建", #selector(NSDocumentController.newDocument(_:)), "n"))
        menu.addItem(item("打开…", #selector(NSDocumentController.openDocument(_:)), "o"))
        menu.addItem(item("打开文件夹…", #selector(DocumentController.openFolder(_:)), "o", [.command, .shift]))
        menu.addItem(item("快速打开…", #selector(ProjectWindowController.quickOpen(_:)), "p"))

        let recent = NSMenuItem(title: "打开最近使用", action: nil, keyEquivalent: "")
        let recentMenu = NSMenu(title: "打开最近使用")
        recentMenu.addItem(item("清除菜单", #selector(NSDocumentController.clearRecentDocuments(_:))))
        // 让 NSDocumentController 识别并自动填充“最近使用”菜单
        recentMenu.perform(NSSelectorFromString("_setMenuName:"), with: "NSRecentDocumentsMenu")
        recent.submenu = recentMenu
        menu.addItem(recent)

        menu.addItem(.separator())
        menu.addItem(item("关闭", #selector(NSWindow.performClose(_:)), "w"))
        menu.addItem(item("保存", #selector(NSDocument.save(_:)), "s"))
        menu.addItem(item("另存为…", #selector(NSDocument.saveAs(_:)), "s", [.command, .shift]))
        menu.addItem(item("复制副本", #selector(NSDocument.duplicate(_:))))
        menu.addItem(item("还原到上次保存", #selector(NSDocument.revertToSaved(_:))))
        return menu
    }

    private static func editMenu() -> NSMenu {
        let menu = NSMenu(title: "编辑")
        menu.addItem(item("撤销", Selector(("undo:")), "z"))
        menu.addItem(item("重做", Selector(("redo:")), "z", [.command, .shift]))
        menu.addItem(.separator())
        menu.addItem(item("剪切", #selector(NSText.cut(_:)), "x"))
        menu.addItem(item("拷贝", #selector(NSText.copy(_:)), "c"))
        menu.addItem(item("粘贴", #selector(NSText.paste(_:)), "v"))
        menu.addItem(item("删除", #selector(NSText.delete(_:))))
        menu.addItem(item("全选", #selector(NSText.selectAll(_:)), "a"))
        menu.addItem(.separator())

        let find = NSMenu(title: "查找")
        find.addItem(item("查找…", #selector(EditorViewController.showFind(_:)), "f"))
        find.addItem(item("查找并替换…", #selector(EditorViewController.showReplace(_:)), "f", [.command, .option]))
        find.addItem(item("查找下一个", #selector(EditorViewController.findNextMatch(_:)), "g"))
        find.addItem(item("查找上一个", #selector(EditorViewController.findPreviousMatch(_:)), "g", [.command, .shift]))
        find.addItem(item("用所选内容查找", #selector(EditorViewController.useSelectionForFind(_:)), "e"))
        find.addItem(.separator())
        find.addItem(item("在文件夹中查找…", #selector(ProjectWindowController.showProjectSearch(_:)), "f", [.command, .shift]))
        menu.addItem(submenuItem(find))
        return menu
    }

    private static func formatMenu() -> NSMenu {
        let menu = NSMenu(title: "格式")

        let lineEndings = NSMenu(title: "换行符")
        for ending in LineEnding.allCases {
            let menuItem = item(ending.menuTitle, #selector(EditorViewController.changeLineEnding(_:)))
            menuItem.tag = ending.tag
            lineEndings.addItem(menuItem)
        }
        menu.addItem(submenuItem(lineEndings))

        let encodings = NSMenu(title: "文本编码")
        for (index, encoding) in FileEncoding.presets.enumerated() {
            let menuItem = item(encoding.name, #selector(EditorViewController.changeEncoding(_:)))
            menuItem.tag = index
            encodings.addItem(menuItem)
        }
        menu.addItem(submenuItem(encodings))
        return menu
    }

    private static func viewMenu() -> NSMenu {
        let menu = NSMenu(title: "显示")
        menu.addItem(item("隐藏侧栏", #selector(ProjectWindowController.toggleProjectSidebar(_:)), "s", [.command, .control]))
        menu.addItem(.separator())
        menu.addItem(item("自动换行", #selector(AppDelegate.toggleWrapsLines(_:)), "w", [.command, .option]))
        menu.addItem(item("显示行号", #selector(AppDelegate.toggleLineNumbers(_:)), "l", [.command, .option]))
        menu.addItem(.separator())
        menu.addItem(item("放大", #selector(AppDelegate.increaseFontSize(_:)), "="))
        menu.addItem(item("缩小", #selector(AppDelegate.decreaseFontSize(_:)), "-"))
        menu.addItem(item("实际大小", #selector(AppDelegate.resetFontSize(_:)), "0"))
        menu.addItem(.separator())

        let themes = NSMenu(title: "主题")
        for theme in Theme.all {
            let menuItem = item(theme.title, #selector(AppDelegate.selectTheme(_:)))
            menuItem.representedObject = theme.name
            themes.addItem(menuItem)
        }
        menu.addItem(submenuItem(themes))
        menu.addItem(.separator())
        menu.addItem(item("进入全屏幕", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]))
        return menu
    }

    private static func windowMenu() -> NSMenu {
        let menu = NSMenu(title: "窗口")
        menu.addItem(item("最小化", #selector(NSWindow.performMiniaturize(_:)), "m"))
        menu.addItem(item("缩放", #selector(NSWindow.performZoom(_:))))
        menu.addItem(.separator())
        menu.addItem(item("前置全部窗口", #selector(NSApplication.arrangeInFront(_:))))
        return menu
    }

    // MARK: 工具

    private static func item(_ title: String, _ action: Selector?, _ key: String = "",
                             _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: key)
        if !key.isEmpty { menuItem.keyEquivalentModifierMask = modifiers }
        return menuItem
    }

    private static func submenuItem(_ menu: NSMenu) -> NSMenuItem {
        let menuItem = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
        menuItem.submenu = menu
        return menuItem
    }
}
