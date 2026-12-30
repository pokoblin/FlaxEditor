import AppKit
import EditorCore

/// 纯代码构建主菜单
enum MainMenu {
    static let windowMenuTag = 9000
    static let helpMenuTag = 9001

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
        let help = submenuItem(helpMenu())
        help.tag = helpMenuTag
        main.addItem(help)
        assignTaggedIdentifiers(main)
        return main
    }

    // MARK: 各菜单

    private static func appMenu() -> NSMenu {
        let name = ProcessInfo.processInfo.processName
        let menu = NSMenu(title: name)
        menu.addItem(item(String(localized: "About \(name)"), #selector(NSApplication.orderFrontStandardAboutPanel(_:))))
        menu.addItem(item(String(localized: "Check for Updates…"), #selector(AppDelegate.checkForUpdates(_:))))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Settings…"), #selector(AppDelegate.showSettings(_:)), ","))
        menu.addItem(.separator())
        let services = NSMenuItem(title: String(localized: "Services"), action: nil, keyEquivalent: "")
        services.submenu = NSMenu(title: String(localized: "Services"))
        NSApp.servicesMenu = services.submenu
        menu.addItem(services)
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Hide \(name)"), #selector(NSApplication.hide(_:)), "h"))
        menu.addItem(item(String(localized: "Hide Others"), #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]))
        menu.addItem(item(String(localized: "Show All"), #selector(NSApplication.unhideAllApplications(_:))))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Quit \(name)"), #selector(NSApplication.terminate(_:)), "q"))
        return menu
    }

    private static func fileMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "File"))
        menu.addItem(item(String(localized: "New"), #selector(NSDocumentController.newDocument(_:)), "n"))
        menu.addItem(item(String(localized: "New Tab"), #selector(AppDelegate.newTab(_:)), "t"))
        menu.addItem(item(String(localized: "New Window"), #selector(AppDelegate.newWindow(_:)), "n", [.command, .shift]))
        menu.addItem(item(String(localized: "Open…"), #selector(NSDocumentController.openDocument(_:)), "o"))
        menu.addItem(item(String(localized: "Open Folder…"), #selector(DocumentController.openFolder(_:)), "o", [.command, .option]))
        menu.addItem(item(String(localized: "Quick Open…"), #selector(ProjectWindowController.quickOpen(_:)), "p"))
        menu.addItem(hiddenAlternate(String(localized: "Quick Open (Xcode Shortcut)"), #selector(ProjectWindowController.quickOpen(_:)), "o", [.command, .shift]))

        let recent = NSMenuItem(title: String(localized: "Open Recent"), action: nil, keyEquivalent: "")
        let recentMenu = NSMenu(title: String(localized: "Open Recent"))
        recentMenu.addItem(item(String(localized: "Clear Menu"), #selector(NSDocumentController.clearRecentDocuments(_:))))
        // 让 NSDocumentController 识别并自动填充“最近使用”菜单
        recentMenu.perform(NSSelectorFromString("_setMenuName:"), with: "NSRecentDocumentsMenu")
        recent.submenu = recentMenu
        menu.addItem(recent)

        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Close Tab"), #selector(AppDelegate.closeTabOrWindow(_:)), "w"))
        menu.addItem(item(String(localized: "Close Window"), #selector(NSWindow.performClose(_:)), "w", [.command, .shift]))
        menu.addItem(item(String(localized: "Reopen Closed Tab"), #selector(AppDelegate.reopenClosedTab(_:)), "t", [.command, .shift]))
        menu.addItem(item(String(localized: "Save"), #selector(NSDocument.save(_:)), "s"))
        menu.addItem(item(String(localized: "Save As…"), #selector(NSDocument.saveAs(_:)), "s", [.command, .shift]))
        menu.addItem(item(String(localized: "Save All"), #selector(DocumentController.saveAllEdited(_:)), "s", [.command, .option]))
        menu.addItem(item(String(localized: "Duplicate"), #selector(NSDocument.duplicate(_:))))
        menu.addItem(item(String(localized: "Rename…"), #selector(NSDocument.rename(_:))))
        menu.addItem(item(String(localized: "Move To…"), #selector(NSDocument.move(_:))))
        menu.addItem(item(String(localized: "Show in Finder"), #selector(Document.showInFinder(_:))))
        menu.addItem(item(String(localized: "Revert to Saved"), #selector(NSDocument.revertToSaved(_:))))
        menu.addItem(item(String(localized: "Compare with Saved Version"), #selector(EditorViewController.compareWithSaved(_:))))
        menu.addItem(item(String(localized: "Version History…"), #selector(EditorViewController.showVersionHistory(_:))))
        menu.addItem(item(String(localized: "Compare Files…"), #selector(AppDelegate.compareFiles(_:))))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Export as PDF…"), #selector(EditorViewController.exportMarkdownPDF(_:))))
        menu.addItem(item(String(localized: "Page Setup…"), #selector(NSDocument.runPageLayout(_:))))
        menu.addItem(item(String(localized: "Print…"), #selector(NSDocument.printDocument(_:)), "p", [.command, .option]))
        return menu
    }

    private static func editMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "Edit"))
        menu.addItem(item(String(localized: "Undo"), Selector(("undo:")), "z"))
        menu.addItem(item(String(localized: "Redo"), Selector(("redo:")), "z", [.command, .shift]))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Cut"), #selector(NSText.cut(_:)), "x"))
        menu.addItem(item(String(localized: "Copy"), #selector(NSText.copy(_:)), "c"))
        menu.addItem(item(String(localized: "Paste"), #selector(NSText.paste(_:)), "v"))
        menu.addItem(item(String(localized: "Delete"), #selector(NSText.delete(_:))))
        menu.addItem(item(String(localized: "Select All"), #selector(NSText.selectAll(_:)), "a"))
        let selectLeft = String(Character(UnicodeScalar(NSLeftArrowFunctionKey)!))
        let selectRight = String(Character(UnicodeScalar(NSRightArrowFunctionKey)!))
        menu.addItem(item(String(localized: "Expand Selection"), #selector(EditorViewController.expandSelection(_:)), selectRight, [.control, .shift, .command]))
        menu.addItem(item(String(localized: "Shrink Selection"), #selector(EditorViewController.shrinkSelection(_:)), selectLeft, [.control, .shift, .command]))
        menu.addItem(.separator())

        let find = NSMenu(title: String(localized: "Find"))
        find.addItem(item(String(localized: "Find…"), #selector(EditorViewController.showFind(_:)), "f"))
        find.addItem(item(String(localized: "Find and Replace…"), #selector(EditorViewController.showReplace(_:)), "f", [.command, .option]))
        find.addItem(item(String(localized: "Find Next"), #selector(EditorViewController.findNextMatch(_:)), "g"))
        find.addItem(item(String(localized: "Find Previous"), #selector(EditorViewController.findPreviousMatch(_:)), "g", [.command, .shift]))
        find.addItem(item(String(localized: "Use Selection for Find"), #selector(EditorViewController.useSelectionForFind(_:)), "e"))
        find.addItem(item(String(localized: "Use Selection for Replace"), #selector(EditorViewController.useSelectionForReplace(_:)), "e", [.command, .shift]))
        find.addItem(item(String(localized: "Jump to Selection"), #selector(NSTextView.centerSelectionInVisibleArea(_:)), "j"))
        find.addItem(.separator())
        find.addItem(item(String(localized: "Find All"), #selector(EditorViewController.findAllMatches(_:)), "g", [.command, .option]))
        find.addItem(item(String(localized: "Select All Matches"), #selector(EditorViewController.selectAllFindMatches(_:)), "g", [.command, .option, .shift]))
        find.addItem(item(String(localized: "Multiple Replace…"), #selector(EditorViewController.showMultipleReplace(_:)), "f", [.command, .option, .shift]))
        find.addItem(.separator())
        find.addItem(item(String(localized: "Find in Folder…"), #selector(ProjectWindowController.showProjectSearch(_:)), "f", [.command, .shift]))
        menu.addItem(submenuItem(find))

        let cursors = NSMenu(title: String(localized: "Multiple Cursors"))
        let tv = EditorTextView.self
        let upKey = String(Character(UnicodeScalar(NSUpArrowFunctionKey)!))
        let downKey = String(Character(UnicodeScalar(NSDownArrowFunctionKey)!))
        cursors.addItem(item(String(localized: "Select Next Occurrence"), #selector(tv.selectNextOccurrence(_:)), "d"))
        cursors.addItem(item(String(localized: "Select All Occurrences"), #selector(tv.selectAllOccurrences(_:)), "g", [.command, .control]))
        cursors.addItem(.separator())
        cursors.addItem(item(String(localized: "Add Cursor Above"), #selector(tv.addCursorAbove(_:)), upKey, [.control, .shift]))
        cursors.addItem(item(String(localized: "Add Cursor Below"), #selector(tv.addCursorBelow(_:)), downKey, [.control, .shift]))
        cursors.addItem(item(String(localized: "Split Selection into Lines"), #selector(tv.splitSelectionIntoLines(_:)), "l", [.command, .shift]))
        cursors.addItem(.separator())
        cursors.addItem(item(String(localized: "Single Cursor"), #selector(tv.singleCursor(_:))))
        menu.addItem(submenuItem(cursors))

        let left = String(Character(UnicodeScalar(NSLeftArrowFunctionKey)!))
        let right = String(Character(UnicodeScalar(NSRightArrowFunctionKey)!))
        let subwords = NSMenu(title: String(localized: "Subwords"))
        subwords.addItem(item(String(localized: "Move to Previous Subword"), #selector(tv.moveSubwordLeft(_:)), left, [.control, .option]))
        subwords.addItem(item(String(localized: "Move to Next Subword"), #selector(tv.moveSubwordRight(_:)), right, [.control, .option]))
        subwords.addItem(item(String(localized: "Select to Previous Subword"), #selector(tv.moveSubwordLeftAndModifySelection(_:)), left, [.control, .option, .shift]))
        subwords.addItem(item(String(localized: "Select to Next Subword"), #selector(tv.moveSubwordRightAndModifySelection(_:)), right, [.control, .option, .shift]))
        menu.addItem(submenuItem(subwords))

        let brackets = NSMenu(title: String(localized: "Brackets"))
        brackets.addItem(item(String(localized: "Jump to Matching Bracket"), #selector(EditorViewController.jumpToMatchingBracket(_:)), "m", [.control]))
        brackets.addItem(item(String(localized: "Select Inside Brackets"), #selector(EditorViewController.selectInsideBrackets(_:)), "b", [.command, .shift]))
        menu.addItem(submenuItem(brackets))
        menu.addItem(item(String(localized: "Auto-Close Brackets"), #selector(tv.toggleAutoPairing(_:))))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Complete Word"), #selector(NSTextView.complete(_:)), "\u{1b}", [.option]))
        menu.addItem(item(String(localized: "Show Completions While Typing"), #selector(tv.toggleAutoCompletion(_:))))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Read-Only"), #selector(AppDelegate.toggleReadOnly(_:)), "r", [.command, .shift]))
        return menu
    }

    private static func textMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "Text"))
        let vc = EditorViewController.self
        let up = String(Character(UnicodeScalar(NSUpArrowFunctionKey)!))
        let down = String(Character(UnicodeScalar(NSDownArrowFunctionKey)!))

        menu.addItem(item(String(localized: "Toggle Comment"), #selector(vc.toggleComment(_:)), "/"))
        menu.addItem(item(String(localized: "Indent"), #selector(vc.indentLines(_:)), "]"))
        menu.addItem(item(String(localized: "Outdent"), #selector(vc.outdentLines(_:)), "["))
        menu.addItem(.separator())

        let sort = NSMenu(title: String(localized: "Sort"))
        sort.addItem(item(String(localized: "Sort Ascending"), #selector(vc.sortLinesAscending(_:))))
        sort.addItem(item(String(localized: "Sort Descending"), #selector(vc.sortLinesDescending(_:))))
        sort.addItem(item(String(localized: "Sort by Length"), #selector(vc.sortLinesByLength(_:))))
        sort.addItem(item(String(localized: "Sort by Length, Longest First"), #selector(vc.sortLinesByLengthDescending(_:))))
        sort.addItem(.separator())
        sort.addItem(item(String(localized: "Ignore Case"), #selector(vc.toggleSortIgnoresCase(_:))))
        sort.addItem(item(String(localized: "Sort Numbers Numerically"), #selector(vc.toggleSortNumeric(_:))))
        menu.addItem(submenuItem(sort))
        menu.addItem(item(String(localized: "Sort by Pattern…"), #selector(vc.sortLinesByPattern(_:))))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Delete Duplicate Lines"), #selector(vc.removeDuplicateLines(_:))))
        menu.addItem(item(String(localized: "Delete Adjacent Duplicate Lines"), #selector(vc.removeAdjacentDuplicateLines(_:))))
        menu.addItem(item(String(localized: "Reverse Lines"), #selector(vc.reverseLines(_:))))
        menu.addItem(item(String(localized: "Shuffle Lines"), #selector(vc.shuffleLines(_:))))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Move Lines Up"), #selector(vc.moveLinesUp(_:)), up, [.command, .option]))
        menu.addItem(item(String(localized: "Move Lines Down"), #selector(vc.moveLinesDown(_:)), down, [.command, .option]))
        // Xcode 的键位 ⌥⌘[ / ⌥⌘]：不显示，快捷键照样有效（设置里可改）
        menu.addItem(hiddenAlternate(String(localized: "Move Lines Up (Xcode Shortcut)"), #selector(vc.moveLinesUp(_:)), "[", [.command, .option]))
        menu.addItem(hiddenAlternate(String(localized: "Move Lines Down (Xcode Shortcut)"), #selector(vc.moveLinesDown(_:)), "]", [.command, .option]))
        menu.addItem(item(String(localized: "Duplicate Lines"), #selector(vc.duplicateLines(_:)), "d", [.command, .shift]))
        menu.addItem(item(String(localized: "Delete Lines"), #selector(vc.deleteLines(_:)), "k", [.command, .shift]))
        menu.addItem(item(String(localized: "Join Lines"), #selector(vc.joinLines(_:)), "j", [.command, .control]))
        menu.addItem(item(String(localized: "Reflow Paragraph"), #selector(vc.reflowParagraph(_:)), "q", [.control]))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Trim Trailing Whitespace"), #selector(vc.trimTrailingWhitespace(_:))))
        menu.addItem(item(String(localized: "Delete Blank Lines"), #selector(vc.removeBlankLines(_:))))
        menu.addItem(item(String(localized: "Filter Lines…"), #selector(vc.filterLines(_:))))
        menu.addItem(item(String(localized: "Filter Through Shell Command…"), #selector(vc.filterThroughShell(_:)), "|", [.command, .option]))
        menu.addItem(item(String(localized: "Format Now"), #selector(vc.formatNow(_:))))
        menu.addItem(.separator())

        let snippets = NSMenu(title: String(localized: "Insert Snippet"))
        snippets.delegate = SnippetMenuDelegate.shared
        menu.addItem(submenuItem(snippets))
        menu.addItem(.separator())

        let caseMenu = NSMenu(title: String(localized: "Change Case"))
        caseMenu.addItem(item(String(localized: "Uppercase"), #selector(vc.convertToUppercase(_:))))
        caseMenu.addItem(item(String(localized: "Lowercase"), #selector(vc.convertToLowercase(_:))))
        caseMenu.addItem(item(String(localized: "Capitalize"), #selector(vc.convertToCapitalized(_:))))
        caseMenu.addItem(.separator())
        caseMenu.addItem(item("camelCase", #selector(vc.convertToCamelCase(_:))))
        caseMenu.addItem(item("snake_case", #selector(vc.convertToSnakeCase(_:))))
        caseMenu.addItem(item("kebab-case", #selector(vc.convertToKebabCase(_:))))
        menu.addItem(submenuItem(caseMenu))
        menu.addItem(submenuItem(transformMenu()))
        menu.addItem(submenuItem(wrapMenu()))
        menu.addItem(.separator())

        let git = NSMenu(title: String(localized: "Git Changes"))
        git.addItem(item(String(localized: "Next Change"), #selector(vc.nextGitChange(_:)), down, [.control, .option]))
        git.addItem(item(String(localized: "Previous Change"), #selector(vc.previousGitChange(_:)), up, [.control, .option]))
        git.addItem(.separator())
        git.addItem(item(String(localized: "Show Change"), #selector(vc.showGitChangeAtCursor(_:))))
        git.addItem(item(String(localized: "Revert Change"), #selector(vc.revertGitChange(_:))))
        git.addItem(.separator())
        git.addItem(item(String(localized: "Compare with Last Commit"), #selector(vc.compareWithLastCommit(_:))))
        git.addItem(item(String(localized: "Revert File to Last Commit…"), #selector(vc.revertFileToLastCommit(_:))))
        menu.addItem(submenuItem(git))
        return menu
    }

    /// 「文本 › 变换」
    private static func transformMenu() -> NSMenu {
        let vc = EditorViewController.self
        let menu = NSMenu(title: String(localized: "Transform"))
        func transform(_ title: String, _ kind: TextTransform) -> NSMenuItem {
            let menuItem = item(title, #selector(vc.transformText(_:)))
            menuItem.tag = TextTransform.allCases.firstIndex(of: kind)!
            return menuItem
        }
        menu.addItem(transform(String(localized: "To Fullwidth"), .toFullwidth))
        menu.addItem(transform(String(localized: "To Halfwidth"), .toHalfwidth))
        menu.addItem(transform(String(localized: "Letters and Digits to Fullwidth"), .toFullwidthAlphanumerics))
        menu.addItem(transform(String(localized: "Letters and Digits to Halfwidth"), .toHalfwidthAlphanumerics))
        menu.addItem(.separator())
        let normalization = NSMenu(title: String(localized: "Unicode Normalization"))
        normalization.addItem(transform("NFC", .nfc))
        normalization.addItem(transform("NFD", .nfd))
        normalization.addItem(transform("NFKC", .nfkc))
        normalization.addItem(transform("NFKD", .nfkd))
        normalization.addItem(transform("NFKC Casefold", .nfkcCasefold))
        menu.addItem(submenuItem(normalization))
        menu.addItem(.separator())
        menu.addItem(transform(String(localized: "URL Encode"), .urlEncode))
        menu.addItem(transform(String(localized: "URL Decode"), .urlDecode))
        menu.addItem(transform(String(localized: "Base64 Encode"), .base64Encode))
        menu.addItem(transform(String(localized: "Base64 Decode"), .base64Decode))
        menu.addItem(transform(String(localized: "Encode HTML Entities"), .htmlEncode))
        menu.addItem(transform(String(localized: "Decode HTML Entities"), .htmlDecode))
        menu.addItem(transform(String(localized: "Escape as JSON String"), .jsonEscape))
        menu.addItem(transform(String(localized: "Unescape JSON String"), .jsonUnescape))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Format JSON"), #selector(vc.formatJSON(_:))))
        menu.addItem(item(String(localized: "Minify JSON"), #selector(vc.minifyJSON(_:))))
        menu.addItem(item(String(localized: "Format XML"), #selector(vc.formatXML(_:))))
        menu.addItem(item(String(localized: "Minify XML"), #selector(vc.minifyXML(_:))))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Convert Indentation to Spaces"), #selector(vc.convertIndentationToSpaces(_:))))
        menu.addItem(item(String(localized: "Convert Indentation to Tabs"), #selector(vc.convertIndentationToTabs(_:))))
        menu.addItem(item(String(localized: "Merge Blank Lines"), #selector(vc.mergeBlankLines(_:))))
        menu.addItem(item(String(localized: "Add Prefix / Suffix…"), #selector(vc.addLinePrefixSuffix(_:))))
        menu.addItem(item(String(localized: "Number Lines…"), #selector(vc.numberLines(_:))))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Count Duplicate Lines"), #selector(vc.countDuplicateLines(_:))))
        return menu
    }

    /// 「文本 › 包裹选区」
    private static func wrapMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "Wrap Selection"))
        for (index, opening) in ["\"", "'", "`", "(", "[", "{"].enumerated() {
            let menuItem = item("\(opening) … \(TextTransforms.closing(for: opening))", #selector(EditorViewController.wrapSelection(_:)))
            menuItem.representedObject = opening
            menuItem.tag = index
            menu.addItem(menuItem)
        }
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Custom…"), #selector(EditorViewController.wrapSelectionCustom(_:))))
        return menu
    }

    private static func formatMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "Format"))

        let lineEndings = NSMenu(title: String(localized: "Line Endings"))
        for ending in LineEnding.allCases {
            let menuItem = item(ending.menuTitle, #selector(EditorViewController.changeLineEnding(_:)))
            menuItem.tag = ending.tag
            lineEndings.addItem(menuItem)
        }
        menu.addItem(submenuItem(lineEndings))

        let encodings = NSMenu(title: String(localized: "Text Encoding"))
        for (index, encoding) in FileEncoding.presets.enumerated() {
            let menuItem = item(encoding.name, #selector(EditorViewController.changeEncoding(_:)))
            menuItem.tag = index
            encodings.addItem(menuItem)
        }
        menu.addItem(submenuItem(encodings))

        let syntaxes = NSMenu(title: String(localized: "Syntax"))
        syntaxes.delegate = DynamicMenus.shared
        DynamicMenus.shared.syntaxMenu = syntaxes
        DynamicMenus.shared.menuNeedsUpdate(syntaxes)
        menu.addItem(submenuItem(syntaxes))
        menu.addItem(.separator())
        menu.addItem(submenuItem(markdownFormatMenu(title: "Markdown", showsShortcuts: true)))
        menu.addItem(item(String(localized: "Format Markdown Tables"), #selector(EditorViewController.formatMarkdownTables(_:)), "t", [.command, .option]))
        return menu
    }

    /// Markdown 格式命令：「格式 › Markdown」和右键菜单的「格式」共用（右键菜单里不显示快捷键）
    static func markdownFormatMenu(title: String, showsShortcuts: Bool) -> NSMenu {
        let vc = EditorViewController.self
        let menu = NSMenu(title: title)
        let inline = [(String(localized: "Bold"), "b"), (String(localized: "Italic"), "i"), (String(localized: "Strikethrough"), ""), (String(localized: "Inline Code"), "")]
        for (tag, (name, key)) in inline.enumerated() {
            let menuItem = item(name, #selector(vc.toggleMarkdownStyle(_:)), showsShortcuts ? key : "")
            menuItem.tag = tag
            menu.addItem(menuItem)
        }
        menu.addItem(item(String(localized: "Link"), #selector(vc.insertMarkdownLink(_:)), showsShortcuts ? "k" : ""))
        menu.addItem(.separator())
        let blocks = [String(localized: "Heading 1"), String(localized: "Heading 2"), String(localized: "Heading 3"), String(localized: "Body"),
                      String(localized: "Bulleted List"), String(localized: "Numbered List"), String(localized: "Task List"), String(localized: "Block Quote")]
        for (tag, name) in blocks.enumerated() {
            if tag == 4 { menu.addItem(.separator()) }
            let menuItem = item(name, #selector(vc.applyMarkdownBlockStyle(_:)))
            menuItem.tag = tag
            menu.addItem(menuItem)
        }
        return menu
    }

    private static func viewMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "View"))
        menu.addItem(item(String(localized: "Command Palette…"), #selector(AppDelegate.showCommandPalette(_:)), "p", [.command, .shift]))
        menu.addItem(item(String(localized: "Hide Sidebar"), #selector(ProjectWindowController.toggleProjectSidebar(_:)), "s", [.command, .control]))
        menu.addItem(item(String(localized: "Go to Symbol…"), #selector(EditorViewController.showOutlinePalette(_:)), "6", [.control]))
        menu.addItem(item(String(localized: "Go to Line…"), #selector(EditorViewController.goToLine(_:)), "l"))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Toggle Markdown Preview"), #selector(EditorViewController.cycleMarkdownPreview(_:)), "v", [.command, .shift]))
        let preview = NSMenu(title: String(localized: "Markdown Preview"))
        for (index, mode) in MarkdownPreviewMode.allCases.enumerated() {
            let modeItem = item(mode.title, #selector(EditorViewController.changeMarkdownPreviewMode(_:)))
            modeItem.tag = index
            preview.addItem(modeItem)
        }
        menu.addItem(submenuItem(preview))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Use Preview Tabs"), #selector(AppDelegate.togglePreviewTabs(_:))))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Wrap Lines"), #selector(AppDelegate.toggleWrapsLines(_:)), "w", [.command, .option]))
        menu.addItem(item(String(localized: "Show Line Numbers"), #selector(AppDelegate.toggleLineNumbers(_:)), "l", [.command, .option]))
        menu.addItem(item(String(localized: "Show Invisibles"), #selector(AppDelegate.toggleInvisibles(_:)), "i", [.command, .option]))
        menu.addItem(item(String(localized: "Show Indent Guides"), #selector(AppDelegate.toggleIndentGuides(_:))))
        menu.addItem(item(String(localized: "Sticky Scroll"), #selector(AppDelegate.toggleStickyScroll(_:))))
        menu.addItem(item(String(localized: "Highlight Other Instances of Selected Text"), #selector(AppDelegate.toggleSelectionInstances(_:))))
        menu.addItem(item(String(localized: "Show Text Statistics"), #selector(AppDelegate.toggleStatistics(_:))))

        let left = String(Character(UnicodeScalar(NSLeftArrowFunctionKey)!))
        let right = String(Character(UnicodeScalar(NSRightArrowFunctionKey)!))
        let folding = NSMenu(title: String(localized: "Folding"))
        folding.addItem(item(String(localized: "Fold"), #selector(EditorViewController.foldCurrentBlock(_:)), left, [.command, .option]))
        folding.addItem(item(String(localized: "Unfold"), #selector(EditorViewController.unfoldCurrentBlock(_:)), right, [.command, .option]))
        folding.addItem(item(String(localized: "Fold All"), #selector(EditorViewController.foldAllBlocks(_:)), left, [.command, .option, .shift]))
        folding.addItem(item(String(localized: "Unfold All"), #selector(EditorViewController.unfoldAllBlocks(_:)), right, [.command, .option, .shift]))
        menu.addItem(submenuItem(folding))
        let split = NSMenu(title: String(localized: "Split Editor"))
        let sv = SplitEditorViewController.self
        split.addItem(item(String(localized: "Split Right"), #selector(sv.splitEditorRight(_:)), "\\"))
        split.addItem(item(String(localized: "Split Down"), #selector(sv.splitEditorDown(_:)), "\\", [.command, .option]))
        split.addItem(item(String(localized: "Open File in Split…"), #selector(sv.openFileInSplit(_:))))
        split.addItem(.separator())
        split.addItem(item(String(localized: "Focus Other Pane"), #selector(sv.focusOtherPane(_:)), "`", [.command, .option]))
        split.addItem(item(String(localized: "Close Split"), #selector(sv.closeSplit(_:)), "\\", [.command, .control]))
        menu.addItem(submenuItem(split))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Zoom In"), #selector(AppDelegate.increaseFontSize(_:)), "+"))
        menu.addItem(hiddenAlternate(String(localized: "Zoom In (⌘=)"), #selector(AppDelegate.increaseFontSize(_:)), "="))
        menu.addItem(item(String(localized: "Zoom Out"), #selector(AppDelegate.decreaseFontSize(_:)), "-"))
        menu.addItem(item(String(localized: "Actual Size"), #selector(AppDelegate.resetFontSize(_:)), "0"))
        menu.addItem(.separator())

        let themes = NSMenu(title: String(localized: "Theme"))
        themes.delegate = DynamicMenus.shared
        DynamicMenus.shared.themeMenu = themes
        DynamicMenus.shared.menuNeedsUpdate(themes)
        menu.addItem(submenuItem(themes))
        menu.addItem(.separator())
        let writing = NSMenu(title: String(localized: "Focused Writing"))
        writing.addItem(item(String(localized: "Write in Full Screen"), #selector(EditorViewController.toggleWritingMode(_:)), "f", [.command, .control, .shift]))
        writing.addItem(.separator())
        writing.addItem(item(String(localized: "Typewriter Scrolling"), #selector(AppDelegate.toggleTypewriterScrolling(_:))))
        writing.addItem(item(String(localized: "Dim Other Paragraphs"), #selector(AppDelegate.toggleDimsOtherParagraphs(_:))))
        menu.addItem(submenuItem(writing))
        menu.addItem(item(String(localized: "Enter Full Screen"), #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]))
        return menu
    }

    private static func windowMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "Window"))
        menu.addItem(item(String(localized: "Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m"))
        menu.addItem(item(String(localized: "Zoom"), #selector(NSWindow.performZoom(_:))))
        menu.addItem(.separator())
        let pwc = ProjectWindowController.self
        menu.addItem(item(String(localized: "Next Tab"), #selector(pwc.selectNextTab(_:)), "}"))
        menu.addItem(item(String(localized: "Previous Tab"), #selector(pwc.selectPreviousTab(_:)), "{"))
        menu.addItem(item(String(localized: "Recently Used Tab"), #selector(pwc.selectRecentTab(_:)), "\t", [.control]))
        menu.addItem(item(String(localized: "Show All Tabs"), #selector(NSWindow.toggleTabOverview(_:)), "\\", [.command, .shift]))
        let numbers = NSMenu(title: String(localized: "Go to Tab"))
        for number in 1...9 {
            let menuItem = item(number == 9 ? String(localized: "Last Tab") : String(localized: "Tab \(number)"), #selector(pwc.selectTabByNumber(_:)), "\(number)")
            menuItem.tag = number
            numbers.addItem(menuItem)
        }
        menu.addItem(submenuItem(numbers))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Bring All to Front"), #selector(NSApplication.arrangeInFront(_:))))
        return menu
    }

    private static func helpMenu() -> NSMenu {
        let name = ProcessInfo.processInfo.processName
        let menu = NSMenu(title: String(localized: "Help"))
        menu.addItem(item(String(localized: "\(name) Help"), #selector(AppDelegate.showHelp(_:)), "?"))
        return menu
    }

    // MARK: 工具

    /// 同一命令的第二个快捷键：菜单里不显示，按键仍有效；单独的标识，不影响主菜单项已有的自定义
    private static func hiddenAlternate(_ title: String, _ action: Selector, _ key: String,
                                        _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
        let menuItem = item(title, action, key, modifiers)
        menuItem.isHidden = true
        menuItem.allowsKeyEquivalentWhenHidden = true
        menuItem.identifier = NSUserInterfaceItemIdentifier(NSStringFromSelector(action) + "#alternate")
        return menuItem
    }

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
            menu.addItem(MainMenu.makeItem(String(localized: "Match System Appearance"), #selector(AppDelegate.toggleFollowSystemAppearance(_:))))
            menu.addItem(MainMenu.makeItem(String(localized: "Theme Settings…"), #selector(AppDelegate.showAppearanceSettings(_:))))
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
