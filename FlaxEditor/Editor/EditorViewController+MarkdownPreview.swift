import AppKit
import UniformTypeIdentifiers
import EditorCore

/// Markdown 预览：右侧分栏、三种显示方式、与编辑器双向同步滚动
extension EditorViewController: NSSplitViewDelegate {
    var isMarkdown: Bool { document.syntax?.name == "Markdown" }

    /// 实际生效的模式（非 Markdown 文档总是仅编辑）
    var effectivePreviewMode: MarkdownPreviewMode { isMarkdown && !isWriting ? previewMode : .editor }

    // MARK: 菜单动作

    /// ⇧⌘V：仅编辑 → 分栏 → 仅预览 → 仅编辑
    @objc func cycleMarkdownPreview(_ sender: Any?) {
        guard isMarkdown else { return NSSound.beep() }
        setPreviewMode(previewMode.next)
    }

    /// 菜单项（tag 为模式序号）或状态栏的分段控件
    @objc func changeMarkdownPreviewMode(_ sender: Any?) {
        let index: Int
        if let control = sender as? NSSegmentedControl {
            index = control.selectedSegment
        } else if let item = sender as? NSMenuItem {
            index = item.tag
        } else {
            return
        }
        guard isMarkdown, MarkdownPreviewMode.allCases.indices.contains(index) else { return }
        setPreviewMode(MarkdownPreviewMode.allCases[index])
    }

    func validateMarkdownPreviewCommand(_ menuItem: NSMenuItem) -> Bool? {
        switch menuItem.action {
        case #selector(cycleMarkdownPreview(_:)):
            return isMarkdown && !isWriting
        case #selector(exportMarkdownPDF(_:)):
            return isMarkdown
        case #selector(formatMarkdownTables(_:)):
            return isMarkdown && textView.isEditable
        case #selector(changeMarkdownPreviewMode(_:)):
            menuItem.state = isMarkdown && MarkdownPreviewMode.allCases.firstIndex(of: previewMode) == menuItem.tag ? .on : .off
            return isMarkdown && !isWriting
        default:
            return nil
        }
    }

    /// 文件 › 导出为 PDF…（预览工具条的按钮和右键菜单也走这里）：默认存到文档所在文件夹，字体字号沿用预览工具条
    @objc func exportMarkdownPDF(_ sender: Any?) {
        guard isMarkdown, let window = view.window else { return NSSound.beep() }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        let name = (document.displayName as NSString).deletingPathExtension
        panel.nameFieldStringValue = (name.isEmpty ? document.displayName : name) + ".pdf"
        if let url = document.fileURL { panel.directoryURL = url.deletingLastPathComponent() }
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            MarkdownPDFExporter.export(text: self.document.textStorage.string, documentURL: self.document.fileURL,
                                       title: name.isEmpty ? self.document.displayName : name, to: url) { [weak self] error in
                guard let error else { return }
                if let window = self?.view.window {
                    self?.presentError(error, modalFor: window, delegate: nil, didPresent: nil, contextInfo: nil)
                } else {
                    NSApp.presentError(error)
                }
            }
        }
    }

    private func setPreviewMode(_ mode: MarkdownPreviewMode) {
        let old = previewMode
        guard mode != old else { return updateMarkdownPreview() }
        previewMode = mode
        EditorSettings.shared.markdownPreviewMode = mode
        // 从仅预览切回来时，编辑器跳到预览看到的位置，再让预览跟上编辑器
        if old == .preview, let preview = markdownPreview {
            preview.topLine { [weak self] line in
                guard let self, self.previewMode == mode else { return }
                self.updateMarkdownPreview()
                if let line {
                    self.view.layoutSubtreeIfNeeded()
                    self.scrollEditor(toLine: line, atTop: line <= 0, atBottom: false)
                    self.syncPreviewToEditor()
                }
            }
            return
        }
        updateMarkdownPreview()
    }

    // MARK: 布局

    /// 按当前模式显示或移除预览（打开、换语法、切换模式时调用）
    func updateMarkdownPreview() {
        let mode = effectivePreviewMode
        statusBar.setPreviewMode(isMarkdown ? mode : nil)
        guard mode != .editor else {
            if let preview = markdownPreview {
                preview.view.removeFromSuperview()
                markdownPreview = nil
            }
            showEditorPane(true)
            updateOutlineRing()
            if view.window?.firstResponder !== textView { view.window?.makeFirstResponder(textView) }
            return
        }
        let preview: MarkdownPreviewController
        if let existing = markdownPreview {
            preview = existing
            preview.documentURL = document.fileURL
        } else {
            preview = MarkdownPreviewController()
            preview.documentURL = document.fileURL
            preview.onScroll = { [weak self] line, atTop, atBottom in
                guard let self else { return }
                self.previewDidScroll(line: line, atBottom: atBottom)
                guard self.effectivePreviewMode == .split else { return }
                self.scrollEditor(toLine: line, atTop: atTop, atBottom: atBottom)
            }
            preview.onContentUpdate = { [weak self] in
                guard let self, self.effectivePreviewMode == .split else { return }
                self.syncPreviewToEditor()
            }
            preview.onOpenMarkdown = { [weak self] url in self?.openLinkedDocument(url) }
            preview.onOpenWikiLink = { [weak self] target, heading in self?.openWikiLink(target: target, heading: heading) }
            preview.onExportPDF = { [weak self] in self?.exportMarkdownPDF(nil) }
            markdownPreview = preview
            splitView.addArrangedSubview(preview.view)
            preview.setText(self.document.textStorage.string, immediately: true)
            needsPreviewDividerPosition = true
        }
        let wasHidden = scrollView.superview == nil
        showEditorPane(mode != .preview)
        previewPosition = nil
        updateOutlineRing()
        if mode == .split, wasHidden { needsPreviewDividerPosition = true }
        view.needsLayout = true
        applyPreviewDividerPositionIfNeeded()
        if mode == .preview {
            preview.focus()
        } else {
            if view.window?.firstResponder !== textView { view.window?.makeFirstResponder(textView) }
            syncPreviewToEditor()
        }
    }

    /// 仅预览时把编辑区移出分栏（隐藏的子视图仍会画出分隔线）
    private func showEditorPane(_ visible: Bool) {
        let isVisible = scrollView.superview === splitView
        guard visible != isVisible else { return }
        if visible {
            splitView.insertArrangedSubview(scrollView, at: 0)
        } else {
            splitView.removeArrangedSubview(scrollView)
            scrollView.removeFromSuperview()
        }
        splitView.adjustSubviews()
    }

    func applyPreviewDividerPositionIfNeeded() {
        guard needsPreviewDividerPosition, effectivePreviewMode == .split, splitView.bounds.width > 0 else { return }
        needsPreviewDividerPosition = false
        splitView.setPosition((splitView.bounds.width * EditorSettings.shared.markdownPreviewSplit).rounded(), ofDividerAt: 0)
    }

    /// 打开链接到的文件；reveal 在文档打开后执行
    func openLinkedDocument(_ url: URL, then reveal: ((Document) -> Void)? = nil) {
        if let project = view.window?.windowController as? ProjectWindowController, reveal == nil {
            project.openFile(url)
        } else {
            NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { document, _, error in
                if let document = document as? Document { reveal?(document) }
                if let error, (error as? CocoaError)?.code != .userCancelled { NSApp.presentError(error) }
            }
        }
    }

    // MARK: NSSplitViewDelegate

    func splitView(_ splitView: NSSplitView, constrainMinCoordinate proposedMinimumPosition: CGFloat, ofSubviewAt dividerIndex: Int) -> CGFloat {
        max(proposedMinimumPosition, 160)
    }

    func splitView(_ splitView: NSSplitView, constrainMaxCoordinate proposedMaximumPosition: CGFloat, ofSubviewAt dividerIndex: Int) -> CGFloat {
        min(proposedMaximumPosition, splitView.bounds.width - 160)
    }

    func splitViewDidResizeSubviews(_ notification: Notification) {
        // 用户拖动分隔线时记下比例（窗口缩放时各栏按比例变化，比例不变）
        guard effectivePreviewMode == .split, !needsPreviewDividerPosition, splitView.bounds.width > 320,
              NSApp.currentEvent?.type == .leftMouseDragged else { return }
        EditorSettings.shared.markdownPreviewSplit = Double(scrollView.frame.width / splitView.bounds.width)
    }

    // MARK: 同步滚动

    /// 编辑器滚动后，下一轮把预览滚到对应位置（同一轮的多次滚动只同步一次）
    func schedulePreviewSync() {
        guard effectivePreviewMode == .split, !needsPreviewSync else { return }
        needsPreviewSync = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.needsPreviewSync = false
            self.syncPreviewToEditor()
        }
    }

    func syncPreviewToEditor() {
        guard let preview = markdownPreview, effectivePreviewMode == .split else { return }
        let position = editorTopLine()
        preview.scroll(toLine: position.atTop ? 0 : position.line, atBottom: position.atBottom)
    }

    /// 编辑器可见区顶部所在的源码行（带小数：行内的位置）
    private func editorTopLine() -> (line: Double, atTop: Bool, atBottom: Bool) {
        let clip = scrollView.contentView.bounds
        let maxY = textView.frame.height - clip.height
        if clip.minY <= 0 { return (0, true, false) }
        if maxY > 0, clip.minY >= maxY - 1 { return (Double(lineIndex.count), false, true) }
        guard let layoutManager = textView.layoutManager, let container = textView.textContainer else { return (0, true, false) }
        let y = clip.minY - textView.textContainerOrigin.y
        let glyph = layoutManager.glyphIndex(for: NSPoint(x: 0, y: max(0, y)), in: container)
        let character = layoutManager.characterIndexForGlyph(at: glyph)
        let line = lineIndex.line(at: min(character, document.textStorage.length))
        guard let rect = rect(ofLine: line), rect.height > 0 else { return (Double(line), false, false) }
        let fraction = min(max((y - rect.minY) / rect.height, 0), 1)
        return (Double(line) + Double(fraction), false, false)
    }

    /// 把编辑器滚到源码行 line（带小数）处
    func scrollEditor(toLine line: Double, atTop: Bool, atBottom: Bool) {
        let clip = scrollView.contentView
        let maxY = max(0, textView.frame.height - clip.bounds.height)
        var y: CGFloat
        if atTop {
            y = 0
        } else if atBottom {
            y = maxY
        } else {
            let whole = Int(line.rounded(.down))
            guard let rect = rect(ofLine: whole) else { return }
            y = rect.minY + rect.height * CGFloat(line - Double(whole)) + textView.textContainerOrigin.y
        }
        y = min(max(y.rounded(), 0), maxY)
        guard abs(clip.bounds.minY - y) >= 1 else { return }
        isScrollingFromPreview = true
        clip.scroll(to: NSPoint(x: clip.bounds.minX, y: y))
        scrollView.reflectScrolledClipView(clip)
        isScrollingFromPreview = false
    }

    /// 一行源码（含自动换行出来的各段）在文本视图里的位置
    private func rect(ofLine line: Int) -> NSRect? {
        guard let layoutManager = textView.layoutManager, let container = textView.textContainer, lineIndex.count > 0 else { return nil }
        let line = min(max(line, 0), lineIndex.count - 1)
        let length = document.textStorage.length
        let start = min(lineIndex.start(ofLine: line), length)
        let end = line + 1 < lineIndex.count ? lineIndex.start(ofLine: line + 1) : length
        let range = NSRange(location: start, length: max(0, end - start))
        if range.length == 0 {
            // 末尾的空行：接在上一行下面
            guard line > 0, let previous = rect(ofLine: line - 1) else { return nil }
            let height = textView.font.map { layoutManager.defaultLineHeight(for: $0) } ?? previous.height
            return NSRect(x: previous.minX, y: previous.maxY, width: previous.width, height: height)
        }
        layoutManager.ensureLayout(forCharacterRange: range)
        let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        return layoutManager.boundingRect(forGlyphRange: glyphs, in: container)
    }
}
