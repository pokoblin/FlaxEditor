import AppKit
import EditorCore

/// 纯代码构建主菜单
enum MainMenu {
    static let windowMenuTag = 9000

    static func make() -> NSMenu {
        let main = NSMenu()
        main.addItem(submenuItem(appMenu()))
        main.addItem(submenuItem(fileMenu()))
        main.addItem(submenuItem(editMenu()))
        main.addItem(submenuItem(textMenu()))
        main.addItem(submenuItem(formatMenu()))
        main.addItem(submenuItem(viewMenu()))
        let window = submenuItem(windowMenu())
        window.tag = windowMenuTag
        main.addItem(window)
        assignTaggedIdentifiers(main)
        return main
    }

    // MARK: 各菜单

    private static func appMenu() -> NSMenu {
        let name = ProcessInfo.processInfo.processName
        let menu = NSMenu(title: name)
        menu.addItem(item("关于 \(name)", #selector(NSApplication.orderFrontStandardAboutPanel(_:))))
        menu.addItem(.separator())
        menu.addItem(item("设置…", #selector(AppDelegate.showSettings(_:)), ","))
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
        menu.addItem(item("关闭标签", #selector(AppDelegate.closeTabOrWindow(_:)), "w"))
        menu.addItem(item("关闭窗口", #selector(NSWindow.performClose(_:)), "w", [.command, .shift]))
        menu.addItem(item("重新打开关闭的标签", #selector(ProjectWindowController.reopenClosedTab(_:)), "t", [.command, .shift]))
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

        let cursors = NSMenu(title: "多光标")
        let tv = EditorTextView.self
        let upKey = String(Character(UnicodeScalar(NSUpArrowFunctionKey)!))
        let downKey = String(Character(UnicodeScalar(NSDownArrowFunctionKey)!))
        cursors.addItem(item("选择下一个相同项", #selector(tv.selectNextOccurrence(_:)), "d"))
        cursors.addItem(item("选择全部相同项", #selector(tv.selectAllOccurrences(_:)), "g", [.command, .control]))
        cursors.addItem(.separator())
        cursors.addItem(item("在上方添加光标", #selector(tv.addCursorAbove(_:)), upKey, [.control, .shift]))
        cursors.addItem(item("在下方添加光标", #selector(tv.addCursorBelow(_:)), downKey, [.control, .shift]))
        cursors.addItem(item("拆分选区到行", #selector(tv.splitSelectionIntoLines(_:)), "l", [.command, .shift]))
        cursors.addItem(.separator())
        cursors.addItem(item("回到单个光标", #selector(tv.singleCursor(_:))))
        menu.addItem(submenuItem(cursors))

        let brackets = NSMenu(title: "括号")
        brackets.addItem(item("跳到匹配括号", #selector(EditorViewController.jumpToMatchingBracket(_:)), "m", [.control]))
        brackets.addItem(item("选中括号内内容", #selector(EditorViewController.selectInsideBrackets(_:)), "b", [.command, .shift]))
        menu.addItem(submenuItem(brackets))
        menu.addItem(item("自动补全括号", #selector(tv.toggleAutoPairing(_:))))
        menu.addItem(.separator())
        menu.addItem(item("补全单词", #selector(NSTextView.complete(_:)), "\u{1b}", [.option]))
        menu.addItem(item("输入时自动弹出补全", #selector(tv.toggleAutoCompletion(_:))))
        return menu
    }

    private static func textMenu() -> NSMenu {
        let menu = NSMenu(title: "文本")
        let vc = EditorViewController.self
        let up = String(Character(UnicodeScalar(NSUpArrowFunctionKey)!))
        let down = String(Character(UnicodeScalar(NSDownArrowFunctionKey)!))

        menu.addItem(item("切换注释", #selector(vc.toggleComment(_:)), "/"))
        menu.addItem(item("增加缩进", #selector(vc.indentLines(_:)), "]"))
        menu.addItem(item("减少缩进", #selector(vc.outdentLines(_:)), "["))
        menu.addItem(.separator())

        let sort = NSMenu(title: "排序")
        sort.addItem(item("升序排序", #selector(vc.sortLinesAscending(_:))))
        sort.addItem(item("降序排序", #selector(vc.sortLinesDescending(_:))))
        sort.addItem(.separator())
        sort.addItem(item("忽略大小写", #selector(vc.toggleSortIgnoresCase(_:))))
        sort.addItem(item("数字按数值排序", #selector(vc.toggleSortNumeric(_:))))
        menu.addItem(submenuItem(sort))
        menu.addItem(item("按模式排序…", #selector(vc.sortLinesByPattern(_:))))
        menu.addItem(.separator())
        menu.addItem(item("删除重复行", #selector(vc.removeDuplicateLines(_:))))
        menu.addItem(item("删除相邻重复行", #selector(vc.removeAdjacentDuplicateLines(_:))))
        menu.addItem(item("反转行序", #selector(vc.reverseLines(_:))))
        menu.addItem(item("打乱行序", #selector(vc.shuffleLines(_:))))
        menu.addItem(.separator())
        menu.addItem(item("上移行", #selector(vc.moveLinesUp(_:)), up, [.command, .option]))
        menu.addItem(item("下移行", #selector(vc.moveLinesDown(_:)), down, [.command, .option]))
        menu.addItem(item("复制行", #selector(vc.duplicateLines(_:)), "d", [.command, .shift]))
        menu.addItem(item("删除行", #selector(vc.deleteLines(_:)), "k", [.command, .shift]))
        menu.addItem(item("合并行", #selector(vc.joinLines(_:)), "j", [.command, .control]))
        menu.addItem(.separator())
        menu.addItem(item("删除行尾空白", #selector(vc.trimTrailingWhitespace(_:))))
        menu.addItem(item("删除空行", #selector(vc.removeBlankLines(_:))))
        menu.addItem(item("过滤行…", #selector(vc.filterLines(_:))))
        menu.addItem(item("通过 Shell 命令过滤…", #selector(vc.filterThroughShell(_:)), "|", [.command, .option]))
        menu.addItem(.separator())

        let snippets = NSMenu(title: "插入片段")
        snippets.delegate = SnippetMenuDelegate.shared
        menu.addItem(submenuItem(snippets))
        menu.addItem(.separator())

        let caseMenu = NSMenu(title: "大小写")
        caseMenu.addItem(item("大写", #selector(vc.convertToUppercase(_:))))
        caseMenu.addItem(item("小写", #selector(vc.convertToLowercase(_:))))
        caseMenu.addItem(item("首字母大写", #selector(vc.convertToCapitalized(_:))))
        caseMenu.addItem(.separator())
        caseMenu.addItem(item("camelCase", #selector(vc.convertToCamelCase(_:))))
        caseMenu.addItem(item("snake_case", #selector(vc.convertToSnakeCase(_:))))
        caseMenu.addItem(item("kebab-case", #selector(vc.convertToKebabCase(_:))))
        menu.addItem(submenuItem(caseMenu))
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

        let syntaxes = NSMenu(title: "语法")
        syntaxes.delegate = DynamicMenus.shared
        DynamicMenus.shared.syntaxMenu = syntaxes
        DynamicMenus.shared.menuNeedsUpdate(syntaxes)
        menu.addItem(submenuItem(syntaxes))
        return menu
    }

    private static func viewMenu() -> NSMenu {
        let menu = NSMenu(title: "显示")
        menu.addItem(item("命令面板…", #selector(AppDelegate.showCommandPalette(_:)), "p", [.command, .shift]))
        menu.addItem(item("隐藏侧栏", #selector(ProjectWindowController.toggleProjectSidebar(_:)), "s", [.command, .control]))
        menu.addItem(item("跳转到符号…", #selector(EditorViewController.showOutlinePalette(_:)), "6", [.control]))
        menu.addItem(.separator())
        menu.addItem(item("使用预览标签", #selector(AppDelegate.togglePreviewTabs(_:))))
        menu.addItem(.separator())
        menu.addItem(item("自动换行", #selector(AppDelegate.toggleWrapsLines(_:)), "w", [.command, .option]))
        menu.addItem(item("显示行号", #selector(AppDelegate.toggleLineNumbers(_:)), "l", [.command, .option]))
        menu.addItem(item("显示不可见字符", #selector(AppDelegate.toggleInvisibles(_:)), "i", [.command, .option]))
        menu.addItem(item("显示缩进参考线", #selector(AppDelegate.toggleIndentGuides(_:))))
        menu.addItem(item("高亮选中文本的其他实例", #selector(AppDelegate.toggleSelectionInstances(_:))))

        let left = String(Character(UnicodeScalar(NSLeftArrowFunctionKey)!))
        let right = String(Character(UnicodeScalar(NSRightArrowFunctionKey)!))
        let folding = NSMenu(title: "折叠")
        folding.addItem(item("折叠", #selector(EditorViewController.foldCurrentBlock(_:)), left, [.command, .option]))
        folding.addItem(item("展开", #selector(EditorViewController.unfoldCurrentBlock(_:)), right, [.command, .option]))
        folding.addItem(item("全部折叠", #selector(EditorViewController.foldAllBlocks(_:)), left, [.command, .option, .shift]))
        folding.addItem(item("全部展开", #selector(EditorViewController.unfoldAllBlocks(_:)), right, [.command, .option, .shift]))
        menu.addItem(submenuItem(folding))
        menu.addItem(.separator())
        menu.addItem(item("放大", #selector(AppDelegate.increaseFontSize(_:)), "="))
        menu.addItem(item("缩小", #selector(AppDelegate.decreaseFontSize(_:)), "-"))
        menu.addItem(item("实际大小", #selector(AppDelegate.resetFontSize(_:)), "0"))
        menu.addItem(.separator())

        let themes = NSMenu(title: "主题")
        themes.delegate = DynamicMenus.shared
        DynamicMenus.shared.themeMenu = themes
        DynamicMenus.shared.menuNeedsUpdate(themes)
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
        let pwc = ProjectWindowController.self
        menu.addItem(item("下一个标签", #selector(pwc.selectNextTab(_:)), "}"))
        menu.addItem(item("上一个标签", #selector(pwc.selectPreviousTab(_:)), "{"))
        menu.addItem(item("最近使用的标签", #selector(pwc.selectRecentTab(_:)), "\t", [.control]))
        let numbers = NSMenu(title: "切到标签")
        for number in 1...9 {
            let menuItem = item(number == 9 ? "最后一个标签" : "标签 \(number)", #selector(pwc.selectTabByNumber(_:)), "\(number)")
            menuItem.tag = number
            numbers.addItem(menuItem)
        }
        menu.addItem(submenuItem(numbers))
        menu.addItem(.separator())
        menu.addItem(item("前置全部窗口", #selector(NSApplication.arrangeInFront(_:))))
        return menu
    }

    // MARK: 工具

    static func makeItem(_ title: String, _ action: Selector?) -> NSMenuItem { item(title, action) }

    private static func item(_ title: String, _ action: Selector?, _ key: String = "",
                             _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: key)
        if !key.isEmpty { menuItem.keyEquivalentModifierMask = modifiers }
        // 稳定标识（自定义快捷键用）：action 名，同一 action 的多个菜单项再加 tag
        if let action { menuItem.identifier = NSUserInterfaceItemIdentifier(NSStringFromSelector(action)) }
        return menuItem
    }

    /// 给需要靠 tag 区分的菜单项补上带 tag 的标识（建好整个菜单后调用）
    private static func assignTaggedIdentifiers(_ menu: NSMenu) {
        var counts: [String: Int] = [:]
        func count(_ menu: NSMenu) {
            for item in menu.items {
                if let submenu = item.submenu { count(submenu) }
                if let id = item.identifier?.rawValue { counts[id, default: 0] += 1 }
            }
        }
        func assign(_ menu: NSMenu) {
            for item in menu.items {
                if let submenu = item.submenu { assign(submenu) }
                if let id = item.identifier?.rawValue, counts[id, default: 0] > 1 {
                    item.identifier = NSUserInterfaceItemIdentifier("\(id)#\(item.tag)")
                }
            }
        }
        count(menu)
        assign(menu)
    }

    private static func submenuItem(_ menu: NSMenu) -> NSMenuItem {
        let menuItem = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
        menuItem.submenu = menu
        return menuItem
    }
}

/// 内容会变的子菜单（主题、语法）：打开时按当前列表重建
final class DynamicMenus: NSObject, NSMenuDelegate {
    static let shared = DynamicMenus()

    weak var themeMenu: NSMenu?
    weak var syntaxMenu: NSMenu?

    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === themeMenu {
            menu.removeAllItems()
            // 跟随系统 / 浅色 / 深色分组
            let all = Theme.all
            let groups = [all.filter { $0.appearance == nil }, all.filter { $0.appearance == .aqua }, all.filter { $0.appearance == .darkAqua }]
            for group in groups where !group.isEmpty {
                if !menu.items.isEmpty { menu.addItem(.separator()) }
                for theme in group {
                    let item = MainMenu.makeItem(theme.title, #selector(AppDelegate.selectTheme(_:)))
                    item.representedObject = theme.name
                    menu.addItem(item)
                }
            }
            menu.addItem(.separator())
            menu.addItem(MainMenu.makeItem("跟随系统外观", #selector(AppDelegate.toggleFollowSystemAppearance(_:))))
            menu.addItem(MainMenu.makeItem("主题设置…", #selector(AppDelegate.showAppearanceSettings(_:))))
        } else if menu === syntaxMenu {
            menu.removeAllItems()
            menu.addItem(MainMenu.makeItem(StatusBarView.plainTextTitle, #selector(EditorViewController.changeSyntax(_:))))
            menu.addItem(.separator())
            for definition in SyntaxDefinitions.all {
                let item = MainMenu.makeItem(definition.name, #selector(EditorViewController.changeSyntax(_:)))
                item.representedObject = definition.name
                menu.addItem(item)
            }
        }
    }
}
