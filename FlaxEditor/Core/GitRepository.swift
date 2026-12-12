import Foundation

/// 用 git 命令行读仓库里的内容（只读，不碰 index 锁）
nonisolated enum GitRepository {
    /// 找到的 git 可执行文件。不用 /usr/bin/git：它是 xcrun 转发器，没装命令行工具时会弹安装提示
    static let executable: URL? = {
        let candidates = [
            "/Library/Developer/CommandLineTools/usr/bin/git",
            "/Applications/Xcode.app/Contents/Developer/usr/bin/git",
            "/opt/homebrew/bin/git",
            "/usr/local/bin/git",
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }()

    /// 文件在 HEAD 里的内容；不在仓库里、未跟踪、没有 git 或出错时为 nil
    static func headContent(of fileURL: URL) -> Data? {
        let directory = fileURL.deletingLastPathComponent()
        return run(["show", "HEAD:./" + fileURL.lastPathComponent], in: directory)
    }

    /// 运行 git，成功时返回 stdout
    private static func run(_ arguments: [String], in directory: URL, timeout: TimeInterval = 3) -> Data? {
        guard let executable, FileManager.default.fileExists(atPath: directory.path) else { return nil }
        let process = Process()
        process.executableURL = executable
        process.arguments = ["-C", directory.path] + arguments
        var environment = ProcessInfo.processInfo.environment
        environment["GIT_OPTIONAL_LOCKS"] = "0"
        environment["GIT_TERMINAL_PROMPT"] = "0"
        process.environment = environment
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice

        // 输出可能比管道缓冲大，边跑边读
        let box = OutputBox()
        let reader = output.fileHandleForReading
        let finishedReading = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .utility).async {
            box.set(reader.readDataToEndOfFile())
            finishedReading.signal()
        }
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        do {
            try process.run()
        } catch {
            try? output.fileHandleForWriting.close()
            return nil
        }
        try? output.fileHandleForWriting.close()
        if exited.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            return nil
        }
        guard process.terminationStatus == 0, finishedReading.wait(timeout: .now() + 1) == .success else { return nil }
        return box.get()
    }

    private final class OutputBox: @unchecked Sendable {
        private let lock = NSLock()
        private var data = Data()
        func set(_ value: Data) { lock.lock(); data = value; lock.unlock() }
        func get() -> Data { lock.lock(); defer { lock.unlock() }; return data }
    }
}
