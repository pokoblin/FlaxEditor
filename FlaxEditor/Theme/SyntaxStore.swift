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
    # FlaxEditor 自定义语法

    把语法定义 `.json` 放在这个文件夹里，保存后自动重新加载。`name` 与内置语言相同时覆盖内置定义，不同时新增一种语言。
    读取或编译出错的文件会在「设置 › 语法」里标红并显示原因。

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

    - 规则键：comments strings characters attributes keywords values commands types variables numbers
    - 每条规则三选一：`words`（词表）、`regex`（正则）、`begin` / `end`（配对，可带 `escape`、`multiline`），都可加 `"ignoreCase": true`
    - 没写 comments 时由 `lineComment` / `blockComment` 生成
    - 内置定义可作参考：在「设置 › 语法」里选中一种内置语言，点「拷贝内置定义到此文件夹」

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
