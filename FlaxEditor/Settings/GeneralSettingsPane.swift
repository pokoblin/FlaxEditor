import AppKit

/// 「通用」：启动、标签、新文档、打开文件
final class GeneralSettingsPane: SettingsPane {
    override func loadView() {
        title = "通用"
        let launch = popup(LaunchBehavior.allCases.map { ($0.title, $0) },
                           get: { [settings] in settings.launchBehavior }, set: { [settings] in settings.launchBehavior = $0 })

        let preview = checkbox("使用预览标签（单击浏览时替换，编辑或双击后固定）",
                               get: { ProjectWindowController.previewTabsEnabled },
                               set: { ProjectWindowController.previewTabsEnabled = $0 })
        let closeWindow = checkbox("关闭最后一个标签时关闭项目窗口", \.closesWindowWithLastTab)

        let encoding = popup(FileEncoding.presets.map { ($0.name, $0) },
                             get: { [settings] in settings.newDocumentEncoding }, set: { [settings] in settings.newDocumentEncoding = $0 })
        let lineEnding = popup(LineEnding.allCases.map { ($0.menuTitle, $0) },
                               get: { [settings] in settings.newDocumentLineEnding }, set: { [settings] in settings.newDocumentLineEnding = $0 })

        let gb = checkbox("不是 UTF-8 的文件优先按 GB18030 解读", \.prefersGB18030)
        let gbNote = label("关闭时按内容在 GB18030、Big5、Shift_JIS、EUC-KR、Windows-1252 中自动判断", secondary: true)

        let grid = form([
            ("启动时", launch),
            ("标签", column([preview, closeWindow])),
            ("新文档编码", encoding),
            ("新文档换行符", lineEnding),
            ("打开文件", column([gb, gbNote], spacing: 3)),
            ("设置", column([
                row([
                    button("导出设置…") { [weak self] in SettingsTransfer.export(from: self?.view.window) },
                    button("导入设置…") { [weak self] in SettingsTransfer.importSettings(into: self?.view.window) },
                    button("恢复默认设置…") { [weak self] in SettingsTransfer.confirmResetToDefaults(in: self?.view.window) },
                ], spacing: 6),
                label("导出为 JSON：全部偏好、自定义快捷键、当前主题，可附带自定义主题 / 语法 / 片段", secondary: true),
            ], spacing: 4)),
        ])
        setContent(grid, width: 560)
    }
}
