import AppKit
import EditorCore

/// 「Shell 过滤」：把选区（无选区为全文）作为 stdin 交给一条命令，用输出替换。
/// 命令在后台执行，出错时不替换，错误显示在 sheet 里；记住最近 10 条命令。
final class ShellFilterSheetController: CompactSheetController, NSComboBoxDelegate {
    private static let historyKey = "shellFilterHistory"
    private static let historyLimit = 10
    static let timeout: TimeInterval = 10

    private let input: String
    private let directory: URL?
    private let completion: (String) -> Void

    private let commandBox = NSComboBox()
    private let message = NSTextField(wrappingLabelWithString: "")
    private let spinner = NSProgressIndicator()
    private var running: ShellCommand?

    /// input：送进命令的原文；completion 收到要替换进去的文本
    init(input: String, scope: String, directory: URL?, completion: @escaping (String) -> Void) {
        self.input = input
        self.directory = directory
        self.completion = completion

        commandBox.controlSize = .small
        commandBox.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        commandBox.placeholderString = "sort -u   jq .   awk '{print $2}'   column -t"
        commandBox.completes = true
        commandBox.numberOfVisibleItems = Self.historyLimit
        let history = UserDefaults.standard.stringArray(forKey: Self.historyKey) ?? []
        commandBox.addItems(withObjectValues: history)
        commandBox.stringValue = history.first ?? ""
        commandBox.widthAnchor.constraint(greaterThanOrEqualToConstant: 420).isActive = true

        let hint = NSTextField(labelWithString: String(localized: "\(scope) is passed to zsh as stdin, and the output replaces it. Directory: \(directory.map { ($0.path as NSString).abbreviatingWithTildeInPath } ?? "~")"))
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        hint.lineBreakMode = .byTruncatingMiddle
        hint.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        message.font = .monospacedSystemFont(ofSize: 10.5, weight: .regular)
        message.textColor = .systemRed
        message.maximumNumberOfLines = 6
        message.isSelectable = true
        message.isHidden = true

        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false

        let row = NSStackView(views: [commandBox, spinner])
        row.orientation = .horizontal
        row.spacing = 6
        let content = NSStackView(views: [row, hint, message])
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 6
        for view in [row, hint, message] as [NSView] {
            view.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        }

        super.init(title: String(localized: "Shell Filter"), confirmTitle: String(localized: "Run"), content: content, width: 520)
        commandBox.delegate = self
    }

    override func beginSheet(for parent: NSWindow) {
        super.beginSheet(for: parent)
        window?.makeFirstResponder(commandBox)
    }

    // MARK: 运行

    override func confirm(_ sender: Any?) {
        let command = commandBox.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard running == nil, !command.isEmpty else { NSSound.beep(); return }
        remember(command)
        showMessage(nil)
        setRunning(true)

        let shell = ShellCommand(command: command, input: ShellCommand.input(for: input), directory: directory, timeout: Self.timeout)
        running = shell
        shell.run { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.running === shell else { return }
                self.running = nil
                self.setRunning(false)
                switch result {
                case let .success(output):
                    self.completion(ShellCommand.replacement(for: output, original: self.input))
                    self.end()
                case .failure(.cancelled):
                    self.showMessage(String(localized: "Cancelled"))
                case let .failure(failure):
                    self.showMessage(failure.description)
                }
            }
        }
    }

    /// 运行中按取消只停止命令，再按一次才关闭
    override func cancel(_ sender: Any?) {
        if let running {
            running.cancel()
        } else {
            end()
        }
    }

    private func setRunning(_ isRunning: Bool) {
        confirmButton.isEnabled = !isRunning
        commandBox.isEnabled = !isRunning
        if isRunning { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        if !isRunning { window?.makeFirstResponder(commandBox) }
    }

    private func showMessage(_ text: String?) {
        message.stringValue = text ?? ""
        message.isHidden = text == nil
        guard let window else { return }
        window.layoutIfNeeded()
        var frame = window.frame
        let size = window.frameRect(forContentRect: NSRect(origin: .zero, size: window.contentView!.fittingSize)).size
        frame.origin.y += frame.height - size.height
        frame.size.height = size.height
        window.setFrame(frame, display: true, animate: false)
    }

    private func remember(_ command: String) {
        var history = UserDefaults.standard.stringArray(forKey: Self.historyKey) ?? []
        history.removeAll { $0 == command }
        history.insert(command, at: 0)
        history = Array(history.prefix(Self.historyLimit))
        UserDefaults.standard.set(history, forKey: Self.historyKey)
        commandBox.removeAllItems()
        commandBox.addItems(withObjectValues: history)
    }
}
