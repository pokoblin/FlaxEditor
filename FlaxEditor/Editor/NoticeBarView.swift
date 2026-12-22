import AppKit

/// 编辑区顶部的提示条（编码可能识别错、换行符混用等）。隐藏时高度为 0
final class NoticeBarView: NSView {
    enum Style { case info, warning }

    var onClose: (() -> Void)?

    private let icon = NSImageView()
    private let label = NSTextField(wrappingLabelWithString: "")
    private let actions = NSStackView()
    private let closeButton = NSButton()
    private var collapse: NSLayoutConstraint!
    private var style = Style.info

    override init(frame: NSRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 12)
        label.textColor = .labelColor
        label.maximumNumberOfLines = 2
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        icon.setContentHuggingPriority(.required, for: .horizontal)
        actions.orientation = .horizontal
        actions.spacing = 6
        actions.setContentHuggingPriority(.required, for: .horizontal)
        closeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: String(localized: "Close"))
        closeButton.isBordered = false
        closeButton.toolTip = String(localized: "Close")
        closeButton.target = self
        closeButton.action = #selector(close(_:))
        closeButton.setContentHuggingPriority(.required, for: .horizontal)

        let row = NSStackView(views: [icon, label, actions, closeButton])
        row.orientation = .horizontal
        row.spacing = 8
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        collapse = heightAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5).withPriority(.defaultHigh),
        ])
        clipsToBounds = true
        hide()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(_ message: String, style: Style, actions views: [NSView], toolTip: String? = nil) {
        self.style = style
        label.stringValue = message
        label.toolTip = toolTip
        let symbol = style == .warning ? "exclamationmark.triangle.fill" : "info.circle.fill"
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        icon.contentTintColor = style == .warning ? .systemOrange : .secondaryLabelColor
        for view in actions.arrangedSubviews { actions.removeArrangedSubview(view); view.removeFromSuperview() }
        for view in views {
            if let control = view as? NSControl { control.controlSize = .small; control.font = .systemFont(ofSize: 11) }
            actions.addArrangedSubview(view)
        }
        isHidden = false
        collapse.isActive = false
        needsDisplay = true
    }

    func hide() {
        isHidden = true
        collapse.isActive = true
    }

    @objc private func close(_ sender: Any?) {
        hide()
        onClose?()
    }

    override func draw(_ dirtyRect: NSRect) {
        let fill = style == .warning ? NSColor.systemYellow.withAlphaComponent(0.14) : NSColor.controlAccentColor.withAlphaComponent(0.07)
        fill.setFill()
        bounds.fill()
        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: isFlipped ? bounds.maxY - 1 : 0, width: bounds.width, height: 1).fill()
    }
}

private extension NSLayoutConstraint {
    func withPriority(_ priority: NSLayoutConstraint.Priority) -> NSLayoutConstraint {
        self.priority = priority
        return self
    }
}
