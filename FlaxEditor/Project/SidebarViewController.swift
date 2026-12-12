import AppKit

/// 侧栏：顶部「文件 / 大纲 / 搜索」切换
final class SidebarViewController: NSViewController {
    let fileTree: FileTreeViewController
    let search = ProjectSearchViewController()
    let outline = OutlineViewController()
    private let modeControl = SidebarModeBar(titles: [String(localized: "Files"), String(localized: "Outline"), String(localized: "Search")])
    private enum Mode { static let files = 0, outline = 1, search = 2 }
    private let container = NSView()

    init(rootURL: URL) {
        fileTree = FileTreeViewController(rootURL: rootURL)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        let root = SidebarBackgroundView(frame: NSRect(x: 0, y: 0, width: 220, height: 600))

        modeControl.onSelect = { [weak self] index in self?.modeChanged(index) }
        modeControl.translatesAutoresizingMaskIntoConstraints = false
        container.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(modeControl)
        root.addSubview(container)

        NSLayoutConstraint.activate([
            modeControl.topAnchor.constraint(equalTo: root.topAnchor, constant: 6),
            modeControl.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 8),
            modeControl.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -8),
            container.topAnchor.constraint(equalTo: modeControl.bottomAnchor, constant: 6),
            container.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            container.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        view = root

        for child in [fileTree, outline, search] as [NSViewController] {
            addChild(child)
            child.view.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(child.view)
            NSLayoutConstraint.activate([
                child.view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                child.view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                child.view.topAnchor.constraint(equalTo: container.topAnchor),
                child.view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            ])
        }
        setMode(0)
    }

    private func modeChanged(_ index: Int) {
        setMode(index)
        if index == Mode.search { search.focusField() }
    }

    private func setMode(_ index: Int) {
        modeControl.selectedIndex = index
        fileTree.view.isHidden = index != Mode.files
        outline.view.isHidden = index != Mode.outline
        search.view.isHidden = index != Mode.search
    }

    /// 当前页（文件 / 大纲 / 搜索），窗口恢复用
    var mode: Int {
        get { modeControl.selectedIndex }
        set {
            guard (0...2).contains(newValue) else { return }
            _ = view
            setMode(newValue)
        }
    }

    func showOutline() {
        setMode(Mode.outline)
    }

    func showSearch(query: String?) {
        setMode(Mode.search)
        if let query { search.setQuery(query) }
        search.focusField()
    }
}

/// 侧栏底色：跟随主题的实色；跟随系统时透出系统侧栏的毛玻璃
private final class SidebarBackgroundView: ChromeView {
    override func draw(_ dirtyRect: NSRect) {
        guard let fill = ChromeColors.current.sidebarFill else { return }
        fill.setFill()
        dirtyRect.intersection(bounds).fill()
    }
}

/// 侧栏顶部的「文件 / 大纲 / 搜索」切换：自绘，好用主题的颜色
private final class SidebarModeBar: ChromeView {
    var onSelect: ((Int) -> Void)?
    var selectedIndex = 0 {
        didSet { updateButtons() }
    }

    private var buttons: [SidebarModeButton] = []

    init(titles: [String]) {
        super.init(frame: .zero)
        for (index, title) in titles.enumerated() {
            let button = SidebarModeButton(title: title)
            button.tag = index
            button.target = self
            button.action = #selector(buttonClicked(_:))
            buttons.append(button)
        }
        let stack = NSStackView(views: buttons)
        stack.distribution = .fillEqually
        stack.spacing = 2
        stack.edgeInsets = NSEdgeInsets(top: 2, left: 2, bottom: 2, right: 2)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: 24),
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.tabGroup)
        updateButtons()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func buttonClicked(_ sender: NSButton) {
        selectedIndex = sender.tag
        onSelect?(sender.tag)
    }

    override func chromeDidChange() {
        super.chromeDidChange()
        buttons.forEach { $0.needsDisplay = true }
    }

    private func updateButtons() {
        for button in buttons { button.isSelected = button.tag == selectedIndex }
    }

    override func draw(_ dirtyRect: NSRect) {
        let chrome = ChromeColors.current
        let track = chrome.text.withAlphaComponent(chrome.isSystem ? 0.06 : 0.07)
        track.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
    }
}

private final class SidebarModeButton: NSButton {
    var isSelected = false {
        didSet {
            needsDisplay = true
            setAccessibilityValue(isSelected)
        }
    }

    init(title: String) {
        super.init(frame: .zero)
        self.title = title
        isBordered = false
        setButtonType(.momentaryChange)
        font = .systemFont(ofSize: 11)
        setAccessibilityRole(.radioButton)
        setAccessibilityLabel(title)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        let chrome = ChromeColors.current
        if isSelected {
            chrome.accent.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 4.5, yRadius: 4.5).fill()
        }
        let color = isSelected ? chrome.onAccent : chrome.text
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: isSelected ? .medium : .regular),
            .foregroundColor: color,
        ]
        let size = (title as NSString).size(withAttributes: attributes)
        let origin = NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2)
        (title as NSString).draw(at: origin, withAttributes: attributes)
    }
}
