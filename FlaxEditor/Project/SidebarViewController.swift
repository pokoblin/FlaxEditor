import AppKit

/// 侧栏：顶部「文件 / 大纲 / 搜索」切换
final class SidebarViewController: NSViewController {
    let fileTree: FileTreeViewController
    let search = ProjectSearchViewController()
    let outline = OutlineViewController()
    private let modeControl = NSSegmentedControl(labels: [String(localized: "Files"), String(localized: "Outline"), String(localized: "Search")], trackingMode: .selectOne, target: nil, action: nil)
    private enum Mode { static let files = 0, outline = 1, search = 2 }
    private let container = NSView()

    init(rootURL: URL) {
        fileTree = FileTreeViewController(rootURL: rootURL)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 220, height: 600))

        modeControl.controlSize = .small
        modeControl.font = .systemFont(ofSize: 11)
        modeControl.segmentDistribution = .fillEqually
        modeControl.selectedSegment = 0
        modeControl.target = self
        modeControl.action = #selector(modeChanged(_:))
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

    @objc private func modeChanged(_ sender: NSSegmentedControl) {
        setMode(sender.selectedSegment)
        if sender.selectedSegment == Mode.search { search.focusField() }
    }

    private func setMode(_ index: Int) {
        modeControl.selectedSegment = index
        fileTree.view.isHidden = index != Mode.files
        outline.view.isHidden = index != Mode.outline
        search.view.isHidden = index != Mode.search
    }

    /// 当前页（文件 / 大纲 / 搜索），窗口恢复用
    var mode: Int {
        get { modeControl.selectedSegment }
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
