import AppIntents
import AppKit
import EditorCore

// 系统「快捷指令」里的动作。类型名、参数名和 FileEntity 的 id 会存进用户的快捷指令，不能改

/// 磁盘上的一个文本文件（按路径引用，这样「追加」改的是原文件，不是快捷指令复制的一份）
nonisolated struct FileEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "File"
    static let defaultQuery = FileEntityQuery()

    /// 文件路径
    let id: String

    var url: URL { URL(fileURLWithPath: id) }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(url.lastPathComponent)", subtitle: "\((url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)")
    }

    /// 文件存在且不是文件夹；接受 ~/ 开头的路径
    init?(path: String) {
        let path = (path as NSString).expandingTildeInPath
        var isDirectory: ObjCBool = false
        guard path.hasPrefix("/"), FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), !isDirectory.boolValue else { return nil }
        id = URL(fileURLWithPath: path).standardizedFileURL.path
    }
}

/// 可选的文件：打开着的和最近打开的，也可以直接输入路径
nonisolated struct FileEntityQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [FileEntity] {
        identifiers.compactMap(FileEntity.init(path:))
    }

    func entities(matching string: String) async throws -> [FileEntity] {
        if let file = FileEntity(path: string.trimmingCharacters(in: .whitespacesAndNewlines)) { return [file] }
        return try await suggestedEntities().filter { $0.id.localizedCaseInsensitiveContains(string) }
    }

    func suggestedEntities() async throws -> [FileEntity] {
        let paths = await MainActor.run {
            let controller = NSDocumentController.shared
            return (controller.documents.compactMap(\.fileURL) + controller.recentDocumentURLs).map(\.path)
        }
        var seen: Set<String> = []
        return paths.compactMap(FileEntity.init(path:)).filter { seen.insert($0.id).inserted }
    }
}

nonisolated enum ShortcutError: Error, CustomLocalizedStringResourceConvertible {
    case noDocument, readOnly, cannotOpen(String), cannotEncode(String), cannotSave(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noDocument: return "No document is open."
        case .readOnly: return "Read-Only is on in FlaxEditor. Turn it off to change files."
        case .cannotOpen(let name): return "“\(name)” couldn’t be opened."
        case .cannotEncode(let name): return "The encoding of “\(name)” can’t represent this text."
        case .cannotSave(let name): return "“\(name)” couldn’t be saved."
        }
    }
}

struct OpenFileIntent: AppIntent {
    static let title: LocalizedStringResource = "Open File"
    static let description = IntentDescription("Opens a text file in FlaxEditor.")
    static let openAppWhenRun = true

    @Parameter(title: "File") var file: FileEntity
    @Parameter(title: "Line", inclusiveRange: (1, 100_000_000)) var line: Int?

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$file)") { \.$line }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let document = try await ShortcutDocuments.open(file.url, display: true)
        if let line { document.reveal(GoToLine.location(line: line, column: nil, in: document.textStorage.string as NSString)) }
        return .result()
    }
}

struct NewDocumentIntent: AppIntent {
    static let title: LocalizedStringResource = "New Document"
    static let description = IntentDescription("Creates an untitled document with the text you provide.")
    static let openAppWhenRun = true

    @Parameter(title: "Text", inputOptions: String.IntentInputOptions(multiline: true)) var text: String?

    static var parameterSummary: some ParameterSummary {
        Summary("New document with \(\.$text)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let controller = NSDocumentController.shared
        guard let type = controller.defaultType, let document = try controller.makeUntitledDocument(ofType: type) as? Document else {
            throw ShortcutError.noDocument
        }
        controller.addDocument(document)
        if let text, !text.isEmpty { document.restoreUnsavedText(text.normalizingLineEndings()) }
        document.makeWindowControllers()
        document.showWindows()
        return .result()
    }
}

struct AppendTextIntent: AppIntent {
    static let title: LocalizedStringResource = "Append Text to File"
    static let description = IntentDescription("Adds text on a new line at the end of a file and saves it.")

    @Parameter(title: "Text", inputOptions: String.IntentInputOptions(multiline: true)) var text: String
    @Parameter(title: "File") var file: FileEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Append \(\.$text) to \(\.$file)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard !EditorSettings.shared.isReadOnly else { throw ShortcutError.readOnly }
        guard !text.isEmpty else { return .result() }
        let wasOpen = NSDocumentController.shared.document(for: file.url) != nil
        let document = try await ShortcutDocuments.open(file.url, display: false)
        defer { if !wasOpen { document.close() } }
        try await document.append(text.normalizingLineEndings())
        return .result()
    }
}

struct GetTextIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Text"
    static let description = IntentDescription("Returns the text of a file, or of the front document when no file is chosen.")

    @Parameter(title: "File") var file: FileEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Get text of \(\.$file)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard let file else {
            guard let document = ShortcutDocuments.front else { throw ShortcutError.noDocument }
            return .result(value: document.textStorage.string)
        }
        if let document = NSDocumentController.shared.document(for: file.url) as? Document {
            return .result(value: document.textStorage.string)
        }
        guard let data = try? Data(contentsOf: file.url) else { throw ShortcutError.cannotOpen(file.url.lastPathComponent) }
        return .result(value: FileEncoding.detect(data, prefersGB18030: EditorSettings.shared.prefersGB18030).0.normalizingLineEndings())
    }
}

/// 不用设置就能在「快捷指令」、聚焦和 Siri 里用的动作
nonisolated struct FlaxShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NewDocumentIntent(), phrases: ["New document in \(.applicationName)"],
                    shortTitle: "New Document", systemImageName: "square.and.pencil")
        AppShortcut(intent: OpenFileIntent(), phrases: ["Open a file in \(.applicationName)"],
                    shortTitle: "Open File", systemImageName: "doc.text")
        AppShortcut(intent: AppendTextIntent(), phrases: ["Append text with \(.applicationName)"],
                    shortTitle: "Append Text to File", systemImageName: "text.append")
        AppShortcut(intent: GetTextIntent(), phrases: ["Get text from \(.applicationName)"],
                    shortTitle: "Get Text", systemImageName: "doc.plaintext")
    }
}

private enum ShortcutDocuments {
    /// 最前面的窗口里的文档
    static var front: Document? {
        for window in NSApp.orderedWindows {
            if let document = window.windowController?.document as? Document { return document }
            if let project = window.windowController as? ProjectWindowController { return project.currentDocument }
        }
        return nil
    }

    static func open(_ url: URL, display: Bool) async throws -> Document {
        let opened: Document? = await withCheckedContinuation { continuation in
            NSDocumentController.shared.openDocument(withContentsOf: url, display: display) { document, _, _ in
                continuation.resume(returning: document as? Document)
            }
        }
        guard let opened else { throw ShortcutError.cannotOpen(url.lastPathComponent) }
        return opened
    }
}

extension Document {
    /// 在末尾另起一行加上 text 并存盘（可以撤销）
    fileprivate func append(_ text: String) async throws {
        let name = fileURL?.lastPathComponent ?? displayName ?? ""
        guard let url = fileURL, let type = fileType else { throw ShortcutError.cannotSave(name) }
        guard fileEncoding.canEncode(text.converting(to: lineEnding)) else { throw ShortcutError.cannotEncode(name) }
        let current = textStorage.string as NSString
        let separator = current.length == 0 || current.hasSuffix("\n") ? "" : "\n"
        applyReplacements([(NSRange(location: current.length, length: 0), separator + text)], actionName: String(localized: "Append Text"))
        let saved: Bool = await withCheckedContinuation { continuation in
            save(to: url, ofType: type, for: .autosaveInPlaceOperation) { continuation.resume(returning: $0 == nil) }
        }
        guard saved else { throw ShortcutError.cannotSave(name) }
    }
}
