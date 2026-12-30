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
    /// 对文档生效的 .editorconfig 设置改变
    static let documentConventionsDidChange = Notification.Name("FlaxDocumentConventionsDidChange")
    /// 格式化没成功的说明出现或消失
    static let documentFormattingProblemDidChange = Notification.Name("FlaxDocumentFormattingProblemDidChange")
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
        undoManager = LockableUndoManager()
        textStorage.delegate = WideGlyphFontFixer.shared
        // 新文档用设置里的默认编码和换行符；打开的文件随后按内容识别
        fileEncoding = EditorSettings.shared.newDocumentEncoding
        lineEnding = EditorSettings.shared.newDocumentLineEnding
        undeterminedEncoding = textGeneration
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
            if let oldValue, let fileURL { SnapshotStore.fileDidMove(from: oldValue, to: fileURL) }
            refreshConventions()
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
        // 保存成功才会到这里。冲突提示里选「仍要保存」时，save(to:) 收到的仍是最初的错误，不能只靠它的回调
        if saveOperation != .autosaveElsewhereOperation, saveOperation != .saveToOperation, let writingDigest {
            changedOnDisk = false
            diskDigest = writingDigest
        }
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
        flushFormatting()
        formatsNextSave = false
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

    /// 专注写作时，提示和保存面板显示在写作窗口上
    override var windowForSheet: NSWindow? { WritingWindowController.window(for: self) ?? super.windowForSheet }

    override func close() {
        flushFormatting()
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
        // 正等着格式化命令的保存：刚打的字可能还没算进 isDocumentEdited
        if isDocumentEdited || formatting?.isSaving == true {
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

    // MARK: 项目约定（.editorconfig）

    /// 对本文档生效的 .editorconfig 设置（没有或关掉时为空）
    private(set) var editorConfig = EditorConfigProperties()
    /// 查找 .editorconfig 时经过的目录，这些目录里的变化会影响本文档
    private(set) var editorConfigDirectories: [String] = []

    /// 文件里还看不出用什么换行符 / 编码（新文档、空文件、只有一行）时，记下当时的文本版本：
    /// 没有编辑过就可以直接按 .editorconfig 定，不算改动文件
    private var undeterminedLineEnding: Int?
    private var undeterminedEncoding: Int?
    /// 空文件在 .editorconfig 没写 charset 时用的编码
    private var emptyFileEncoding = EditorSettings.shared.newDocumentEncoding

    /// 本文档的缩进：.editorconfig > 按内容识别 > 全局设置
    var indent: IndentSettings {
        let settings = EditorSettings.shared
        let detected = settings.detectsIndentation && editorConfig.indentStyle == nil ? detectedIndentStyle : nil
        return IndentSettings(config: editorConfig, detected: detected, tabWidth: settings.tabWidth, insertsSpaces: settings.insertsSpaces)
    }

    /// 识别要扫全文，而缩进参考线每次绘制都会来取：文本没变就用缓存，变了也最多每 2 秒重新识别一次
    private var detectedIndentStyle: IndentStyle? {
        if let cache = indentStyleCache, cache.generation == textGeneration || Date().timeIntervalSince(cache.date) < 2 {
            return cache.style
        }
        let style = Indentation.detect(textStorage.string as NSString)
        indentStyleCache = (style, Date(), textGeneration)
        return style
    }
    private var indentStyleCache: (style: IndentStyle?, date: Date, generation: Int)?

    /// 重新查 .editorconfig（打开、改名、另存，或某一级的 .editorconfig 有变化时）
    func refreshConventions() {
        let resolved = fileURL.map(EditorConfigStore.shared.resolve) ?? (properties: EditorConfigProperties(), directories: [])
        if resolved.directories != editorConfigDirectories {
            editorConfigDirectories = resolved.directories
            EditorConfigStore.shared.setNeedsWatchUpdate()
        }
        let changed = resolved.properties != editorConfig
        editorConfig = resolved.properties
        adoptFormatForNewFile()
        if changed { NotificationCenter.default.post(name: .documentConventionsDidChange, object: self) }
    }

    private func adoptFormatForNewFile() {
        guard fileURL != nil, !isDocumentEdited else { return }
        let old = (lineEnding, fileEncoding)
        if undeterminedLineEnding == textGeneration { lineEnding = editorConfig.endOfLine.map(LineEnding.init) ?? .lf }
        if undeterminedEncoding == textGeneration { fileEncoding = editorConfig.charset.map(FileEncoding.init) ?? emptyFileEncoding }
        if old != (lineEnding, fileEncoding) { NotificationCenter.default.post(name: .documentFormatDidChange, object: self) }
    }

    /// 手动保存时会写出的换行符
    var lineEndingOnSave: LineEnding { editorConfig.endOfLine.map(LineEnding.init) ?? lineEnding }

    // MARK: 格式化

    /// 正在运行的格式化命令。finish 只会执行一次：命令结束时带着结果，或被提前收尾时为 nil
    private final class Formatting {
        let command: ShellCommand
        let isSaving: Bool
        let finish: (Result<[TextReplacement], FormatProblem>?) -> Void

        init(command: ShellCommand, isSaving: Bool, finish: @escaping (Result<[TextReplacement], FormatProblem>?) -> Void) {
            self.command = command
            self.isSaving = isSaving
            self.finish = finish
        }
    }

    private struct FormatProblem: Error { let reason: String }

    private var formatting: Formatting?
    /// 下一次保存是用户要求的（⌘S、另存为、全部保存），要先格式化
    private var formatsNextSave = false
    static let formattingTimeout: TimeInterval = 3

    /// 上次格式化没成功的说明（编辑器用提示条显示）
    var formattingProblem: String? {
        didSet {
            if formattingProblem != oldValue { NotificationCenter.default.post(name: .documentFormattingProblemDidChange, object: self) }
        }
    }

    /// 存到 url 时按什么语言处理：未命名文档还没有文件名，另存为也可能换了扩展名
    private func syntax(savingTo url: URL) -> SyntaxDefinition? {
        guard !syntaxIsManual, url.lastPathComponent != fileURL?.lastPathComponent else { return syntax }
        let text = textStorage.string as NSString
        let firstLine = text.substring(to: min(text.length, 256)).split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init)
        return SyntaxDefinitions.detect(fileName: url.lastPathComponent, firstLine: firstLine)
    }

    private func formatCommand(for syntax: SyntaxDefinition?) -> String? {
        guard let command = syntax.flatMap({ EditorSettings.shared.formatCommands[$0.name] }),
              !command.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return command
    }

    var canFormat: Bool { fileURL != nil && formatCommand(for: syntax) != nil }

    /// 文本 › 立即格式化
    func formatNow() {
        guard !EditorSettings.shared.isReadOnly, formatting == nil, let url = fileURL, let command = formatCommand(for: syntax) else { return NSSound.beep() }
        formattingProblem = nil
        runFormatter(command, file: url, isSaving: false) { [weak self] result in
            guard let self, let result else { return }
            switch result {
            case .success(let replacements):
                if !replacements.isEmpty {
                    self.asOneUndoStep { self.applyKeepingPosition(replacements, actionName: String(localized: "Formatting")) }
                }
            case .failure(let problem):
                self.formattingProblem = String(localized: "Couldn’t format: \(problem.reason)")
            }
        }
    }

    /// 在后台运行命令并算出要替换的部分，回到主线程交给 finish。
    /// 保存时处在 NSDocument 的保存过程中，主线程可能正等着它结束：要用 continueAsynchronousWorkOnMainThread 才回得来
    private func runFormatter(_ command: String, file: URL, isSaving: Bool, finish: @escaping (Result<[TextReplacement], FormatProblem>?) -> Void) {
        let text = (textStorage.string as NSString).copy() as! NSString as String
        let generation = textGeneration
        let shell = FormatCommand.shell(template: command, text: text, file: file, timeout: Self.formattingTimeout)
        let run = Formatting(command: shell, isSaving: isSaving, finish: finish)
        formatting = run
        let context = UncheckedSendable((document: self, run: run))
        shell.run { result in
            let replacements = FormatCommand.replacements(for: result, original: text)
            let (document, run) = context.value
            document.continueAsynchronousWorkOnMainThread {
                MainActor.assumeIsolated { document.formatterDidFinish(run, replacements, generation: generation) }
            }
        }
    }

    private func formatterDidFinish(_ run: Formatting, _ result: Result<[TextReplacement], FormatCommand.Failure>, generation: Int) {
        // 已经提前收尾的不再理会
        guard formatting === run else { return }
        formatting = nil
        let isComposing = textStorage.layoutManagers.contains { $0.firstTextView?.hasMarkedText() == true }
        if generation != textGeneration || isComposing {
            run.finish(.failure(FormatProblem(reason: String(localized: "The text changed while the command was running"))))
        } else {
            run.finish(result.mapError { FormatProblem(reason: $0.description) })
        }
    }

    /// 要关闭、退出或自动保存了：不再等格式化命令，等着它的保存马上用当前文本完成
    func flushFormatting() {
        guard let run = formatting else { return }
        formatting = nil
        run.command.cancel()
        run.finish(nil)
    }

    /// 改动不是用户在光标处做的（格式化、保存前清理）：光标、滚动位置和折叠都留在原处
    private func applyKeepingPosition(_ replacements: [TextReplacement], actionName: String) {
        let mapping = ReplacementMapping(text: (textStorage.string as NSString).copy() as! NSString, replacements: replacements)
        let restore = textStorage.layoutManagers
            .compactMap { ($0.firstTextView?.delegate as? EditorViewController)?.keepPosition(through: mapping) }
        applyReplacements(replacements.map { ($0.range, $0.string) }, actionName: actionName)
        restore.forEach { $0() }
    }

    /// 之后的输入另起一步撤销。每次保存都要调用：不打断的话，保存后在原处接着打的字会并进保存前的那一步，
    /// 文档就不算改过，关标签时不会保存，文件被别的程序改动时还会被直接换掉
    private func breakUndoCoalescing() {
        textStorage.layoutManagers.forEach { $0.firstTextView?.breakUndoCoalescing() }
    }

    /// body 里的改动合成一步撤销。命令结束时不在事件处理里，系统按事件自动分的撤销组要等下一个事件才收尾，
    /// 会和之后的输入混成一步，所以自己开组
    private func asOneUndoStep(_ body: () -> Void) {
        breakUndoCoalescing()
        func run() {
            registerSelections(currentSelections, restoredByUndo: true)
            body()
            registerSelections(currentSelections, restoredByUndo: false)
        }
        guard let undoManager, undoManager.groupingLevel == 0, undoManager.groupsByEvent else { return run() }
        undoManager.groupsByEvent = false
        undoManager.beginUndoGrouping()
        run()
        undoManager.endUndoGrouping()
        undoManager.groupsByEvent = true
    }

    private var currentSelections: [(view: EditorTextView, selections: [TextSelection])] {
        textStorage.layoutManagers.compactMap { $0.firstTextView as? EditorTextView }.map { ($0, $0.cursorSelections) }
    }

    /// 批量替换撤销或重做后，系统会选中从第一处到最后一处的全部文字，接着打字就把它们盖掉了：放回当时的光标。
    /// 撤销和重做都倒着执行，改动之前登记的在撤销时最后执行，改动之后登记的在重做时最后执行
    private func registerSelections(_ items: [(view: EditorTextView, selections: [TextSelection])], restoredByUndo: Bool) {
        guard let undoManager, !items.isEmpty else { return }
        undoManager.registerUndo(withTarget: self) { document in
            if document.undoManager?.isUndoing == restoredByUndo {
                for item in items where item.view.textStorage === document.textStorage { item.view.setCursorSelections(item.selections) }
            }
            document.registerSelections(items, restoredByUndo: restoredByUndo)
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

    @IBAction override func save(_ sender: Any?) {
        // 上一次 ⌘S 还在等格式化命令：它结束时存的就是最新文本，不用再排一次
        if formatting?.isSaving == true { return }
        flushFormatting()
        formatsNextSave = true
        super.save(sender)
    }

    @IBAction override func saveAs(_ sender: Any?) {
        flushFormatting()
        formatsNextSave = true
        super.saveAs(sender)
    }

    /// 接下来由程序发起的保存（存成草稿等）不格式化
    func skipFormattingOnNextSave() {
        formatsNextSave = false
    }

    override func autosave(withImplicitCancellability autosavingIsImplicitlyCancellable: Bool, completionHandler: @escaping (Error?) -> Void) {
        if formatting?.isSaving == true {
            // 定时的自动保存可以不做：正在进行的保存会把最新文本写出去
            if autosavingIsImplicitlyCancellable { return completionHandler(CocoaError(.userCancelled)) }
            flushFormatting()
        }
        super.autosave(withImplicitCancellability: autosavingIsImplicitlyCancellable, completionHandler: completionHandler)
    }

    /// 手动保存：先格式化，再按 .editorconfig 和设置整理，然后写盘。自动保存直接写盘，不动文本
    override func save(to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType,
                       completionHandler: @escaping (Error?) -> Void) {
        breakUndoCoalescing()
        guard saveOperation == .saveOperation || saveOperation == .saveAsOperation else {
            return performSave(to: url, ofType: typeName, for: saveOperation, completionHandler: completionHandler)
        }
        flushFormatting()
        let formats = formatsNextSave && !EditorSettings.shared.isReadOnly && EditorSettings.shared.formatsOnSave
        formatsNextSave = false
        formattingProblem = nil

        let finish: (Result<[TextReplacement], FormatProblem>?) -> Void = { [self] result in
            let restoreFormat = prepareForSaving(to: url, formatting: (try? result?.get()) ?? [])
            performSave(to: url, ofType: typeName, for: saveOperation) { [self] error in
                if error != nil {
                    restoreFormat()
                } else if case .failure(let problem)? = result {
                    formattingProblem = String(localized: "Saved without formatting: \(problem.reason)")
                }
                // 在 FlaxEditor 里改的 .editorconfig 马上生效，不等文件监视
                if error == nil, url.lastPathComponent == EditorConfigStore.fileName { EditorConfigStore.shared.checkForChanges() }
                completionHandler(error)
            }
        }
        guard formats, textStorage.length > 0, let command = formatCommand(for: syntax(savingTo: url)) else { return finish(nil) }
        runFormatter(command, file: url, isSaving: true, finish: finish)
    }

    /// 保存前对文本的全部处理，合成一步撤销。返回写盘失败时要做的还原
    private func prepareForSaving(to url: URL, formatting: [TextReplacement]) -> () -> Void {
        let config: EditorConfigProperties
        if url == fileURL {
            refreshConventions()
            config = editorConfig
        } else {
            config = EditorConfigStore.shared.resolve(url).properties
        }
        let markdown = syntax(savingTo: url)?.name == "Markdown"
        let target = EditorSettings.shared.isReadOnly ? lineEnding : config.endOfLine.map(LineEnding.init) ?? lineEnding
        if !formatting.isEmpty || target != lineEnding || !cleanupReplacements(config, isMarkdown: markdown).isEmpty {
            asOneUndoStep {
                if !formatting.isEmpty { applyKeepingPosition(formatting, actionName: String(localized: "Formatting")) }
                let cleanup = cleanupReplacements(config, isMarkdown: markdown)
                if !cleanup.isEmpty {
                    applyKeepingPosition(cleanup, actionName: String(localized: "Clean Up Before Saving"))
                }
                setLineEnding(target)
                if !formatting.isEmpty { undoManager?.setActionName(String(localized: "Formatting")) }
            }
        }
        // 编码只替新文件定，已有内容的文件不转换；选过编码、或内容表示不了时也不换
        guard fileURL == nil, undeterminedEncoding != nil, let charset = config.charset.map(FileEncoding.init), charset != fileEncoding,
              charset.canEncode(textStorage.string) else { return {} }
        let old = fileEncoding
        fileEncoding = charset
        NotificationCenter.default.post(name: .documentFormatDidChange, object: self)
        return { [self] in
            fileEncoding = old
            NotificationCenter.default.post(name: .documentFormatDidChange, object: self)
        }
    }

    private func performSave(to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType,
                             completionHandler: @escaping (Error?) -> Void) {
        breakUndoCoalescing()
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
                if saveOperation != .saveToOperation { SnapshotStore.documentDidSave(self) }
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
        paragraph.defaultTabInterval = CGFloat(indent.tabWidth) * (" " as NSString).size(withAttributes: [.font: EditorSettings.shared.font]).width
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
        guard !EditorSettings.shared.isReadOnly else { return NSSound.beep() }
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

    /// 删除行尾空白、补文末换行：.editorconfig 写了的以它为准，没写的按设置
    private func cleanupReplacements(_ config: EditorConfigProperties, isMarkdown: Bool) -> [TextReplacement] {
        let settings = EditorSettings.shared
        guard !settings.isReadOnly else { return [] }
        return SaveCleanup.replacements(in: textStorage.string as NSString,
                                        trimTrailingWhitespace: config.trimTrailingWhitespace ?? settings.trimsTrailingWhitespaceOnSave,
                                        ensureFinalNewline: config.insertFinalNewline ?? settings.ensuresFinalNewlineOnSave,
                                        preserveMarkdownHardBreaks: isMarkdown)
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
        undeterminedLineEnding = LineEnding.detect(in: string) == nil ? textGeneration : nil
        undeterminedEncoding = string.isEmpty && encoding == .utf8 ? textGeneration : nil
        emptyFileEncoding = encoding
        indentStyleCache = nil
        detectSyntax()
        refreshConventions()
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
        undeterminedLineEnding = nil
        NotificationCenter.default.post(name: .documentFormatDidChange, object: self)
    }

    /// 修改保存时使用的编码（文本不变，可撤销）
    func setFileEncoding(_ newValue: FileEncoding) {
        guard newValue != fileEncoding else { return }
        let old = fileEncoding
        undoManager?.registerUndo(withTarget: self) { $0.setFileEncoding(old) }
        undoManager?.setActionName(String(localized: "Change Encoding"))
        fileEncoding = newValue
        undeterminedEncoding = nil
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
