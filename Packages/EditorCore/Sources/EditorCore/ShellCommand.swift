import Foundation

/// 把文本通过 stdin 交给一条 shell 命令，取 stdout。用于「Shell 过滤」。
///
/// - 用 `/bin/zsh -lc` 执行（登录 shell，能拿到 Homebrew 等 PATH）；
/// - 命令在自己的进程组里运行，超时或取消时结束整个进程组（包括后台进程）；
/// - 退出码非 0 或 stderr 有内容都算失败（不替换文本）；failsOnStandardError 为 false 时只看退出码。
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
    /// 额外的环境变量
    public let environment: [String: String]
    /// 退出码为 0 但 stderr 有内容时算失败
    public let failsOnStandardError: Bool

    private let lock = NSLock()
    private var finished = false
    private var stopReason: Failure?
    /// 子进程 pid（同时是它自己进程组的 id）；0 表示还没启动
    private var pid: pid_t = 0
    private var channels: [DispatchIO] = []

    /// 命令退出后再等输出管道关闭的时间：后台进程（如 `sleep 300 &`）可能一直占着管道
    static let drainGracePeriod: TimeInterval = 0.5

    public init(command: String, input: String, directory: URL? = nil, shell: String = "/bin/zsh", timeout: TimeInterval = 10,
                environment: [String: String] = [:], failsOnStandardError: Bool = true) {
        self.command = command
        self.input = input
        self.directory = directory
        self.shell = shell
        self.timeout = timeout
        self.environment = environment
        self.failsOnStandardError = failsOnStandardError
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
        locked { pendingCompletion = completion }
        var stdinFDs: [Int32] = [-1, -1], stdoutFDs: [Int32] = [-1, -1], stderrFDs: [Int32] = [-1, -1]
        guard pipe(&stdinFDs) == 0 else { return finish(.failure(.launch(String(cString: strerror(errno)))), completion) }
        guard pipe(&stdoutFDs) == 0 else {
            stdinFDs.forEach { close($0) }
            return finish(.failure(.launch(String(cString: strerror(errno)))), completion)
        }
        guard pipe(&stderrFDs) == 0 else {
            (stdinFDs + stdoutFDs).forEach { close($0) }
            return finish(.failure(.launch(String(cString: strerror(errno)))), completion)
        }

        var environment = ProcessInfo.processInfo.environment.merging(self.environment) { $1 }
        if environment["LANG"] == nil { environment["LANG"] = "en_US.UTF-8" }
        let spawned = Self.spawn(
            arguments: [shell, "-lc", command],
            environment: environment.map { "\($0.key)=\($0.value)" },
            directory: directory?.path,
            stdin: stdinFDs[0], stdout: stdoutFDs[1], stderr: stderrFDs[1]
        )
        // 子进程那一端在父进程里用不到了
        close(stdinFDs[0]); close(stdoutFDs[1]); close(stderrFDs[1])
        let childPID: pid_t
        switch spawned {
        case let .failure(message):
            close(stdinFDs[1]); close(stdoutFDs[0]); close(stderrFDs[0])
            return finish(.failure(.launch(message)), completion)
        case let .success(value):
            childPID = value
        }

        let queue = DispatchQueue.global(qos: .userInitiated)
        let group = DispatchGroup()
        let state = RunState()

        func makeChannel(_ fd: Int32) -> DispatchIO {
            DispatchIO(type: .stream, fileDescriptor: fd, queue: queue) { _ in close(fd) }
        }
        let outChannel = makeChannel(stdoutFDs[0])
        let errChannel = makeChannel(stderrFDs[0])
        let inChannel = makeChannel(stdinFDs[1])
        let alreadyStopped: Bool = locked {
            pid = childPID
            channels = [outChannel, errChannel, inChannel]
            return stopReason != nil
        }

        // 读输出：每个通道的回调在各自的串行队列上，结束（EOF / 出错 / 被停止）时离开 group
        func read(_ channel: DispatchIO, into append: @escaping (DispatchData) -> Void) {
            group.enter()
            let serial = DispatchQueue(label: "ShellCommand.read", target: queue)
            channel.read(offset: 0, length: Int.max, queue: serial) { done, data, _ in
                if let data, !data.isEmpty { append(data) }
                if done {
                    channel.close()
                    group.leave()
                }
            }
        }
        read(outChannel) { state.output.append($0) }
        read(errChannel) { state.errors.append($0) }

        // 写 stdin；命令可能不读 stdin 就退出，写入时忽略 SIGPIPE 造成的错误
        let inputData = Data(input.utf8)
        if inputData.isEmpty {
            inChannel.close()
        } else {
            let bytes = inputData.withUnsafeBytes { DispatchData(bytes: $0) }
            inChannel.write(offset: 0, data: bytes, queue: queue) { done, _, _ in
                if done { inChannel.close() }
            }
        }

        // 等子进程退出；之后输出管道若迟迟不关（后台进程占着），结束整个进程组并停止读取
        group.enter()
        Thread.detachNewThread { [weak self] in
            var raw: Int32 = 0
            while waitpid(childPID, &raw, 0) == -1, errno == EINTR {}
            state.status = Self.exitStatus(raw)
            group.leave()
            queue.asyncAfter(deadline: .now() + Self.drainGracePeriod) {
                self?.forceCloseAfterExit()
            }
        }

        queue.asyncAfter(deadline: .now() + timeout) { [weak self] in
            guard let self else { return }
            self.stop(reason: .timedOut(self.timeout), completion)
        }
        if alreadyStopped {
            killGroupAndCloseChannels()
        }

        group.notify(queue: queue) { [weak self] in
            guard let self else { return }
            if let reason = self.locked({ self.stopReason }) {
                return self.finish(.failure(reason), completion)
            }
            let errorText = String(decoding: Data(state.errors), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            if state.status != 0 { return self.finish(.failure(.exit(status: state.status, stderr: errorText)), completion) }
            if self.failsOnStandardError, !errorText.isEmpty { return self.finish(.failure(.stderr(errorText)), completion) }
            guard let text = String(data: Data(state.output), encoding: .utf8) else {
                return self.finish(.failure(.invalidOutput), completion)
            }
            self.finish(.success(text), completion)
        }
    }

    private var pendingCompletion: ((Result<String, Failure>) -> Void)?

    /// 一次运行里各线程写入的结果；每个字段只由一处写入，group.notify 之后才读取
    private final class RunState: @unchecked Sendable {
        var output = DispatchData.empty
        var errors = DispatchData.empty
        var status: Int32 = 0
    }

    /// 取消正在执行的命令
    public func cancel() {
        stop(reason: .cancelled, locked { pendingCompletion })
    }

    /// 超时 / 取消：结束整个进程组（包括后台进程），不再等管道 EOF，直接回调失败
    private func stop(reason: Failure, _ completion: ((Result<String, Failure>) -> Void)?) {
        let shouldStop: Bool = locked {
            guard !finished, stopReason == nil else { return false }
            stopReason = reason
            return true
        }
        guard shouldStop else { return }
        killGroupAndCloseChannels()
        if let completion { finish(.failure(reason), completion) }
    }

    /// 命令已退出但输出管道还被后台进程占着：结束进程组，停止读取，用已读到的输出收尾
    private func forceCloseAfterExit() {
        guard !locked({ finished }) else { return }
        killGroupAndCloseChannels()
    }

    private func killGroupAndCloseChannels() {
        let (group, open): (pid_t, [DispatchIO]) = locked { (pid, channels) }
        if group > 0 { kill(-group, SIGKILL) }
        open.forEach { $0.close(flags: .stop) }
    }

    private static func exitStatus(_ raw: Int32) -> Int32 {
        let signal = raw & 0x7f
        // 与 Process.terminationStatus 一致：正常退出取退出码，被信号结束取信号编号
        return signal == 0 ? (raw >> 8) & 0xff : signal
    }

    private enum SpawnResult { case success(pid_t), failure(String) }

    /// posix_spawn 启动，子进程放进自己的进程组，超时时能连同后台进程一起结束
    private static func spawn(arguments: [String], environment: [String], directory: String?,
                              stdin: Int32, stdout: Int32, stderr: Int32) -> SpawnResult {
        var actions: posix_spawn_file_actions_t?
        var attributes: posix_spawnattr_t?
        posix_spawn_file_actions_init(&actions)
        posix_spawnattr_init(&attributes)
        defer {
            posix_spawn_file_actions_destroy(&actions)
            posix_spawnattr_destroy(&attributes)
        }
        posix_spawn_file_actions_adddup2(&actions, stdin, 0)
        posix_spawn_file_actions_adddup2(&actions, stdout, 1)
        posix_spawn_file_actions_adddup2(&actions, stderr, 2)
        if let directory { posix_spawn_file_actions_addchdir_np(&actions, directory) }

        // 新进程组；其余描述符一律不继承；信号处置恢复默认（父进程忽略了 SIGPIPE）
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK))
        posix_spawnattr_setpgroup(&attributes, 0)
        var all = sigset_t(), none = sigset_t()
        sigfillset(&all)
        sigemptyset(&none)
        posix_spawnattr_setsigdefault(&attributes, &all)
        posix_spawnattr_setsigmask(&attributes, &none)

        let argv = arguments.map { strdup($0) } + [nil]
        let envp = environment.map { strdup($0) } + [nil]
        defer {
            argv.forEach { free($0) }
            envp.forEach { free($0) }
        }
        var pid: pid_t = 0
        let code = posix_spawn(&pid, arguments[0], &actions, &attributes, argv, envp)
        guard code == 0 else { return .failure(String(cString: strerror(code))) }
        return .success(pid)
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
