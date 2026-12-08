import AppKit
import EditorCore

/// 「文件」：新文档的编码和换行符、打开时的编码判断、保存时的处理
final class FilesSettingsPane: SettingsPane {
    override func loadView() {
        title = String(localized: "Files")

        let encoding = popup(FileEncoding.presets.map { ($0.name, $0) },
                             get: { [settings] in settings.newDocumentEncoding }, set: { [settings] in settings.newDocumentEncoding = $0 })
        let lineEnding = popup(LineEnding.allCases.map { ($0.menuTitle, $0) },
                               get: { [settings] in settings.newDocumentLineEnding }, set: { [settings] in settings.newDocumentLineEnding = $0 })

        let grid = form([
            (String(localized: "New Document Encoding"), encoding),
            (String(localized: "New Document Line Endings"), lineEnding),
            (String(localized: "Opening Files"), column([
                checkbox(String(localized: "Read non-UTF-8 files as GB18030 first"), \.prefersGB18030),
                label(String(localized: "When off, the encoding is detected from GB18030, Big5, Shift_JIS, EUC-KR and Windows-1252 based on the content"), secondary: true),
            ], spacing: 3)),
            (String(localized: "On Save"), column([
                checkbox(String(localized: "Trim Trailing Whitespace"), \.trimsTrailingWhitespaceOnSave),
                checkbox(String(localized: "Ensure a final newline"), \.ensuresFinalNewlineOnSave),
                label(String(localized: "Applied only on ⌘S and Save As; autosave doesn’t change the text"), secondary: true),
            ])),
        ])
        setContent(grid, width: 560)
    }
}
