import Foundation
import EditorCore

/// 用 git 命令行读仓库里的内容（只读，不碰 index 锁）
nonisolated enum GitRepository {
    /// 找到的 git 可执行文件。不用 /usr/bin/git：它是 xcrun 转发器，没装命令行工具时会弹安装提示
    static let executable: URL? = {
        let candidates = [
            "/Library/Developer/CommandLineTools/usr/bin/git",
            "/Applications/Xcode.app/Contents/Developer/usr/bin/git",
            "/opt/homebrew/bin/git",
            "/usr/local/bin/git",
            "/opt/local/bin/git",                              // MacPorts
            "/run/current-system/sw/bin/git",                  // nix-darwin
            NSHomeDirectory() + "/.nix-profile/bin/git",       // Nix
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }()

    /// 文件在 HEAD 里的内容；不在仓库里、未跟踪、没有 git 或出错时为 nil
    static func headContent(of fileURL: URL) -> Data? {
        let directory = fileURL.deletingLastPathComponent()
        return run(["show", "HEAD:./" + fileURL.lastPathComponent], in: directory)
    }

    /// 文件所在仓库当前的分支名；分离 HEAD 时为提交的短哈希，不在仓库里为 nil
    static func branch(containing fileURL: URL) -> String? {
        let directory = fileURL.hasDirectoryPath ? fileURL : fileURL.deletingLastPathComponent()
        guard let data = run(["rev-parse", "--abbrev-ref", "HEAD"], in: directory),
              var name = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty
        else { return nil }
        if name == "HEAD", let short = run(["rev-parse", "--short", "HEAD"], in: directory).flatMap({ String(data: $0, encoding: .utf8) }) {
            name = short.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return name
    }

    /// 目录所在仓库的工作区状态：仓库根和其中改过、新加的文件（相对仓库根的路径）
    static func status(of directory: URL) -> (root: URL, files: [String: GitFileStatus])? {
        guard let rootData = run(["rev-parse", "--show-toplevel"], in: directory),
              let rootPath = String(data: rootData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !rootPath.isEmpty,
              let data = run(["status", "--porcelain=v1", "-z"], in: directory, timeout: 10),
              let output = String(data: data, encoding: .utf8)
        else { return nil }
        return (URL(fileURLWithPath: rootPath, isDirectory: true), GitStatusParser.parse(output))
    }

    /// 运行 git，成功时返回 stdout
    /// 目录（及子目录）里 git 认为该列出的文件：已跟踪的和未被 .gitignore 排除的新文件，路径相对 directory。
    /// 不在仓库里或没有 git 时为 nil
    static func listFiles(in directory: URL) -> [String]? {
        guard let data = run(["ls-files", "--cached", "--others", "--exclude-standard", "-z"], in: directory, timeout: 10) else { return nil }
        var seen = Set<String>()
        return data.split(separator: 0).compactMap { String(data: Data($0), encoding: .utf8) }
            .filter { seen.insert($0).inserted }
    }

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
