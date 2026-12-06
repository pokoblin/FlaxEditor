import AppKit
import EditorCore

/// 片段库：内置片段 + ~/Library/Application Support/FlaxEditor/Snippets/*.json。
/// 用户文件随时可能被改，读取结果最多缓存两秒。
final class SnippetStore {
    static let shared = SnippetStore()

    private var cached: SnippetLibrary?
    private var loadedAt = Date.distantPast

    var userDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("FlaxEditor/Snippets", isDirectory: true)
    }

    var library: SnippetLibrary {
        if let cached, Date().timeIntervalSince(loadedAt) < 2 { return cached }
        let directories = [SnippetLibrary.builtInDirectory, userDirectory].compactMap { $0 }
        let library = SnippetLibrary.load(directories: directories)
        cached = library
        loadedAt = Date()
        return library
    }

    /// 建好用户片段文件夹（附一份格式说明）
    func prepareUserDirectory() throws -> URL {
        let directory = userDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let readme = directory.appendingPathComponent("说明.md")
        if !FileManager.default.fileExists(atPath: readme.path) {
            try Self.readme.write(to: readme, atomically: true, encoding: .utf8)
        }
        return directory
    }

    private static let readme = """
    # FlaxEditor 代码片段

    把 `.json` 文件放在这个文件夹里即可，改完立即生效。前缀和语言都相同时，这里的片段覆盖内置片段。

    ```json
    {
      "scope": "Swift",
      "snippets": [
        {
          "name": "guard let",
          "prefix": "guard",
          "body": ["guard let ${1:value} = ${2:optional} else {", "\\t${3:return}", "}", "$0"]
        }
      ]
    }
    ```

    - `scope`：语言名，与「格式 › 语法」里的名称一致；可以写在文件上，也可以写在单个片段上（字符串或数组），省略表示所有语言
    - `prefix`：在编辑器里输入前缀后按 Tab 展开
    - `body`：字符串或按行的字符串数组；`\\t` 会换成文档的缩进，续行自动补上当前行的缩进
    - `$1`、`${1:默认文本}`：Tab / ⇧Tab 依次跳转，编号相同的几处同步编辑；`$0` 是最后停留的位置；Esc 结束跳转
    - 变量：`${SELECTION}`（选中的文本）、`${CLIPBOARD}`、`${DATE}`、`${TIME}`、`${FILENAME}`，可写默认值 `${SELECTION:默认}`
    - `\\$`、`\\}` 表示字面字符

    """
}

// MARK: - 编辑器接入

extension EditorViewController: EditorTextSource {
    var editingRules: EditingRules { document.syntax?.editing ?? .plainText }

    func snippet(matchingTextBefore text: String) -> Snippet? {
        SnippetStore.shared.library.match(textBeforeCaret: text, language: document.syntax?.name)
    }

    func snippetVariables() -> [String: String] {
        let now = Date()
        let date = DateFormatter()
        date.dateFormat = "yyyy-MM-dd"
        let time = DateFormatter()
        time.dateFormat = "HH:mm"
        var variables = [
            "DATE": date.string(from: now),
            "TIME": time.string(from: now),
            "CLIPBOARD": NSPasteboard.general.string(forType: .string) ?? "",
        ]
        if let name = document.fileURL?.lastPathComponent {
            variables["FILENAME"] = name
            variables["FILENAME_BASE"] = (name as NSString).deletingPathExtension
        }
        return variables
    }

    /// 「文本 › 插入片段」里的菜单项
    @objc func insertSnippetFromMenu(_ sender: NSMenuItem) {
        guard let snippet = sender.representedObject as? Snippet else { return }
        view.window?.makeFirstResponder(textView)
        textView.insertSnippet(snippet)
    }

    @objc func openSnippetsFolder(_ sender: Any?) {
        do {
            let directory = try SnippetStore.shared.prepareUserDirectory()
            NSWorkspace.shared.open(directory)
        } catch {
            presentError(error)
        }
    }
}

/// 「插入片段」子菜单：打开时按当前文档的语言重建
final class SnippetMenuDelegate: NSObject, NSMenuDelegate {
    static let shared = SnippetMenuDelegate()

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let editor = NSApp.keyWindow.flatMap(Self.editor(in:)) ?? NSApp.mainWindow.flatMap(Self.editor(in:))
        let library = SnippetStore.shared.library
        let snippets = library.snippets(for: editor?.document.syntax?.name)

        if editor == nil {
            menu.addItem(withTitle: "没有打开的文件", action: nil, keyEquivalent: "")
        } else if snippets.isEmpty {
            menu.addItem(withTitle: "当前语言没有片段", action: nil, keyEquivalent: "")
        }
        if editor != nil {
            for snippet in snippets {
                let title = snippet.name == snippet.prefix ? snippet.name : "\(snippet.name)　\(snippet.prefix)"
                let item = NSMenuItem(title: title, action: #selector(EditorViewController.insertSnippetFromMenu(_:)), keyEquivalent: "")
                item.representedObject = snippet
                item.toolTip = "输入 \(snippet.prefix) 后按 Tab 也能展开"
                menu.addItem(item)
            }
        }
        for error in library.errors {
            let item = NSMenuItem(title: "⚠︎ \(error)", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "打开片段文件夹", action: #selector(EditorViewController.openSnippetsFolder(_:)), keyEquivalent: ""))
    }

    /// 沿响应链找到当前的编辑器（视图控制器在其视图的响应链上）
    private static func editor(in window: NSWindow) -> EditorViewController? {
        var responder: NSResponder? = window.firstResponder
        while let current = responder {
            if let editor = current as? EditorViewController { return editor }
            responder = current.nextResponder
        }
        return nil
    }
}
