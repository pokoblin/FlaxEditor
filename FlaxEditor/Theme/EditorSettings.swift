import AppKit
import EditorCore

extension Notification.Name {
    static let editorSettingsDidChange = Notification.Name("FlaxEditorSettingsDidChange")
}

/// 打开 App 时做什么
enum LaunchBehavior: String, CaseIterable {
    case newDocument, restoreWindows, nothing

    var title: String {
        switch self {
        case .newDocument: return String(localized: "Create a new document")
        case .restoreWindows: return String(localized: "Restore previous windows")
        case .nothing: return String(localized: "Do nothing")
        }
    }
}

/// 关闭有内容的未命名文档时怎么办（空的总是直接关）
enum UntitledCloseBehavior: String, CaseIterable {
    case ask, saveDraft

    var title: String {
        switch self {
        case .ask: return String(localized: "Ask whether to save")
        case .saveDraft: return String(localized: "Save to iCloud Drive Drafts")
        }
    }
}

/// Markdown 文档的显示方式
enum MarkdownPreviewMode: String, CaseIterable {
    case editor, split, preview

    var title: String {
        switch self {
        case .editor: return String(localized: "Editor Only")
        case .split: return String(localized: "Editor and Preview")
        case .preview: return String(localized: "Preview Only")
        }
    }

    /// ⇧⌘V 依次切换
    var next: MarkdownPreviewMode {
        switch self {
        case .editor: return .split
        case .split: return .preview
        case .preview: return .editor
        }
    }
}

/// 全局设置（UserDefaults 持久化，修改后广播通知）
final class EditorSettings {
    static let shared = EditorSettings()

    private let defaults = UserDefaults.standard
    private var appearanceObservation: NSKeyValueObservation?

    private init() {
        defaults.register(defaults: [
            Key.theme: Theme.system.name,
            Key.fontSize: 12.0,
            Key.fontWeight: FontWeight.defaultValue,
            Key.wrapsLines: true,
            Key.showsLineNumbers: true,
            Key.showsGitChanges: false,
            Key.showsGitStatus: false,
            Key.tabWidth: 4,
            Key.lineHeight: 1.0,
            Key.insertsSpaces: true,
            Key.detectsIndentation: true,
            Key.usesEditorConfig: true,
            Key.formatsOnSave: false,
            Key.highlightsCurrentLine: true,
            Key.showsInvisibles: false,
            Key.marksHiddenCharacters: true,
            Key.showsIndentGuides: true,
            Key.showsStickyScroll: true,
            Key.reflowWidth: 80,
            Key.showsStatistics: false,
            Key.statisticsMetric: "words",
            Key.highlightsSelectionInstances: true,
            Key.usesTreeSitter: true,
            Key.selectionInstancePartial: false,
            Key.selectionInstanceMinLength: 2,
            Key.selectionInstanceDelay: 0.25,
            Key.selectionInstanceCaseSensitive: true,
            Key.smartIndent: true,
            Key.continuesMarkdownLists: true,
            Key.trimsTrailingWhitespace: false,
            Key.ensuresFinalNewline: false,
            Key.launchBehavior: LaunchBehavior.restoreWindows.rawValue,
            Key.closesWindowWithLastTab: false,
            Key.untitledCloseBehavior: UntitledCloseBehavior.ask.rawValue,
            Key.newDocumentEncoding: 0,
            Key.newDocumentLineEnding: 0,
            Key.prefersGB18030: false,
            Key.completionEnabled: true,
            Key.completionMinPrefix: 2,
            Key.completionAcceptsReturn: true,
            Key.completionInStringsAndComments: false,
            Key.markdownLoadsRemoteImages: false,
            Key.isReadOnly: false,
            Key.typewriterScrolling: true,
            Key.dimsOtherParagraphs: false,
            Key.keepsDailySnapshots: false,
        ])
        // 要在写入任何偏好之前判断是不是第一次使用
        let domain = Bundle.main.bundleIdentifier.flatMap { defaults.persistentDomain(forName: $0) } ?? [:]
        useThemeDefaults(.resolve(stored: defaults.string(forKey: Key.themeDefaults), hasPreviousUse: !domain.isEmpty))
    }

    /// 记下并注册没选过主题时的主题设置
    func useThemeDefaults(_ themeDefaults: ThemeDefaults) {
        defaults.set(themeDefaults.rawValue, forKey: Key.themeDefaults)
        defaults.register(defaults: [
            Key.followsSystemAppearance: themeDefaults.followsSystemAppearance,
            Key.lightTheme: themeDefaults.lightTheme,
            Key.darkTheme: themeDefaults.darkTheme,
        ])
    }

    enum Key {
        static let theme = "theme"
        /// 用哪一套默认主题（ThemeDefaults），每台 Mac 自己记，不导出也不同步
        static let themeDefaults = "themeDefaults"
        static let fontName = "fontName"
        static let fontSize = "fontSize"
        static let fontWeight = "fontWeight"
        static let completionEnabled = "completionEnabled"
        static let completionMinPrefix = "completionMinPrefix"
        static let completionAcceptsReturn = "completionAcceptsReturn"
        static let completionInStringsAndComments = "completionInStringsAndComments"
        static let wrapsLines = "wrapsLines"
        static let showsLineNumbers = "showsLineNumbers"
        static let showsGitChanges = "showsGitChanges"
        static let showsGitStatus = "showsGitStatus"
        static let tabWidth = "tabWidth"
        static let lineHeight = "lineHeight"
        static let insertsSpaces = "insertsSpaces"
        static let detectsIndentation = "detectsIndentation"
        static let usesEditorConfig = "usesEditorConfig"
        static let formatsOnSave = "formatsOnSave"
        static let formatCommands = "formatCommands"
        static let highlightsCurrentLine = "highlightsCurrentLine"
        static let showsInvisibles = "showsInvisibles"
        static let marksHiddenCharacters = "marksHiddenCharacters"
        static let showsIndentGuides = "showsIndentGuides"
        /// 只读锁定：每台 Mac 自己的状态，不导出也不同步
        static let isReadOnly = "isReadOnly"
        static let typewriterScrolling = "typewriterScrolling"
        static let dimsOtherParagraphs = "dimsOtherParagraphs"
        static let keepsDailySnapshots = "keepsDailySnapshots"
        static let showsStickyScroll = "showsStickyScroll"
        static let reflowWidth = "reflowWidth"
        static let showsStatistics = "showsStatistics"
        static let statisticsMetric = "statisticsMetric"
        static let highlightsSelectionInstances = "highlightsSelectionInstances"
        static let usesTreeSitter = "usesTreeSitter"
        static let selectionInstancePartial = "selectionInstancePartial"
        static let selectionInstanceMinLength = "selectionInstanceMinLength"
        static let selectionInstanceDelay = "selectionInstanceDelay"
        static let selectionInstanceCaseSensitive = "selectionInstanceCaseSensitive"
        static let smartIndent = "smartIndent"
        static let continuesMarkdownLists = "continuesMarkdownLists"
        static let autoPairBrackets = "autoPairBrackets"
        static let surroundSelection = "surroundSelection"
        static let trimsTrailingWhitespace = "trimsTrailingWhitespaceOnSave"
        static let ensuresFinalNewline = "ensuresFinalNewlineOnSave"
        static let followsSystemAppearance = "followsSystemAppearance"
        static let lightTheme = "lightTheme"
        static let darkTheme = "darkTheme"
        static let launchBehavior = "launchBehavior"
        static let closesWindowWithLastTab = "closesWindowWithLastTab"
        static let untitledCloseBehavior = "untitledCloseBehavior"
        static let newDocumentEncoding = "newDocumentEncoding"
        /// 按编码名记（旧版按 presets 下标记在 newDocumentEncoding 里，调整 presets 顺序会错位）
        static let newDocumentEncodingName = "newDocumentEncodingName"
        static let newDocumentLineEnding = "newDocumentLineEnding"
        static let prefersGB18030 = "prefersGB18030"
        static let extensionOverrides = "syntaxExtensionOverrides"
        static let markdownLoadsRemoteImages = "markdownLoadsRemoteImages"
        static let markdownPreviewMode = "markdownPreviewMode"
        static let markdownPreviewSplit = "markdownPreviewSplit"
        static let markdownPreviewBodyFont = "markdownPreviewBodyFont"
        static let markdownPreviewCodeFont = "markdownPreviewCodeFont"
        static let markdownPreviewZoom = "markdownPreviewZoom"
    }

    // MARK: 主题

    var themeName: String {
        get { defaults.string(forKey: Key.theme) ?? Theme.system.name }
        set { defaults.set(newValue, forKey: Key.theme); notify() }
    }

    /// 跟随系统外观时，浅色 / 深色下分别使用的主题
    var followsSystemAppearance: Bool {
        get { defaults.bool(forKey: Key.followsSystemAppearance) }
        set { defaults.set(newValue, forKey: Key.followsSystemAppearance); notify() }
    }

    var lightThemeName: String {
        get { defaults.string(forKey: Key.lightTheme) ?? Theme.paper.name }
        set { defaults.set(newValue, forKey: Key.lightTheme); notify() }
    }

    var darkThemeName: String {
        get { defaults.string(forKey: Key.darkTheme) ?? Theme.night.name }
        set { defaults.set(newValue, forKey: Key.darkTheme); notify() }
    }

    /// 当前生效的主题
    var theme: Theme {
        if followsSystemAppearance {
            let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return Theme.named(dark ? darkThemeName : lightThemeName) ?? .system
        }
        return Theme.named(themeName) ?? .system
    }

    /// 系统外观变化时（跟随系统时要换主题）通知编辑器
    func observeSystemAppearance() {
        appearanceObservation = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { self?.notify() }
        }
    }

    /// 用户主题重新读取后刷新
    func themesDidReload() {
        notify()
    }

    // MARK: 单词补全

    /// 输入时自动弹出补全
    var completionEnabled: Bool {
        get { defaults.bool(forKey: Key.completionEnabled) }
        set { defaults.set(newValue, forKey: Key.completionEnabled); notify() }
    }

    static let completionMinPrefixRange = 1...5

    /// 输入到单词的第几个字符时弹出
    var completionMinPrefix: Int {
        get { min(max(defaults.integer(forKey: Key.completionMinPrefix), Self.completionMinPrefixRange.lowerBound), Self.completionMinPrefixRange.upperBound) }
        set { defaults.set(newValue, forKey: Key.completionMinPrefix); notify() }
    }

    /// 回车也能确认补全（关掉后只用 Tab）
    var completionAcceptsReturn: Bool {
        get { defaults.bool(forKey: Key.completionAcceptsReturn) }
        set { defaults.set(newValue, forKey: Key.completionAcceptsReturn); notify() }
    }

    /// 在字符串和注释里也自动弹出
    var completionInStringsAndComments: Bool {
        get { defaults.bool(forKey: Key.completionInStringsAndComments) }
        set { defaults.set(newValue, forKey: Key.completionInStringsAndComments); notify() }
    }

    // MARK: 字体

    static let fontSizeRange: ClosedRange<CGFloat> = 8...36
    static let defaultFontSize: CGFloat = 12

    var fontSize: CGFloat {
        // 导入或同步来的值可能越界：读的时候也限制在范围内
        get { min(max(CGFloat(defaults.double(forKey: Key.fontSize)), Self.fontSizeRange.lowerBound), Self.fontSizeRange.upperBound) }
        set {
            let clamped = min(max(newValue, Self.fontSizeRange.lowerBound), Self.fontSizeRange.upperBound)
            defaults.set(Double(clamped), forKey: Key.fontSize)
            notify()
        }
    }

    /// 字体族里某个字体的 PostScript 名称（只用来确定字体族）；nil 为系统等宽字体
    var fontName: String? {
        get { defaults.string(forKey: Key.fontName) }
        set { defaults.set(newValue, forKey: Key.fontName); notify() }
    }

    /// 字体族名；nil 为系统等宽字体
    var fontFamily: String? {
        get { fontName.flatMap { NSFont(name: $0, size: 12)?.familyName } }
        set {
            // 存族里最接近当前字重的字体
            fontName = newValue.flatMap { FontCatalog.shared.font(family: $0, weight: fontWeight, size: 12)?.fontName }
        }
    }

    /// 字重 100…900
    var fontWeight: Int {
        get { FontWeight.clamp(defaults.integer(forKey: Key.fontWeight)) }
        set { defaults.set(FontWeight.clamp(newValue), forKey: Key.fontWeight); notify() }
    }

    private var fontCache: (key: String, font: NSFont)?

    /// 编辑器字体：所选字体族里最接近所选字重的字体
    var font: NSFont {
        let key = "\(fontName ?? "")|\(fontWeight)|\(fontSize)"
        if let fontCache, fontCache.key == key { return fontCache.font }
        var result: NSFont?
        if let family = fontFamily {
            result = FontCatalog.shared.font(family: family, weight: fontWeight, size: fontSize)
        }
        let font = result ?? .monospacedSystemFont(ofSize: fontSize, weight: NSFont.Weight(CGFloat(FontWeight.coreTextWeight(fontWeight))))
        fontCache = (key, font)
        return font
    }

    static let lineHeightRange: ClosedRange<Double> = 1.0...2.0

    /// 行高倍数
    var lineHeight: Double {
        get { min(max(defaults.double(forKey: Key.lineHeight), Self.lineHeightRange.lowerBound), Self.lineHeightRange.upperBound) }
        set { defaults.set(newValue, forKey: Key.lineHeight); notify() }
    }

    // MARK: 编辑

    var wrapsLines: Bool {
        get { defaults.bool(forKey: Key.wrapsLines) }
        set { defaults.set(newValue, forKey: Key.wrapsLines); notify() }
    }

    var showsLineNumbers: Bool {
        get { defaults.bool(forKey: Key.showsLineNumbers) }
        set { defaults.set(newValue, forKey: Key.showsLineNumbers); notify() }
    }

    /// 文件树里按 Git 状态给改过、新加的文件上色，状态栏显示分支
    var showsGitStatus: Bool {
        get { defaults.bool(forKey: Key.showsGitStatus) }
        set { defaults.set(newValue, forKey: Key.showsGitStatus); notify() }
    }

    /// 行号栏里标出和 Git 上次提交相比改动的行
    var showsGitChanges: Bool {
        get { defaults.bool(forKey: Key.showsGitChanges) }
        set { defaults.set(newValue, forKey: Key.showsGitChanges); notify() }
    }

    /// 重排段落的宽度（显示列数）
    var reflowWidth: Int {
        get { min(max(defaults.integer(forKey: Key.reflowWidth), 20), 400) }
        set { defaults.set(min(max(newValue, 20), 400), forKey: Key.reflowWidth); notify() }
    }

    var tabWidth: Int {
        get { min(max(1, defaults.integer(forKey: Key.tabWidth)), 16) }
        set { defaults.set(min(max(newValue, 1), 16), forKey: Key.tabWidth); notify() }
    }

    /// 按 Tab 和自动缩进时插入空格（否则制表符）
    var insertsSpaces: Bool {
        get { defaults.bool(forKey: Key.insertsSpaces) }
        set { defaults.set(newValue, forKey: Key.insertsSpaces); notify() }
    }

    /// 按文件已有的缩进自动判断用空格还是制表符
    var detectsIndentation: Bool {
        get { defaults.bool(forKey: Key.detectsIndentation) }
        set { defaults.set(newValue, forKey: Key.detectsIndentation); notify() }
    }

    /// 按项目里的 .editorconfig 决定缩进、换行符和保存时的处理
    var usesEditorConfig: Bool {
        get { defaults.bool(forKey: Key.usesEditorConfig) }
        set { defaults.set(newValue, forKey: Key.usesEditorConfig); notify() }
    }

    var highlightsCurrentLine: Bool {
        get { defaults.bool(forKey: Key.highlightsCurrentLine) }
        set { defaults.set(newValue, forKey: Key.highlightsCurrentLine); notify() }
    }

    var showsInvisibles: Bool {
        get { defaults.bool(forKey: Key.showsInvisibles) }
        set { defaults.set(newValue, forKey: Key.showsInvisibles); notify() }
    }

    /// 标出零宽字符、不换行空格、控制字符等隐藏字符
    var marksHiddenCharacters: Bool {
        get { defaults.bool(forKey: Key.marksHiddenCharacters) }
        set { defaults.set(newValue, forKey: Key.marksHiddenCharacters); notify() }
    }

    /// 在每一级缩进处画竖线
    /// 状态栏显示字数统计
    var showsStatistics: Bool {
        get { defaults.bool(forKey: Key.showsStatistics) }
        set { defaults.set(newValue, forKey: Key.showsStatistics); notify() }
    }

    /// 状态栏统计显示哪一项：characters、words、lines、bytes
    var statisticsMetric: String {
        get { defaults.string(forKey: Key.statisticsMetric) ?? "words" }
        set { defaults.set(newValue, forKey: Key.statisticsMetric); notify() }
    }

    /// 滚动时在顶部固定当前所在的函数、类型、标题
    /// 只读锁定：所有文档都不能编辑，退出后保留
    var isReadOnly: Bool {
        get { defaults.bool(forKey: Key.isReadOnly) }
        set { defaults.set(newValue, forKey: Key.isReadOnly); notify() }
    }

    /// 专注写作：光标所在的行保持在屏幕中间
    var typewriterScrolling: Bool {
        get { defaults.bool(forKey: Key.typewriterScrolling) }
        set { defaults.set(newValue, forKey: Key.typewriterScrolling); notify() }
    }

    /// 专注写作：淡化光标所在段落以外的文字
    var dimsOtherParagraphs: Bool {
        get { defaults.bool(forKey: Key.dimsOtherParagraphs) }
        set { defaults.set(newValue, forKey: Key.dimsOtherParagraphs); notify() }
    }

    /// 每天留一份保存过的内容（只存本机）
    var keepsDailySnapshots: Bool {
        get { defaults.bool(forKey: Key.keepsDailySnapshots) }
        set { defaults.set(newValue, forKey: Key.keepsDailySnapshots); notify() }
    }

    var showsStickyScroll: Bool {
        get { defaults.bool(forKey: Key.showsStickyScroll) }
        set { defaults.set(newValue, forKey: Key.showsStickyScroll); notify() }
    }

    var showsIndentGuides: Bool {
        get { defaults.bool(forKey: Key.showsIndentGuides) }
        set { defaults.set(newValue, forKey: Key.showsIndentGuides); notify() }
    }

    /// 选中文本后高亮文档里的其他相同文本
    /// 有 tree-sitter 语法的语言用它高亮
    var usesTreeSitter: Bool {
        get { defaults.bool(forKey: Key.usesTreeSitter) }
        set { defaults.set(newValue, forKey: Key.usesTreeSitter); notify() }
    }

    var highlightsSelectionInstances: Bool {
        get { defaults.bool(forKey: Key.highlightsSelectionInstances) }
        set { defaults.set(newValue, forKey: Key.highlightsSelectionInstances); notify() }
    }

    /// 只选中单词的一部分时也高亮（关闭时只在选中完整单词时高亮）
    var selectionInstancePartial: Bool {
        get { defaults.bool(forKey: Key.selectionInstancePartial) }
        set { defaults.set(newValue, forKey: Key.selectionInstancePartial); notify() }
    }

    static let selectionInstanceMinLengthRange = 1...10

    /// 部分选中时至少几个字符才高亮
    var selectionInstanceMinLength: Int {
        get { min(max(defaults.integer(forKey: Key.selectionInstanceMinLength), Self.selectionInstanceMinLengthRange.lowerBound), Self.selectionInstanceMinLengthRange.upperBound) }
        set { defaults.set(newValue, forKey: Key.selectionInstanceMinLength); notify() }
    }

    static let selectionInstanceDelayRange: ClosedRange<Double> = 0.1...1.0

    /// 选区停下多久后开始查找（秒）
    var selectionInstanceDelay: Double {
        get { min(max(defaults.double(forKey: Key.selectionInstanceDelay), Self.selectionInstanceDelayRange.lowerBound), Self.selectionInstanceDelayRange.upperBound) }
        set { defaults.set(newValue, forKey: Key.selectionInstanceDelay); notify() }
    }

    var selectionInstanceCaseSensitive: Bool {
        get { defaults.bool(forKey: Key.selectionInstanceCaseSensitive) }
        set { defaults.set(newValue, forKey: Key.selectionInstanceCaseSensitive); notify() }
    }

    /// 回车时按语言规则加减缩进（关闭时只沿用当前行缩进）
    var smartIndent: Bool {
        get { defaults.bool(forKey: Key.smartIndent) }
        set { defaults.set(newValue, forKey: Key.smartIndent); notify() }
    }

    /// Markdown 列表项里回车自动续上下一项
    var continuesMarkdownLists: Bool {
        get { defaults.bool(forKey: Key.continuesMarkdownLists) }
        set { defaults.set(newValue, forKey: Key.continuesMarkdownLists); notify() }
    }

    var autoPairsBrackets: Bool {
        get { defaults.object(forKey: Key.autoPairBrackets) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.autoPairBrackets); notify() }
    }

    /// 选中文字后输入引号、括号等时包住选区
    var surroundsSelection: Bool {
        get { defaults.object(forKey: Key.surroundSelection) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.surroundSelection); notify() }
    }

    var trimsTrailingWhitespaceOnSave: Bool {
        get { defaults.bool(forKey: Key.trimsTrailingWhitespace) }
        set { defaults.set(newValue, forKey: Key.trimsTrailingWhitespace); notify() }
    }

    var ensuresFinalNewlineOnSave: Bool {
        get { defaults.bool(forKey: Key.ensuresFinalNewline) }
        set { defaults.set(newValue, forKey: Key.ensuresFinalNewline); notify() }
    }

    /// 手动保存时先用该语言的命令格式化
    var formatsOnSave: Bool {
        get { defaults.bool(forKey: Key.formatsOnSave) }
        set { defaults.set(newValue, forKey: Key.formatsOnSave); notify() }
    }

    /// 语言名 → 格式化命令。只来自用户自己的设置：不读项目里的文件，也不经 iCloud 同步
    var formatCommands: [String: String] {
        get { defaults.dictionary(forKey: Key.formatCommands) as? [String: String] ?? [:] }
        set { defaults.set(newValue, forKey: Key.formatCommands); notify() }
    }

    // MARK: 通用

    var launchBehavior: LaunchBehavior {
        get { LaunchBehavior(rawValue: defaults.string(forKey: Key.launchBehavior) ?? "") ?? .restoreWindows }
        set { defaults.set(newValue.rawValue, forKey: Key.launchBehavior); notify() }
    }

    /// 「启动时：恢复上次的窗口」时退出也保留窗口（与 CotEditor 一样不受系统「退出 App 时关闭窗口」影响）：
    /// 窗口、未命名文档的内容都由系统的窗口恢复机制在下次打开时还原，退出时不询问是否保存
    func applyWindowRestorationPreference() {
        let keepsWindows = launchBehavior == .restoreWindows
        if defaults.object(forKey: "NSQuitAlwaysKeepsWindows") as? Bool != keepsWindows {
            defaults.set(keepsWindows, forKey: "NSQuitAlwaysKeepsWindows")
        }
    }

    /// 关闭最后一个标签时一并关闭项目窗口
    var closesWindowWithLastTab: Bool {
        get { defaults.bool(forKey: Key.closesWindowWithLastTab) }
        set { defaults.set(newValue, forKey: Key.closesWindowWithLastTab); notify() }
    }

    /// 关闭有改动的未命名文档时：询问 / 有内容才询问 / 存成 iCloud Drive 草稿
    var untitledCloseBehavior: UntitledCloseBehavior {
        get { UntitledCloseBehavior(rawValue: defaults.string(forKey: Key.untitledCloseBehavior) ?? "") ?? .ask }
        set { defaults.set(newValue.rawValue, forKey: Key.untitledCloseBehavior); notify() }
    }

    var newDocumentEncoding: FileEncoding {
        get {
            if let name = defaults.string(forKey: Key.newDocumentEncodingName) {
                return FileEncoding.presets.first { $0.name == name } ?? .utf8
            }
            let index = defaults.integer(forKey: Key.newDocumentEncoding)
            return FileEncoding.presets.indices.contains(index) ? FileEncoding.presets[index] : .utf8
        }
        set {
            defaults.set(newValue.name, forKey: Key.newDocumentEncodingName)
            defaults.removeObject(forKey: Key.newDocumentEncoding)
            notify()
        }
    }

    var newDocumentLineEnding: LineEnding {
        get { LineEnding(tag: defaults.integer(forKey: Key.newDocumentLineEnding)) ?? .lf }
        set { defaults.set(newValue.tag, forKey: Key.newDocumentLineEnding); notify() }
    }

    /// 打开非 UTF-8 文件时先按 GB18030 解读
    var prefersGB18030: Bool {
        get { defaults.bool(forKey: Key.prefersGB18030) }
        set { defaults.set(newValue, forKey: Key.prefersGB18030); notify() }
    }

    // MARK: Markdown 预览

    /// 预览里加载远程（http/https）图片
    var markdownLoadsRemoteImages: Bool {
        get { defaults.bool(forKey: Key.markdownLoadsRemoteImages) }
        set { defaults.set(newValue, forKey: Key.markdownLoadsRemoteImages); notify() }
    }

    /// 上次选的预览模式，新打开的 Markdown 文档沿用
    var markdownPreviewMode: MarkdownPreviewMode {
        get { MarkdownPreviewMode(rawValue: defaults.string(forKey: Key.markdownPreviewMode) ?? "") ?? .editor }
        set { defaults.set(newValue.rawValue, forKey: Key.markdownPreviewMode) }
    }

    /// 分栏时编辑区所占比例
    var markdownPreviewSplit: Double {
        get { (defaults.object(forKey: Key.markdownPreviewSplit) as? Double).map { min(max($0, 0.15), 0.85) } ?? 0.5 }
        set { defaults.set(newValue, forKey: Key.markdownPreviewSplit) }
    }

    /// 预览（和导出的 PDF）的正文字体族；nil 为系统字体
    var markdownPreviewBodyFont: String? {
        get { defaults.string(forKey: Key.markdownPreviewBodyFont) }
        set { defaults.set(newValue, forKey: Key.markdownPreviewBodyFont); notify() }
    }

    /// 预览（和导出的 PDF）的代码字体族；nil 为与编辑器相同
    var markdownPreviewCodeFont: String? {
        get { defaults.string(forKey: Key.markdownPreviewCodeFont) }
        set { defaults.set(newValue, forKey: Key.markdownPreviewCodeFont); notify() }
    }

    /// 预览字号的缩放比例（1 为编辑器字号 + 2）；导出的 PDF 按同样比例
    var markdownPreviewZoom: Double {
        get {
            let range = MarkdownPreviewPage.zoomRange
            return (defaults.object(forKey: Key.markdownPreviewZoom) as? Double).map { min(max($0, range.lowerBound), range.upperBound) } ?? 1
        }
        set { defaults.set(newValue, forKey: Key.markdownPreviewZoom); notify() }
    }

    // MARK: 语法

    /// 扩展名（或完整文件名）→ 语言名
    var extensionOverrides: [String: String] {
        get { defaults.dictionary(forKey: Key.extensionOverrides) as? [String: String] ?? [:] }
        set { defaults.set(newValue, forKey: Key.extensionOverrides); SyntaxStore.shared.reload() }
    }

    /// 偏好被整体改写后（导入、恢复默认）通知各处刷新
    func reloadFromDefaults() {
        fontCache = nil
        notify()
    }

    private func notify() {
        applyWindowRestorationPreference()
        NotificationCenter.default.post(name: .editorSettingsDidChange, object: self)
    }
}
