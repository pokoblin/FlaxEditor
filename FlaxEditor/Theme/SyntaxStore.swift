import AppKit
import EditorCore

extension Notification.Name {
    /// 语法定义重新加载（用户文件夹改动、扩展名映射修改）
    static let syntaxDefinitionsDidChange = Notification.Name("FlaxSyntaxDefinitionsDidChange")
}

/// 自定义语法：~/Library/Application Support/FlaxEditor/Syntaxes/*.json，文件夹改动后自动重新加载
final class SyntaxStore {
    static let shared = SyntaxStore()

    private var watcher: FileWatcher?

    var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FlaxEditor/Syntaxes", isDirectory: true)
    }

    /// 启动时加载用户定义并开始监听
    func start() {
        reload()
        guard watcher == nil, FileManager.default.fileExists(atPath: directory.path) else { return }
        watcher = FileWatcher(path: directory.path) { [weak self] _, _ in self?.reload() }
    }

    func reload() {
        SyntaxDefinitions.reload(userDirectory: directory, extensionOverrides: EditorSettings.shared.extensionOverrides)
        NotificationCenter.default.post(name: .syntaxDefinitionsDidChange, object: self)
    }

    /// 建好文件夹（附格式说明）并开始监听
    func prepareDirectory() throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let readme = directory.appendingPathComponent("README.md")
        if !FileManager.default.fileExists(atPath: readme.path) {
            try Self.readme.write(to: readme, atomically: true, encoding: .utf8)
        }
        if watcher == nil {
            watcher = FileWatcher(path: directory.path) { [weak self] _, _ in self?.reload() }
        }
        return directory
    }

    private static let readme = #"""
    # FlaxEditor Custom Syntaxes

    Put syntax definition `.json` files in this folder; they reload automatically when saved. A file whose `name` matches a built-in language replaces it; otherwise it adds a new language.
    Files that fail to load or compile are shown in red with the reason in Settings › Syntax.

    ```json
    {
      "name": "Toy",
      "extensions": ["toy"],
      "filenames": ["Toyfile"],
      "interpreters": ["toy"],
      "lineComment": "#",
      "blockComment": { "begin": "/*", "end": "*/" },
      "keywords": [ { "words": ["if", "else", "fn"] } ],
      "strings":  [ { "begin": "\"", "end": "\"", "escape": "\\" } ],
      "numbers":  [ { "regex": "\\b\\d+(\\.\\d+)?\\b" } ],
      "outline":  [ { "regex": "^\\s*fn\\s+(\\w+)", "name": 1, "kind": "function" } ],
      "pairs": ["()", "[]", "{}", "\"\""],
      "indent": { "increase": "[{(\\[]\\s*$", "decrease": "^\\s*[})\\]]" }
    }
    ```

    - Rule keys: comments strings characters attributes keywords values commands types variables numbers
    - Each rule uses one of `words` (a word list), `regex`, or `begin` / `end` (a pair, optionally with `escape` and `multiline`); any can add `"ignoreCase": true`
    - Without `comments`, they are generated from `lineComment` / `blockComment`
    - Built-in definitions make good starting points: select a built-in language in Settings › Syntax and click “Copy Built-in Definitions to Custom Folder”

    """#

    /// 把内置定义拷贝到用户文件夹（作为修改的起点），返回拷贝后的文件
    func copyBuiltIn(named name: String) throws -> URL? {
        guard let source = SyntaxDefinitions.builtInDirectory else { return nil }
        let files = (try? FileManager.default.contentsOfDirectory(at: source, includingPropertiesForKeys: nil)) ?? []
        for url in files where url.pathExtension == "json" {
            guard let data = try? Data(contentsOf: url), let file = try? JSONDecoder().decode(SyntaxFile.self, from: data),
                  file.name == name else { continue }
            let target = try prepareDirectory().appendingPathComponent(url.lastPathComponent)
            if !FileManager.default.fileExists(atPath: target.path) { try data.write(to: target) }
            return target
        }
        return nil
    }
}
