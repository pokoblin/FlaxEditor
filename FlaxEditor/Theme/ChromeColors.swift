import AppKit

/// 编辑区以外的界面（侧栏、标签栏、状态栏、预览工具条、分隔线）的配色。
/// 跟随系统的主题用系统颜色；其他主题按主题文件里的 sidebar / chrome / accent，没填的由编辑区颜色推算：
/// 界面底色是编辑区背景压暗一些，文字取正文色，强调色取函数名的颜色。
struct ChromeColors {
    /// 标签栏、状态栏、预览工具条的底色
    let background: NSColor
    /// 侧栏底色；nil 表示保留系统侧栏的毛玻璃
    let sidebarFill: NSColor?
    let separator: NSColor
    let text: NSColor
    let secondaryText: NSColor
    let tertiaryText: NSColor
    /// 侧栏选中行
    let selection: NSColor
    let hover: NSColor
    let accent: NSColor
    /// 强调色上的文字
    let onAccent: NSColor
    /// 当前标签（与编辑区同色）
    let activeTab: NSColor
    /// 跟随系统的主题：沿用系统控件的样子
    let isSystem: Bool

    /// 侧栏底色（设置里显示用；系统主题时是窗口底色）
    var sidebar: NSColor { sidebarFill ?? background }

    static var current: ChromeColors { ChromeColors(theme: EditorSettings.shared.theme) }

    init(theme: Theme) {
        guard theme.appearance != nil else {
            background = .windowBackgroundColor
            sidebarFill = nil
            separator = .separatorColor
            text = .labelColor
            secondaryText = .secondaryLabelColor
            tertiaryText = .tertiaryLabelColor
            selection = .unemphasizedSelectedContentBackgroundColor
            hover = NSColor(light: NSColor(white: 0, alpha: 0.05), dark: NSColor(white: 1, alpha: 0.06))
            accent = .controlAccentColor
            onAccent = .white
            activeTab = theme.background
            isSystem = true
            return
        }
        let base = theme.background.usingColorSpace(.sRGB) ?? theme.background
        let ink = theme.text.usingColorSpace(.sRGB) ?? theme.text
        let derived = base.blended(withFraction: theme.isDark ? 0.22 : 0.045, of: .black) ?? base
        let background = theme.chrome ?? derived
        self.background = background
        sidebarFill = theme.sidebar ?? background
        separator = ink.withAlphaComponent(theme.isDark ? 0.12 : 0.14)
        text = ink
        secondaryText = ink.withAlphaComponent(0.62)
        tertiaryText = ink.withAlphaComponent(0.4)
        selection = theme.selection
        hover = background.blended(withFraction: 0.06, of: ink) ?? background
        let accent = theme.accent ?? theme.function
        self.accent = accent
        onAccent = Self.contrasting(accent, base: base)
        activeTab = theme.background
        isSystem = false
    }

    /// 强调色上的文字：浅色强调色配深色字，深色强调色配浅色字（优先用编辑区背景色）
    private static func contrasting(_ accent: NSColor, base: NSColor) -> NSColor {
        let accentIsLight = luminance(accent) > 0.5
        let baseIsLight = luminance(base) > 0.5
        if accentIsLight { return baseIsLight ? .black : base }
        return baseIsLight ? base : .white
    }

    private static func luminance(_ color: NSColor) -> CGFloat {
        guard let rgb = color.usingColorSpace(.sRGB) else { return 0.5 }
        return 0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.0722 * rgb.blueComponent
    }
}

/// 换主题时要重画的界面视图：监听设置变化并标记重绘
class ChromeView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        NotificationCenter.default.addObserver(self, selector: #selector(chromeDidChange), name: .editorSettingsDidChange, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc func chromeDidChange() {
        needsDisplay = true
    }
}

/// 竖向的短分隔线（状态栏、预览工具条里用）
final class ChromeSeparator: ChromeView {
    init(height: CGFloat) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 1).isActive = true
        heightAnchor.constraint(equalToConstant: height).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        ChromeColors.current.separator.setFill()
        bounds.fill()
    }
}

/// 分隔线跟随主题的分栏视图
final class ChromeSplitView: NSSplitView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        NotificationCenter.default.addObserver(self, selector: #selector(chromeDidChange), name: .editorSettingsDidChange, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var dividerColor: NSColor { ChromeColors.current.separator }

    @objc private func chromeDidChange() {
        needsDisplay = true
    }
}

/// 侧栏列表的行：选中底色用主题选中色，选中后文字不反白
final class ChromeTableRowView: NSTableRowView {
    override func drawSelection(in dirtyRect: NSRect) {
        let chrome = ChromeColors.current
        guard !chrome.isSystem else { return super.drawSelection(in: dirtyRect) }
        guard selectionHighlightStyle != .none else { return }
        chrome.selection.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 10, dy: 0.5), xRadius: 5, yRadius: 5).fill()
    }

    override var interiorBackgroundStyle: NSView.BackgroundStyle {
        ChromeColors.current.isSystem ? super.interiorBackgroundStyle : .normal
    }
}

/// 弹出按钮：标题用界面文字色（菜单项保持系统样式）
final class ChromePopUpButtonCell: NSPopUpButtonCell {
    var titleColor: (() -> NSColor)?

    override func drawTitle(_ title: NSAttributedString, withFrame frame: NSRect, in controlView: NSView) -> NSRect {
        guard let color = titleColor?() else { return super.drawTitle(title, withFrame: frame, in: controlView) }
        let colored = NSMutableAttributedString(attributedString: title)
        colored.addAttribute(.foregroundColor, value: color, range: NSRange(location: 0, length: colored.length))
        return super.drawTitle(colored, withFrame: frame, in: controlView)
    }
}
