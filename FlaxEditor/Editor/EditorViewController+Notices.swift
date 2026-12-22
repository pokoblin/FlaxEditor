import AppKit

extension EditorViewController {
    /// 打开文件后的提示：编码是猜的（或可能乱码）时提供重新解读 / 转为 UTF-8；换行符混用时提供统一并保存
    func updateNotice() {
        guard isViewLoaded else { return }
        if document.changedOnDisk, !dismissedNotices.contains(.changedOnDisk) {
            let message = String(localized: "This file was changed by another app. You also have unsaved changes here.")
            let reload = NSButton(title: String(localized: "Discard Changes and Reload"), target: self, action: #selector(reloadFromDiskFromNotice(_:)))
            noticeBar.show(message, style: .warning, actions: [reload])
            noticeBar.onClose = { [weak self] in self?.dismissNotice(.changedOnDisk) }
        } else if let problem = document.formattingProblem {
            // 命令的报错可能有很多行：提示条里放第一行，其余在工具提示里
            noticeBar.show(problem.split(whereSeparator: \.isNewline).first.map(String.init) ?? problem, style: .warning, actions: [], toolTip: problem)
            noticeBar.onClose = { [weak self] in self?.document.formattingProblem = nil }
        } else if document.fileURL != nil, document.encodingConfidence != .certain, !dismissedNotices.contains(.encoding) {
            let name = document.fileEncoding.name
            let doubtful = document.encodingConfidence == .doubtful
            let message = doubtful
                ? String(localized: "This file may not display correctly. It was read as \(name).")
                : String(localized: "Read as \(name), detected automatically.")
            var actions: [NSView] = [reopenEncodingPopup()]
            if document.fileEncoding.encoding != .utf8 {
                actions.append(NSButton(title: String(localized: "Convert to UTF-8"), target: self, action: #selector(convertNoticeToUTF8(_:))))
            }
            noticeBar.show(message, style: doubtful ? .warning : .info, actions: actions)
            noticeBar.onClose = { [weak self] in self?.dismissNotice(.encoding) }
        } else if let mixed = document.mixedLineEndings, !dismissedNotices.contains(.lineEndings) {
            let counts = LineEnding.allCases.compactMap { ending in mixed[ending].map { "\(ending.label) \($0)" } }.joined(separator: ", ")
            let target = document.lineEndingOnSave.label
            let message = String(localized: "Mixed line endings (\(counts)). Saving uses \(target) throughout.")
            let button = NSButton(title: String(localized: "Unify to \(target) and Save"), target: self, action: #selector(unifyLineEndingsFromNotice(_:)))
            noticeBar.show(message, style: .info, actions: [button])
            noticeBar.onClose = { [weak self] in self?.dismissNotice(.lineEndings) }
        } else {
            noticeBar.hide()
        }
    }

    private func dismissNotice(_ notice: EditorNotice) {
        dismissedNotices.insert(notice)
        updateNotice()
    }

    private func reopenEncodingPopup() -> NSPopUpButton {
        let popup = NSPopUpButton(frame: .zero, pullsDown: true)
        popup.addItem(withTitle: String(localized: "Reopen with Encoding"))
        var seen = Set<UInt>()
        for (index, preset) in FileEncoding.presets.enumerated() where seen.insert(preset.encoding.rawValue).inserted {
            popup.addItem(withTitle: preset.withBOM ? String.localizedName(of: preset.encoding) : preset.name)
            popup.lastItem?.tag = index
            popup.lastItem?.state = preset.encoding == document.fileEncoding.encoding ? .on : .off
        }
        popup.target = self
        popup.action = #selector(reopenFromNotice(_:))
        return popup
    }

    @objc private func reopenFromNotice(_ sender: NSPopUpButton) {
        guard let item = sender.selectedItem, FileEncoding.presets.indices.contains(item.tag) else { return }
        let encoding = FileEncoding.presets[item.tag].encoding
        let reopen = { [weak self] in
            guard let self else { return }
            do {
                try self.document.reinterpret(as: encoding)
            } catch {
                self.presentError(error)
            }
            self.updateStatus()
        }
        guard document.isDocumentEdited, let window = view.window else { return reopen() }
        let alert = NSAlert()
        alert.messageText = String(localized: "Discard your changes and reopen?")
        alert.informativeText = String(localized: "The file is read again from disk.")
        alert.addButton(withTitle: String(localized: "Reopen"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.beginSheetModal(for: window) { response in
            if response == .alertFirstButtonReturn { reopen() }
        }
    }

    @objc private func reloadFromDiskFromNotice(_ sender: Any?) {
        document.reloadFromDisk()
    }

    @objc private func convertNoticeToUTF8(_ sender: Any?) {
        document.setFileEncoding(.utf8)
        document.save(nil)
        updateStatus()
    }

    @objc private func unifyLineEndingsFromNotice(_ sender: Any?) {
        document.save(nil)
    }
}

enum EditorNotice: Hashable {
    case encoding, lineEndings, changedOnDisk
}
