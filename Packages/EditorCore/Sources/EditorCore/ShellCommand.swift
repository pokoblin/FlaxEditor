import Foundation

/// 把文本通过 stdin 交给一条 shell 命令，取 stdout。用于「Shell 过滤」。
///
/// - 用 `/bin/zsh -lc` 执行（登录 shell，能拿到 Homebrew 等 PATH）；
/// - 超时或取消时先结束子进程，再结束 shell；
/// - 退出码非 0 或 stderr 有内容都算失败（不替换文本）。
public final class ShellCommand: @unchecked Sendable {
    public enum Failure: Error, Equatable, CustomStringConvertible {
        case launch(String)
        case timedOut(TimeInterval)
        case cancelled
        case exit(status: Int32, stderr: String)
        case stderr(String)
        case invalidOutput

        public var description: String {
            switch self {
            case let .launch(message): return L("Couldn’t start: %@", message)
            case let .timedOut(seconds): return L("Didn’t finish within %lld seconds and was stopped", Int(seconds))
            case .cancelled: return L("Cancelled")
            case let .exit(status, stderr): return stderr.isEmpty ? L("Exit code %d", status) : L("Exit code %d: %@", status, stderr)
            case let .stderr(message): return message
            case .invalidOutput: return L("The output isn’t valid UTF-8 text")
            }
        }
    }

    public let command: String
    public let input: String
    public let directory: URL?
    public let shell: String
    public let timeout: TimeInterval

    private let process = Process()
    private let lock = NSLock()
    private var finished = false
    private var stopReason: Failure?

    public init(command: String, input: String, directory: URL? = nil, shell: String = "/bin/zsh", timeout: TimeInterval = 10) {
        self.command = command
        self.input = input
        self.directory = directory
        self.shell = shell
        self.timeout = timeout
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    /// 写 stdin 时命令可能已经退出，忽略 SIGPIPE，否则整个进程会被信号结束
    private static let ignoreSIGPIPE: Void = { signal(SIGPIPE, SIG_IGN) }()

    /// 在后台执行；completion 在任意线程回调，且只回调一次
    public func run(completion: @escaping (Result<String, Failure>) -> Void) {
        Self.ignoreSIGPIPE
        let stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
        process.executableURL = URL(fileURLWithPath: shell)
        process.arguments = ["-lc", command]
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr
        if let directory { process.currentDirectoryURL = directory }
        var environment = ProcessInfo.processInfo.environment
        if environment["LANG"] == nil { environment["LANG"] = "en_US.UTF-8" }
        process.environment = environment

        let group = DispatchGroup()
        var output = Data(), errors = Data()
        group.enter()
        group.enter()
        group.enter()
        process.terminationHandler = { _ in group.leave() }
        do {
            try process.run()
        } catch {
            finish(.failure(.launch(error.localizedDescription)), completion)
            return
        }

        let queue = DispatchQueue.global(qos: .userInitiated)
        queue.async {
            output = stdout.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        queue.async {
            errors = stderr.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        queue.async { [input] in
            // 命令可能不读 stdin 就退出，写入时忽略 SIGPIPE 造成的错误
            let handle = stdin.fileHandleForWriting
            try? handle.write(contentsOf: Data(input.utf8))
            try? handle.close()
        }
        queue.asyncAfter(deadline: .now() + timeout) { [weak self] in
            guard let self else { return }
            self.stop(reason: .timedOut(self.timeout))
        }

        group.notify(queue: queue) { [weak self] in
            guard let self else { return }
            if let reason = self.locked({ self.stopReason }) {
                return self.finish(.failure(reason), completion)
            }
            let errorText = String(decoding: errors, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            let status = self.process.terminationStatus
            if status != 0 { return self.finish(.failure(.exit(status: status, stderr: errorText)), completion) }
            if !errorText.isEmpty { return self.finish(.failure(.stderr(errorText)), completion) }
            guard let text = String(data: output, encoding: .utf8) else {
                return self.finish(.failure(.invalidOutput), completion)
            }
            self.finish(.success(text), completion)
        }
    }

    /// 取消正在执行的命令
    public func cancel() {
        stop(reason: .cancelled)
    }

    private func stop(reason: Failure) {
        let shouldStop: Bool = locked {
            guard !finished, stopReason == nil else { return false }
            stopReason = reason
            return true
        }
        guard shouldStop, process.isRunning else { return }
        // 先结束 shell 的子进程（管道里的各个命令），否则它们会一直占着输出管道
        let pid = process.processIdentifier
        let killer = Process()
        killer.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        killer.arguments = ["-TERM", "-P", String(pid)]
        try? killer.run()
        killer.waitUntilExit()
        process.terminate()
    }

    private func finish(_ result: Result<String, Failure>, _ completion: (Result<String, Failure>) -> Void) {
        let first: Bool = locked {
            guard !finished else { return false }
            finished = true
            return true
        }
        if first { completion(result) }
    }

    // MARK: 文本约定

    /// 送进命令的文本：末尾补一个换行，大多数行工具需要它
    public static func input(for text: String) -> String {
        text.isEmpty || text.hasSuffix("\n") ? text : text + "\n"
    }

    /// 命令输出转成替换文本：统一为 LF；原文末尾没有换行时去掉输出末尾的一个换行
    public static func replacement(for output: String, original: String) -> String {
        var result = output.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        if !original.hasSuffix("\n"), result.hasSuffix("\n") { result.removeLast() }
        return result
    }
}
