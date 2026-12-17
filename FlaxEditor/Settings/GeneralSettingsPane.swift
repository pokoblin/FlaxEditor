import AppKit

/// 「通用」：语言、启动、窗口标签、iCloud、设置的导入导出
final class GeneralSettingsPane: SettingsPane {
    override func loadView() {
        title = String(localized: "General")
        let launch = popup(LaunchBehavior.allCases.map { ($0.title, $0) },
                           get: { [settings] in settings.launchBehavior }, set: { [settings] in settings.launchBehavior = $0 })

        let preview = checkbox(String(localized: "Use preview tabs (click to preview; edit or double-click to keep)"),
                               get: { ProjectWindowController.previewTabsEnabled },
                               set: { ProjectWindowController.previewTabsEnabled = $0 })
        let closeWindow = checkbox(String(localized: "Close the project window when its last tab closes"), \.closesWindowWithLastTab)

        let languages = [(String(localized: "Match System"), "")] + AppLanguage.supported.map { ($0.name, $0.code) }
        let language = popup(languages, get: { AppLanguage.selected }, set: { [weak self] code in
            guard code != AppLanguage.selected else { return }
            AppLanguage.selected = code
            AppLanguage.confirmRestart(in: self?.view.window)
        })
        let languageNote = label(String(localized: "Takes effect after restarting FlaxEditor"), secondary: true)

        let sync = SettingsSyncController.shared
        let syncStatus = label("", secondary: true)
        let updateStatus = {
            if !ICloudDrive.isAvailable {
                syncStatus.stringValue = String(localized: "iCloud Drive is turned off on this Mac")
            } else if sync.isEnabled, let error = sync.lastError {
                syncStatus.stringValue = String(localized: "Couldn’t sync: \(error)")
            } else if sync.isEnabled, let date = sync.lastSyncDate {
                let when = date.formatted(.relative(presentation: .named))
                syncStatus.stringValue = String(localized: "Saved in iCloud Drive › FlaxEditor. Last synced \(when)")
            } else {
                syncStatus.stringValue = String(localized: "Saved in iCloud Drive › FlaxEditor")
            }
        }
        let syncSettings = checkbox(String(localized: "Sync settings with my other Macs"),
                                    get: { sync.isEnabled }, set: { sync.isEnabled = $0; updateStatus() })
        onRefresh {
            syncSettings.isEnabled = ICloudDrive.isAvailable
            updateStatus()
        }

        let untitledClose = popup(UntitledCloseBehavior.allCases.map { ($0.title, $0) },
                                  get: { [settings] in settings.untitledCloseBehavior },
                                  set: { [settings] in settings.untitledCloseBehavior = $0 })
        let untitledCloseNote = label(String(localized: "Drafts go to iCloud Drive › FlaxEditor › Drafts. Text you don’t save can still be reopened with ⇧⌘T until you quit."), secondary: true)

        let grid = form([
            (String(localized: "Language"), row([language, languageNote], spacing: 8)),
            (String(localized: "On Launch"), launch),
            (String(localized: "Editor Tabs"), column([preview, closeWindow])),
            (String(localized: "Closing Untitled Documents"), column([untitledClose, untitledCloseNote], spacing: 3)),
            ("iCloud Drive", column([syncSettings, syncStatus], spacing: 3)),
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
