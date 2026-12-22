import AppKit
import EditorCore

/// 「编辑」：缩进、输入时的行为、单词补全
final class EditSettingsPane: SettingsPane {
    override func loadView() {
        title = String(localized: "Edit")

        let tabWidth = popup([2, 3, 4, 6, 8].map { ("\($0)", $0) }, get: { [settings] in settings.tabWidth },
                             set: { [settings] in settings.tabWidth = $0 })
        let indentKind = popup([(String(localized: "Spaces"), true), (String(localized: "Tabs"), false)], get: { [settings] in settings.insertsSpaces },
                               set: { [settings] in settings.insertsSpaces = $0 })
        let detect = checkbox(String(localized: "Detect from the file’s existing indentation"), \.detectsIndentation)

        let reflowWidth = popup([60, 72, 76, 80, 88, 100, 120].map { ("\($0)", $0) },
                                get: { [settings] in settings.reflowWidth }, set: { [settings] in settings.reflowWidth = $0 })
        let minPrefix = popup(EditorSettings.completionMinPrefixRange.map { ("\($0)", $0) },
                              get: { [settings] in settings.completionMinPrefix }, set: { [settings] in settings.completionMinPrefix = $0 })

        let grid = form([
            (String(localized: "Tab Width"), tabWidth),
            (String(localized: "Indent Using"), row([indentKind, detect], spacing: 12)),
            (".editorconfig", checkbox(String(localized: "Follow the project’s .editorconfig files"), \.usesEditorConfig)),
            (String(localized: "Typing"), column([
                checkbox(String(localized: "Auto-close brackets and quotes"), \.autoPairsBrackets),
                checkbox(String(localized: "Typing a quote or bracket wraps the selected text"), \.surroundsSelection),
                checkbox(String(localized: "Smart indent (by language, on Return and closing brackets)"), \.smartIndent),
                checkbox(String(localized: "Continue Markdown lists on Return"), \.continuesMarkdownLists),
            ])),
            (String(localized: "Word Completion"), column([
                row([checkbox(String(localized: "Show while typing, after"), \.completionEnabled), minPrefix, label(String(localized: "characters typed"))], spacing: 4),
                checkbox(String(localized: "Return also accepts (otherwise only Tab)"), \.completionAcceptsReturn),
                checkbox(String(localized: "Also in strings and comments"), \.completionInStringsAndComments),
                label(String(localized: "Press ⌥Esc to show it at any time"), secondary: true),
            ])),
            (String(localized: "Reflow Paragraph"), row([reflowWidth, label(String(localized: "columns"))], spacing: 4)),
        ])
        setContent(grid, width: 560)
    }
}
