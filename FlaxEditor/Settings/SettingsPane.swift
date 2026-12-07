import AppKit

/// 闭包形式的 target-action
final class ClosureTarget: NSObject {
    private let action: (Any?) -> Void

    init(_ action: @escaping (Any?) -> Void) {
        self.action = action
    }

    /// 注意不能叫 perform(_:)：会和 NSObject 的 perform(_:)（performSelector:）撞名，
    /// #selector 取到的是 performSelector:，控件点了没反应
    @objc(runWithSender:) func run(_ sender: Any?) {
        action(sender)
    }
}

/// 设置页基类：表单控件的创建与和设置的双向同步（设置在别处改动时控件跟着刷新）
class SettingsPane: NSViewController {
    let settings = EditorSettings.shared
    private var refreshers: [() -> Void] = []
    private var targets: [ClosureTarget] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(settingsDidChange(_:)), name: .editorSettingsDidChange, object: nil)
        refresh()
    }

    @objc private func settingsDidChange(_ notification: Notification) {
        refresh()
    }

    func refresh() {
        refreshers.forEach { $0() }
    }

    func onRefresh(_ block: @escaping () -> Void) {
        refreshers.append(block)
    }

    func connect(_ control: NSControl, _ action: @escaping (Any?) -> Void) {
        let target = ClosureTarget(action)
        targets.append(target)
        control.target = target
        control.action = #selector(ClosureTarget.run(_:))
    }

    func connect(_ item: NSMenuItem, _ action: @escaping (Any?) -> Void) {
        let target = ClosureTarget(action)
        targets.append(target)
        item.target = target
        item.action = #selector(ClosureTarget.run(_:))
    }

    // MARK: 控件

    func checkbox(_ title: String, get: @escaping () -> Bool, set: @escaping (Bool) -> Void) -> NSButton {
        let button = NSButton(checkboxWithTitle: title, target: nil, action: nil)
        connect(button) { sender in set((sender as? NSButton)?.state == .on) }
        onRefresh { button.state = get() ? .on : .off }
        return button
    }

    func checkbox(_ title: String, _ keyPath: ReferenceWritableKeyPath<EditorSettings, Bool>) -> NSButton {
        checkbox(title, get: { [settings] in settings[keyPath: keyPath] }, set: { [settings] in settings[keyPath: keyPath] = $0 })
    }

    func popup<T: Equatable>(_ items: [(title: String, value: T)], get: @escaping () -> T, set: @escaping (T) -> Void) -> NSPopUpButton {
        let popup = NSPopUpButton(frame: .zero, pullsDown: false)
        for (index, item) in items.enumerated() {
            popup.addItem(withTitle: item.title)
            popup.lastItem?.tag = index
        }
        connect(popup) { sender in
            guard let index = (sender as? NSPopUpButton)?.selectedTag(), items.indices.contains(index) else { return }
            set(items[index].value)
        }
        onRefresh {
            let current = get()
            if let index = items.firstIndex(where: { $0.value == current }) { popup.selectItem(withTag: index) }
        }
        return popup
    }

    func label(_ text: String, secondary: Bool = false) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        if secondary {
            label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            label.textColor = .secondaryLabelColor
            // 说明文字较长时换行，不把窗口撑宽
            label.lineBreakMode = .byWordWrapping
            label.maximumNumberOfLines = 0
            label.preferredMaxLayoutWidth = 440
        }
        return label
    }

    func button(_ title: String, _ action: @escaping () -> Void) -> NSButton {
        let button = NSButton(title: title, target: nil, action: nil)
        button.bezelStyle = .push
        connect(button) { _ in action() }
        return button
    }

    func row(_ views: [NSView], spacing: CGFloat = 8) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .horizontal
        stack.spacing = spacing
        stack.alignment = .firstBaseline
        return stack
    }

    func column(_ views: [NSView], spacing: CGFloat = 6) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        return stack
    }

    /// 左列右对齐的标签 + 右列控件
    func form(_ rows: [(String, NSView)]) -> NSGridView {
        let grid = NSGridView(views: rows.map { [label($0.0.isEmpty ? "" : String(localized: "\($0.0):", comment: "Settings form row label")), $0.1] })
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .leading
        grid.rowAlignment = .firstBaseline
        grid.rowSpacing = 10
        grid.columnSpacing = 8
        return grid
    }

    /// 把内容放进带边距的根视图
    func setContent(_ content: NSView, width: CGFloat) {
        let root = NSView()
        content.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            content.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            content.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -24),
            content.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -20),
            // 至少这么宽；译文较长的语言按内容放宽
            root.widthAnchor.constraint(greaterThanOrEqualToConstant: width),
        ])
        view = root
    }
}
