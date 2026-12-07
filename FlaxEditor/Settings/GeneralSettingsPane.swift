import AppKit

/// 「通用」：启动、标签、新文档、打开文件
final class GeneralSettingsPane: SettingsPane {
    override func loadView() {
        title = String(localized: "General")
        let launch = popup(LaunchBehavior.allCases.map { ($0.title, $0) },
                           get: { [settings] in settings.launchBehavior }, set: { [settings] in settings.launchBehavior = $0 })

        let preview = checkbox(String(localized: "Use preview tabs (click to preview; edit or double-click to keep)"),
                               get: { ProjectWindowController.previewTabsEnabled },
                               set: { ProjectWindowController.previewTabsEnabled = $0 })
        let closeWindow = checkbox(String(localized: "Close the project window when its last tab closes"), \.closesWindowWithLastTab)

        let encoding = popup(FileEncoding.presets.map { ($0.name, $0) },
                             get: { [settings] in settings.newDocumentEncoding }, set: { [settings] in settings.newDocumentEncoding = $0 })
        let lineEnding = popup(LineEnding.allCases.map { ($0.menuTitle, $0) },
                               get: { [settings] in settings.newDocumentLineEnding }, set: { [settings] in settings.newDocumentLineEnding = $0 })

        let gb = checkbox(String(localized: "Read non-UTF-8 files as GB18030 first"), \.prefersGB18030)
        let gbNote = label(String(localized: "When off, the encoding is detected from GB18030, Big5, Shift_JIS, EUC-KR and Windows-1252 based on the content"), secondary: true)

        let languages = [(String(localized: "Match System"), "")] + AppLanguage.supported.map { ($0.name, $0.code) }
        let language = popup(languages, get: { AppLanguage.selected }, set: { [weak self] code in
            guard code != AppLanguage.selected else { return }
            AppLanguage.selected = code
            AppLanguage.confirmRestart(in: self?.view.window)
        })
        let languageNote = label(String(localized: "Takes effect after restarting FlaxEditor"), secondary: true)

        let grid = form([
            (String(localized: "Language"), row([language, languageNote], spacing: 8)),
            (String(localized: "On Launch"), launch),
            (String(localized: "Editor Tabs"), column([preview, closeWindow])),
            (String(localized: "New Document Encoding"), encoding),
            (String(localized: "New Document Line Endings"), lineEnding),
            (String(localized: "Opening Files"), column([gb, gbNote], spacing: 3)),
            (String(localized: "Settings"), column([
                row([
                    button(String(localized: "Export Settings…")) { [weak self] in SettingsTransfer.export(from: self?.view.window) },
                    button(String(localized: "Import Settings…")) { [weak self] in SettingsTransfer.importSettings(into: self?.view.window) },
                    button(String(localized: "Restore Default Settings…")) { [weak self] in SettingsTransfer.confirmResetToDefaults(in: self?.view.window) },
                ], spacing: 6),
                label(String(localized: "Exports JSON with all preferences, custom shortcuts and the current theme, optionally with custom themes, syntaxes and snippets"), secondary: true),
            ], spacing: 4)),
        ])
        setContent(grid, width: 560)
    }
}
