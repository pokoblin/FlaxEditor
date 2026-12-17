import AppKit

/// 单文件窗口用系统标签，系统标签的右键菜单没有公开的扩展入口。
/// 右键（或 ⌃ 点按）标签时先向系统的标签按钮（NSTabButton）要它的菜单，
/// 在后面加上「在 Finder 中显示」「拷贝路径」再弹出，系统原有的项保持不变。
/// 系统菜单里各项的 target 就是被点的那个标签的窗口，由此找到对应的文档
enum SystemTabContextMenu {
    private static var monitor: Any?
    private static let tabButtonClass: AnyClass? = NSClassFromString("NSTabButton")

    static func install() {
        guard monitor == nil, tabButtonClass != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { event in
            if event.type == .leftMouseDown, !event.modifierFlags.contains(.control) { return event }
            return showMenu(for: event) ? nil : event
        }
    }

    private static func showMenu(for event: NSEvent) -> Bool {
        guard let tabButtonClass, let frame = event.window?.contentView?.superview,
              var view = frame.hitTest(event.locationInWindow) else { return false }
        while !view.isKind(of: tabButtonClass) {
            guard let superview = view.superview else { return false }
            view = superview
        }
        guard let menu = view.menu(for: event),
              let tabWindow = menu.items.lazy.compactMap({ $0.target as? NSWindow }).first,
              tabWindow.windowController is DocumentWindowController,
              let document = tabWindow.windowController?.document as? Document else { return false }

        let url = document.fileURL
        menu.addItem(.separator())
        for (title, action) in [(String(localized: "Show in Finder"), #selector(Handler.revealInFinder(_:))),
                                (String(localized: "Copy Path"), #selector(Handler.copyPath(_:)))] {
            let item = NSMenuItem(title: title, action: url == nil ? nil : action, keyEquivalent: "")
            item.target = Handler.shared
            item.representedObject = url
            menu.addItem(item)
        }
        NSMenu.popUpContextMenu(menu, with: event, for: view)
        return true
    }

    private final class Handler: NSObject {
        static let shared = Handler()

        @objc func revealInFinder(_ sender: NSMenuItem) {
            guard let url = sender.representedObject as? URL else { return }
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }

        @objc func copyPath(_ sender: NSMenuItem) {
            guard let url = sender.representedObject as? URL else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(url.path, forType: .string)
        }
    }
}
