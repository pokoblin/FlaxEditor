import AppKit

/// 底部紧凑状态栏：光标位置 | 换行符 | 编码
final class StatusBarView: NSView {
    static let height: CGFloat = 22

    let positionLabel = NSTextField(labelWithString: "")
    let lineEndingPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    let encodingPopup = NSPopUpButton(frame: .zero, pullsDown: false)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        // macOS 14 起 NSView 默认不裁剪到 bounds，背景填充会越界盖住相邻的编辑区
        clipsToBounds = true

        let font = NSFont.systemFont(ofSize: 11)
        positionLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        positionLabel.textColor = .secondaryLabelColor
        positionLabel.lineBreakMode = .byTruncatingTail
        positionLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        for popup in [lineEndingPopup, encodingPopup] {
            popup.isBordered = false
            popup.controlSize = .small
            popup.font = font
            (popup.cell as? NSPopUpButtonCell)?.arrowPosition = .arrowAtBottom
            popup.setContentHuggingPriority(.required, for: .horizontal)
        }
        lineEndingPopup.toolTip = "换行符"
        encodingPopup.toolTip = "文件编码"

        for ending in LineEnding.allCases {
            lineEndingPopup.addItem(withTitle: ending.label)
            lineEndingPopup.lastItem?.tag = ending.tag
        }
        rebuildEncodingItems(current: nil)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)

        let stack = NSStackView(views: [positionLabel, spacer, lineEndingPopup, separator(), encodingPopup])
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 8, bottom: 0, right: 4)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 1),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: Self.height),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func separator() -> NSView {
        let line = NSBox()
        line.boxType = .separator
        line.translatesAutoresizingMaskIntoConstraints = false
        line.heightAnchor.constraint(equalToConstant: 12).isActive = true
        return line
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        dirtyRect.intersection(bounds).fill()
        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill() // 顶部分隔线（flipped 坐标）
    }

    override var isFlipped: Bool { true }

    private func rebuildEncodingItems(current: FileEncoding?) {
        encodingPopup.removeAllItems()
        for (index, encoding) in FileEncoding.presets.enumerated() {
            encodingPopup.addItem(withTitle: encoding.name)
            encodingPopup.lastItem?.tag = index
        }
        if let current, current.presetTag < 0 {
            encodingPopup.menu?.insertItem(.separator(), at: 0)
            let item = NSMenuItem(title: current.name, action: nil, keyEquivalent: "")
            item.tag = -1
            encodingPopup.menu?.insertItem(item, at: 0)
        }
    }

    func update(lineEnding: LineEnding, encoding: FileEncoding) {
        lineEndingPopup.selectItem(withTag: lineEnding.tag)
        if encoding.presetTag < 0 || encodingPopup.menu?.item(withTag: -1) != nil {
            rebuildEncodingItems(current: encoding)
        }
        encodingPopup.selectItem(withTag: encoding.presetTag)
    }
}
