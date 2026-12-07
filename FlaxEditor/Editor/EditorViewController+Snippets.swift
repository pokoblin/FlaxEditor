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
        let readme = directory.appendingPathComponent("README.md")
        if !FileManager.default.fileExists(atPath: readme.path) {
            try Self.readme.write(to: readme, atomically: true, encoding: .utf8)
        }
        return directory
    }

    private static let readme = """
    # FlaxEditor Snippets

    Put `.json` files in this folder; changes take effect immediately. A snippet here replaces the built-in one with the same prefix and language.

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

    - `scope`: the language name as shown in Format › Syntax. Set it on the file or on a single snippet (string or array); omit it for all languages
    - `prefix`: type the prefix in the editor and press Tab to expand
    - `body`: a string or an array of lines; `\\t` becomes the document’s indentation, and continuation lines get the current line’s indentation
    - `$1`, `${1:default text}`: Tab / ⇧Tab move between them, fields with the same number are edited together; `$0` is the final position; Esc ends
    - Variables: `${SELECTION}` (the selected text), `${CLIPBOARD}`, `${DATE}`, `${TIME}`, `${FILENAME}`, with optional defaults like `${SELECTION:default}`
    - `\\$` and `\\}` insert the literal characters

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
            menu.addItem(withTitle: String(localized: "No open file"), action: nil, keyEquivalent: "")
        } else if snippets.isEmpty {
            menu.addItem(withTitle: String(localized: "No snippets for this language"), action: nil, keyEquivalent: "")
        }
        if editor != nil {
            for snippet in snippets {
                let title = snippet.name == snippet.prefix ? snippet.name : "\(snippet.name)  \(snippet.prefix)"
                let item = NSMenuItem(title: title, action: #selector(EditorViewController.insertSnippetFromMenu(_:)), keyEquivalent: "")
                item.representedObject = snippet
                item.toolTip = String(localized: "You can also type \(snippet.prefix) and press Tab")
                menu.addItem(item)
            }
        }
        for error in library.errors {
            let item = NSMenuItem(title: "⚠︎ \(error)", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: String(localized: "Open Snippets Folder"), action: #selector(EditorViewController.openSnippetsFolder(_:)), keyEquivalent: ""))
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
