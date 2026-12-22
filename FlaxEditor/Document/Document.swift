import AppKit
import CryptoKit
import EditorCore

extension Notification.Name {
    /// 文本被整体替换（打开 / 还原 / 重新解读编码）
    static let documentDidReloadText = Notification.Name("FlaxDocumentDidReloadText")
    /// 编码或换行符改变
    static let documentFormatDidChange = Notification.Name("FlaxDocumentFormatDidChange")
    /// 语法（高亮语言）改变
    static let documentSyntaxDidChange = Notification.Name("FlaxDocumentSyntaxDidChange")
    /// 修改状态改变（编辑、撤销、保存）
    static let documentEditedDidChange = Notification.Name("FlaxDocumentEditedDidChange")
    /// 文件位置改变（另存为、移动）；userInfo["old"] 为原 URL
    static let documentFileURLDidChange = Notification.Name("FlaxDocumentFileURLDidChange")
    /// 磁盘上的文件被别的程序改了，而文档有未保存的改动（或这种状态解除了）
    static let documentChangedOnDiskDidChange = Notification.Name("FlaxDocumentChangedOnDiskDidChange")
    /// 即将从磁盘重新读入（编辑器先记下选区和滚动位置）
    static let documentWillReloadFromDisk = Notification.Name("FlaxDocumentWillReloadFromDisk")
    /// 文档即将关闭（分屏里显示它的编辑器跟着收起）
    static let documentWillClose = Notification.Name("FlaxDocumentWillClose")
}

final class Document: NSDocument {
    /// 文本内容（内部换行统一为 LF）
    let textStorage = NSTextStorage()

    private(set) var fileEncoding: FileEncoding = .utf8
    private(set) var lineEnding: LineEnding = .lf
    /// 打开时编码识别的可信程度（编辑器据此提示可能的乱码）
    private(set) var encodingConfidence: FileEncoding.Confidence = .certain
    /// 文件里混用的换行符及次数（保存后统一为 lineEnding，随即清空）
    private(set) var mixedLineEndings: [LineEnding: Int]?

    /// 高亮语言；nil 为纯文本
    private(set) var syntax: SyntaxDefinition?
    /// 用户手动选过语言后不再自动识别
    private var syntaxIsManual = false

    /// 单词补全用的全文单词索引（后台维护）
    private(set) lazy var words = DocumentWordIndex(document: self)

    nonisolated override class var autosavesInPlace: Bool { true }

    override init() {
        super.init()
        textStorage.delegate = WideGlyphFontFixer.shared
        // 新文档用设置里的默认编码和换行符；打开的文件随后按内容识别
        fileEncoding = EditorSettings.shared.newDocumentEncoding
        lineEnding = EditorSettings.shared.newDocumentLineEnding
        NotificationCenter.default.addObserver(self, selector: #selector(syntaxDefinitionsDidChange(_:)),
                                               name: .syntaxDefinitionsDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(storageDidChangeCharacters(_:)),
                                               name: NSTextStorage.didProcessEditingNotification, object: textStorage)
    }

    /// 文本每改一次加一，用来判断先编码好的保存数据是否还对得上
    private(set) var textGeneration = 0
    /// 自动保存前检查编码时已经编码好的数据，data(ofType:) 直接用，免得整篇再编码一遍
    private var preparedSaveData: (data: Data, generation: Int, encoding: FileEncoding, lineEnding: LineEnding)?

    @objc private func storageDidChangeCharacters(_ notification: Notification) {
        if textStorage.editedMask.contains(.editedCharacters) { textGeneration &+= 1 }
    }

    nonisolated override var fileURL: URL? {
        didSet {
            let old = oldValue, new = fileURL
            performOnMain { [self] in fileURLDidChange(from: old, to: new) }
        }
    }

    private func fileURLDidChange(from oldValue: URL?, to fileURL: URL?) {
        if fileURL?.lastPathComponent != oldValue?.lastPathComponent { detectSyntax() }
        if fileURL != oldValue {
            NotificationCenter.default.post(name: .documentFileURLDidChange, object: self,
                                            userInfo: oldValue.map { ["old": $0] } ?? [:])
        }
    }

    override func updateChangeCount(_ change: NSDocument.ChangeType) {
        super.updateChangeCount(change)
        postEditedChange()
    }

    override func updateChangeCount(withToken changeCountToken: Any, for saveOperation: NSDocument.SaveOperationType) {
        super.updateChangeCount(withToken: changeCountToken, for: saveOperation)
        postEditedChange()
    }

    private func postEditedChange() {
        performOnMain { [self] in NotificationCenter.default.post(name: .documentEditedDidChange, object: self) }
    }

    /// 从没保存过且没有内容：关闭时没什么可丢的
    var isEmptyUntitled: Bool { fileURL == nil && textStorage.length == 0 }

    /// 关闭时不用问：从没保存过、也没有内容（不管设置怎么选）
    var closesWithoutAsking: Bool { isEmptyUntitled }

    /// 关闭没保存过的新文档：空的直接关；有内容按设置「关闭未命名文档时」询问，或先存进 iCloud Drive 草稿，存不了再照常询问
    override func canClose(withDelegate delegate: Any, shouldClose shouldCloseSelector: Selector?,
                           contextInfo: UnsafeMutableRawPointer?) {
        if closesWithoutAsking, let shouldCloseSelector {
            if isDocumentEdited { updateChangeCount(.changeCleared) }
            return replyShouldClose(delegate, shouldCloseSelector, contextInfo)
        }
        // 当前编码表示不了的改动：自动保存写不进文件，不问就关会把改动丢掉
        if fileURL != nil, let shouldCloseSelector, unencodableText != nil {
            return askAboutUnencodableText { self.replyShouldClose(delegate, shouldCloseSelector, contextInfo, $0) }
        }
        guard DraftStore.canSave(self), let shouldCloseSelector else {
            return super.canClose(withDelegate: delegate, shouldClose: shouldCloseSelector, contextInfo: contextInfo)
        }
        DraftStore.save(self) { saved in
            if saved {
                self.replyShouldClose(delegate, shouldCloseSelector, contextInfo)
            } else {
                self.askToClose(withDelegate: delegate, shouldClose: shouldCloseSelector, contextInfo: contextInfo)
            }
        }
    }

    /// canClose 的闭包版（项目窗口关标签用）
    func canClose(completion: @escaping (Bool) -> Void) {
        let reply = CloseReply(completion)
        canClose(withDelegate: reply, shouldClose: #selector(CloseReply.document(_:shouldClose:contextInfo:)), contextInfo: nil)
    }

    /// 回调签名：- (void)document:(NSDocument *)doc shouldClose:(BOOL)shouldClose contextInfo:(void *)contextInfo
    private func replyShouldClose(_ delegate: Any, _ selector: Selector, _ contextInfo: UnsafeMutableRawPointer?, _ shouldClose: Bool = true) {
        let target = delegate as AnyObject
        typealias Reply = @convention(c) (AnyObject, Selector, NSDocument, Bool, UnsafeMutableRawPointer?) -> Void
        let reply = unsafeBitCast(target.method(for: selector), to: Reply.self)
        reply(target, selector, self, shouldClose, contextInfo)
    }

    /// 关闭时有当前编码存不了的改动：存为 UTF-8、不存、或取消
    private func askAboutUnencodableText(_ reply: @escaping (Bool) -> Void) {
        let alert = NSAlert()
        alert.messageText = String(localized: "Couldn’t save using \(fileEncoding.name)")
        alert.informativeText = String(localized: "The text contains characters this encoding can’t represent. Choose another encoding (such as UTF-8) and save again.")
        alert.addButton(withTitle: String(localized: "Save as UTF-8"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.addButton(withTitle: String(localized: "Don’t Save"))
        let handle: (NSApplication.ModalResponse) -> Void = { [self] response in
            switch response {
            case .alertFirstButtonReturn:
                guard let url = fileURL, let type = fileType else { return reply(false) }
                setFileEncoding(.utf8)
                save(to: url, ofType: type, for: .saveOperation) { error in
                    if let error { self.presentError(error) }
                    reply(error == nil)
                }
            case .alertThirdButtonReturn:
                unsavedText = nil
                updateChangeCount(.changeCleared)
                reply(true)
            default:
                reply(false)
            }
        }
        if let window = windowForSheet ?? ProjectWindowController.owner(of: self)?.window {
            alert.beginSheetModal(for: window, completionHandler: handle)
        } else {
            handle(alert.runModal())
        }
    }

    private func askToClose(withDelegate delegate: Any, shouldClose selector: Selector?, contextInfo: UnsafeMutableRawPointer?) {
        super.canClose(withDelegate: delegate, shouldClose: selector, contextInfo: contextInfo)
    }

    /// 文件 › 在 Finder 中显示（没保存过的文档不可用）
    @objc func showInFinder(_ sender: Any?) {
        guard let fileURL else { return NSSound.beep() }
        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(showInFinder(_:)) { return fileURL != nil }
        return super.validateUserInterfaceItem(item)
    }

    override func close() {
        NotificationCenter.default.post(name: .documentWillClose, object: self)
        super.close()
    }

    /// 在显示它的编辑器里把光标移到 location（刚打开时等窗口排好再移）
    func reveal(_ location: Int) {
        let editor = windowControllers.lazy.compactMap { ($0 as? DocumentWindowController)?.editor }.first
            ?? ProjectWindowController.owner(of: self)?.existingEditor(for: self)
        DispatchQueue.main.async { [self] in
            editor?.reveal(range: NSRange(location: min(location, textStorage.length), length: 0))
        }
    }

    override func makeWindowControllers() {
        // 崩溃后重新打开的未命名标签副本：放回原来的项目标签
        if ProjectWindowController.adoptReopenedUntitled(self) { return }
        // 已被项目窗口接管，或位于已打开的项目文件夹内：在项目窗口中显示
        if let project = ProjectWindowController.owner(of: self)
            ?? fileURL.flatMap({ ProjectWindowController.project(containing: $0) }) {
            project.show(self)
            return
        }
        addWindowController(DocumentWindowController(document: self))
    }

    // MARK: 文件在别处被修改

    /// 磁盘上的文件比文档新，但文档有未保存的改动，没有自动重新读入
    private(set) var changedOnDisk = false {
        didSet { if changedOnDisk != oldValue { NotificationCenter.default.post(name: .documentChangedOnDiskDidChange, object: self) } }
    }

    /// 文件被别的程序改动（git checkout、格式化工具等）。NSDocument 自己不会重新读入，这里补上：
    /// 没有未保存的改动就直接重新读入，有就交给编辑器提示
    nonisolated override func presentedItemDidChange() {
        super.presentedItemDidChange()
        performOnMain { [self] in fileDidChangeOnDisk() }
    }

    private func fileDidChangeOnDisk() {
        guard let url = fileURL, let known = fileModificationDate,
              let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
              date > known else { return }
        // 只改了修改时间、内容没变（touch、git checkout 出同样的内容）：不重新读入，免得清掉撤销历史和手选的编码
        if let diskDigest, let data = try? Data(contentsOf: url), SHA256.hash(data: data) == diskDigest {
            fileModificationDate = date
            return
        }
        if isDocumentEdited {
            changedOnDisk = true
        } else {
            reloadFromDisk()
        }
    }

    /// 丢掉文档里的内容，从磁盘重新读入
    func reloadFromDisk() {
        guard let url = fileURL, let type = fileType else { return }
        NotificationCenter.default.post(name: .documentWillReloadFromDisk, object: self)
        do {
            try revert(toContentsOf: url, ofType: type)
            changedOnDisk = false
        } catch {
            presentError(error)
        }
    }

    // MARK: 读写

    nonisolated override func read(from data: Data, ofType typeName: String) throws {
        // 文件不并发读取（canConcurrentlyReadDocuments 为 false），AppKit 在主线程调用
        performOnMainAndWait {
            diskDigest = SHA256.hash(data: data)
            let result = FileEncoding.detectWithConfidence(data, prefersGB18030: EditorSettings.shared.prefersGB18030)
            load(string: result.string, encoding: result.encoding, confidence: result.confidence)
        }
    }

    /// 自动保存时当前编码表示不了的文本：不写文件，退出时放进窗口恢复数据，下次打开时还原（nil 表示没有）
    private(set) var unsavedText: String?
    /// 磁盘上这个文件的内容摘要（读入、存盘时记下），用来分辨文件是否真的被别的程序改过
    private var diskDigest: SHA256.Digest?
    /// data(ofType:) 刚生成、正要写出的内容的摘要；写到 fileURL 成功后才算数
    private var writingDigest: SHA256.Digest?

    /// 手动保存（不含自动保存）前按设置删除行尾空白、补文末换行
    override func save(to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType,
                       completionHandler: @escaping (Error?) -> Void) {
        if saveOperation == .saveOperation || saveOperation == .saveAsOperation {
            applySaveCleanup()
        }
        // 自动保存写不了（编码无法表示）时不报错，免得退出被错误提示卡住：文本留在恢复数据里
        if saveOperation == .autosaveInPlaceOperation || saveOperation == .autosaveElsewhereOperation {
            guard let data = fileEncoding.encode(textStorage.string.converting(to: lineEnding)) else {
                unsavedText = textStorage.mutableString.copy() as? String
                invalidateRestorableState()
                completionHandler(nil)
                return
            }
            preparedSaveData = (data, textGeneration, fileEncoding, lineEnding)
        }
        unsavedText = nil
        super.save(to: url, ofType: typeName, for: saveOperation) { [weak self] error in
            self?.preparedSaveData = nil
            // 项目里的未命名标签第一次自动保存后才有副本位置：让项目窗口重新记恢复数据
            if error == nil, saveOperation == .autosaveElsewhereOperation, let self, self.fileURL == nil {
                DispatchQueue.main.async { ProjectWindowController.owner(of: self)?.window?.invalidateRestorableState() }
            }
            // 存盘覆盖了磁盘上的版本
            if error == nil, let self, saveOperation != .autosaveElsewhereOperation {
                self.changedOnDisk = false
                self.diskDigest = self.writingDigest
            }
            self?.writingDigest = nil
            // 写出的文件换行符已统一，编码也按当前设置写出
            if error == nil, let self, saveOperation != .autosaveElsewhereOperation,
               self.mixedLineEndings != nil || self.encodingConfidence != .certain {
                self.mixedLineEndings = nil
                self.encodingConfidence = .certain
                NotificationCenter.default.post(name: .documentFormatDidChange, object: self)
            }
            completionHandler(error)
        }
    }

    // MARK: 打印

    /// 用编辑器字体打印纯文本（黑字白底，按纸宽折行）
    override func printOperation(withSettings printSettings: [NSPrintInfo.AttributeKey: Any]) throws -> NSPrintOperation {
        let info = (printInfo.copy() as? NSPrintInfo) ?? NSPrintInfo.shared
        info.dictionary().addEntries(from: printSettings)
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        let width = max(info.paperSize.width - info.leftMargin - info.rightMargin, 100)

        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 100))
        view.isEditable = false
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        let paragraph = NSMutableParagraphStyle()
        paragraph.tabStops = []
        paragraph.defaultTabInterval = CGFloat(EditorSettings.shared.tabWidth) * (" " as NSString).size(withAttributes: [.font: EditorSettings.shared.font]).width
        view.textStorage?.setAttributedString(NSAttributedString(string: textStorage.string, attributes: [
            .font: EditorSettings.shared.font, .foregroundColor: NSColor.black, .paragraphStyle: paragraph,
        ]))
        if let storage = view.textStorage { WideGlyphFontFixer.fix(storage, in: NSRange(location: 0, length: storage.length), font: EditorSettings.shared.font) }
        if let layoutManager = view.layoutManager, let container = view.textContainer {
            layoutManager.ensureLayout(for: container)
            view.setFrameSize(NSSize(width: width, height: ceil(layoutManager.usedRect(for: container).height)))
        }
        let operation = NSPrintOperation(view: view, printInfo: info)
        operation.jobTitle = displayName
        return operation
    }

    // MARK: 窗口恢复（退出后下次打开时）

    private enum RestorationKey {
        static let selection = "flaxSelection", scrollOrigin = "flaxScrollOrigin"
        static let unsavedText = "flaxUnsavedText", syntax = "flaxSyntax"
    }

    /// 独立窗口的编辑器（项目窗口里的文档由项目窗口记录）
    private var standaloneEditor: EditorViewController? {
        windowControllers.lazy.compactMap { ($0 as? DocumentWindowController)?.editor }.first
    }

    override func encodeRestorableState(with coder: NSCoder) {
        super.encodeRestorableState(with: coder)
        if let editor = standaloneEditor {
            let snapshot = editor.restorationSnapshot()
            coder.encode(NSStringFromRange(snapshot.selection), forKey: RestorationKey.selection)
            coder.encode(snapshot.scrollOrigin, forKey: RestorationKey.scrollOrigin)
        }
        if syntaxIsManual { coder.encode(syntax?.name ?? "", forKey: RestorationKey.syntax) }
        // 当前编码表示不了的文本写不进文件：放进恢复数据（同 CotEditor）
        if let text = unencodableText { coder.encode(text as NSString, forKey: RestorationKey.unsavedText) }
    }

    override func restoreState(with coder: NSCoder) {
        super.restoreState(with: coder)
        if let name = coder.decodeObject(of: NSString.self, forKey: RestorationKey.syntax) as String? {
            selectSyntax(name.isEmpty ? nil : SyntaxDefinitions.named(name))
        }
        if let text = coder.decodeObject(of: NSString.self, forKey: RestorationKey.unsavedText) as String? {
            restoreUnsavedText(text)
        }
        guard let selection = (coder.decodeObject(of: NSString.self, forKey: RestorationKey.selection) as String?).map(NSRangeFromString) else { return }
        let origin = coder.decodePoint(forKey: RestorationKey.scrollOrigin)
        DispatchQueue.main.async { [weak self] in
            self?.standaloneEditor?.applyRestoration(selection: selection, scrollOrigin: origin)
        }
    }

    /// 有改动且当前编码表示不了时的全文（nil：没有这种情况）
    var unencodableText: String? {
        guard isDocumentEdited || unsavedText != nil else { return nil }
        // 每次记恢复状态（选区、滚动都会触发）都整篇编码一遍太贵：文本、编码、换行符没变就用上次的判断
        let key = (textGeneration, fileEncoding, lineEnding)
        if let cache = encodabilityCache, cache.key == key {
            return cache.encodable ? nil : textStorage.mutableString.copy() as? String
        }
        let text = textStorage.mutableString.copy() as? String ?? ""
        let encodable = fileEncoding.canEncode(text.converting(to: lineEnding))
        encodabilityCache = (key, encodable)
        return encodable ? nil : text
    }
    private var encodabilityCache: (key: (Int, FileEncoding, LineEnding), encodable: Bool)?

    /// 还原上次没能写进文件的文本，并标记为已修改
    func restoreUnsavedText(_ text: String) {
        guard text != textStorage.string else { return }
        textStorage.replaceCharacters(in: NSRange(location: 0, length: textStorage.length), with: text)
        unsavedText = text
        NotificationCenter.default.post(name: .documentDidReloadText, object: self)
        updateChangeCount(.changeDone)
    }

    /// 批量替换文本（文件夹替换用）：有编辑器时可撤销，否则直接改并标记为已修改
    func applyReplacements(_ items: [(range: NSRange, string: String)], actionName: String) {
        guard !items.isEmpty else { return }
        if let textView = textStorage.layoutManagers.lazy.compactMap(\.firstTextView).first {
            textView.replace(ranges: items.map(\.range), with: items.map(\.string), actionName: actionName)
        } else {
            // 没有编辑器（标签还没显示过）时自己登记撤销：换回原文，新位置按前面替换的长度差推算
            let string = textStorage.string as NSString
            var delta = 0
            let inverse = items.map { item -> (range: NSRange, string: String) in
                let length = (item.string as NSString).length
                let range = NSRange(location: item.range.location + delta, length: length)
                delta += length - item.range.length
                return (range, string.substring(with: item.range))
            }
            textStorage.beginEditing()
            for item in items.reversed() {
                textStorage.replaceCharacters(in: item.range, with: item.string)
            }
            textStorage.endEditing()
            if let undoManager {
                undoManager.registerUndo(withTarget: self) { $0.applyReplacements(inverse, actionName: actionName) }
                undoManager.setActionName(actionName)
            } else {
                updateChangeCount(.changeDone)
            }
        }
    }

    private func applySaveCleanup() {
        let settings = EditorSettings.shared
        guard settings.trimsTrailingWhitespaceOnSave || settings.ensuresFinalNewlineOnSave else { return }
        let replacements = SaveCleanup.replacements(in: textStorage.string as NSString,
                                                    trimTrailingWhitespace: settings.trimsTrailingWhitespaceOnSave,
                                                    ensureFinalNewline: settings.ensuresFinalNewlineOnSave,
                                                    preserveMarkdownHardBreaks: syntax?.name == "Markdown")
        guard !replacements.isEmpty else { return }
        // 通过编辑器修改：可撤销，多光标、折叠等跟着调整
        if let textView = textStorage.layoutManagers.lazy.compactMap(\.firstTextView).first {
            textView.replace(ranges: replacements.map(\.range), with: replacements.map(\.string), actionName: String(localized: "Clean Up Before Saving"))
        } else {
            textStorage.beginEditing()
            for replacement in replacements.reversed() {
                textStorage.replaceCharacters(in: replacement.range, with: replacement.string)
            }
            textStorage.endEditing()
        }
    }

    override func data(ofType typeName: String) throws -> Data {
        let data = try makeData()
        writingDigest = SHA256.hash(data: data)
        return data
    }

    private func makeData() throws -> Data {
        if let prepared = preparedSaveData {
            preparedSaveData = nil
            if prepared.generation == textGeneration, prepared.encoding == fileEncoding, prepared.lineEnding == lineEnding {
                return prepared.data
            }
        }
        let text = textStorage.string.converting(to: lineEnding)
        guard let data = fileEncoding.encode(text) else {
            throw CocoaError(.fileWriteInapplicableStringEncoding, userInfo: [
                NSLocalizedDescriptionKey: String(localized: "Couldn’t save using \(fileEncoding.name)"),
                NSLocalizedRecoverySuggestionErrorKey: String(localized: "The text contains characters this encoding can’t represent. Choose another encoding (such as UTF-8) and save again."),
            ])
        }
        return data
    }

    override func prepareSavePanel(_ savePanel: NSSavePanel) -> Bool {
        savePanel.allowsOtherFileTypes = true
        savePanel.isExtensionHidden = false
        return true
    }

    override var shouldRunSavePanelWithAccessoryView: Bool { false }

    private func load(string: String, encoding: FileEncoding, confidence: FileEncoding.Confidence = .certain) {
        fileEncoding = encoding
        encodingConfidence = confidence
        lineEnding = LineEnding.detect(in: string) ?? .lf
        mixedLineEndings = LineEnding.mixedCounts(in: string)
        let normalized = string.normalizingLineEndings()
        textStorage.replaceCharacters(in: NSRange(location: 0, length: textStorage.length), with: normalized)
        detectSyntax()
        NotificationCenter.default.post(name: .documentDidReloadText, object: self)
        NotificationCenter.default.post(name: .documentFormatDidChange, object: self)
    }

    // MARK: 语法

    /// 按文件名和首行识别语言（手动选过则跳过）
    func detectSyntax() {
        guard !syntaxIsManual else { return }
        let text = textStorage.string as NSString
        let firstLine = text.substring(to: min(text.length, 256)).split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init)
        updateSyntax(SyntaxDefinitions.detect(fileName: fileURL?.lastPathComponent, firstLine: firstLine))
    }

    /// 手动选择语言（nil 为纯文本）
    func selectSyntax(_ definition: SyntaxDefinition?) {
        syntaxIsManual = true
        updateSyntax(definition)
    }

    /// 语法定义重新加载后换成新的定义对象
    @objc private func syntaxDefinitionsDidChange(_ notification: Notification) {
        if syntaxIsManual {
            updateSyntax(syntax.flatMap { SyntaxDefinitions.named($0.name) })
        } else {
            detectSyntax()
        }
    }

    private func updateSyntax(_ definition: SyntaxDefinition?) {
        guard definition !== syntax else { return }
        syntax = definition
        NotificationCenter.default.post(name: .documentSyntaxDidChange, object: self)
    }

    // MARK: 编码 / 换行符

    /// 修改保存时使用的换行符（可撤销）
    func setLineEnding(_ newValue: LineEnding) {
        guard newValue != lineEnding else { return }
        let old = lineEnding
        undoManager?.registerUndo(withTarget: self) { $0.setLineEnding(old) }
        undoManager?.setActionName(String(localized: "Change Line Endings"))
        lineEnding = newValue
        NotificationCenter.default.post(name: .documentFormatDidChange, object: self)
    }

    /// 修改保存时使用的编码（文本不变，可撤销）
    func setFileEncoding(_ newValue: FileEncoding) {
        guard newValue != fileEncoding else { return }
        let old = fileEncoding
        undoManager?.registerUndo(withTarget: self) { $0.setFileEncoding(old) }
        undoManager?.setActionName(String(localized: "Change Encoding"))
        fileEncoding = newValue
        NotificationCenter.default.post(name: .documentFormatDidChange, object: self)
    }

    /// 用指定编码重新读取磁盘上的文件（用于识别错误时纠正）
    func reinterpret(as encoding: String.Encoding) throws {
        guard let url = fileURL else { return }
        let data = try Data(contentsOf: url)
        guard let (string, fileEncoding) = FileEncoding.decode(data, as: encoding) else {
            throw CocoaError(.fileReadInapplicableStringEncoding, userInfo: [
                NSLocalizedDescriptionKey: String(localized: "Couldn’t read the file as \(String.localizedName(of: encoding))"),
            ])
        }
        undoManager?.removeAllActions()
        load(string: string, encoding: fileEncoding)
        updateChangeCount(.changeCleared)
    }
}

/// 接 canClose 的回调；AppKit 不保证持有 delegate，回调前自己留着
private final class CloseReply: NSObject {
    private static var pending: Set<CloseReply> = []
    private let completion: (Bool) -> Void

    init(_ completion: @escaping (Bool) -> Void) {
        self.completion = completion
        super.init()
        Self.pending.insert(self)
    }

    @objc func document(_ document: NSDocument, shouldClose: Bool, contextInfo: UnsafeMutableRawPointer?) {
        Self.pending.remove(self)
        completion(shouldClose)
    }
}
