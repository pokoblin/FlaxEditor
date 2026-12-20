import XCTest
@testable import EditorCore

final class ShellCommandTests: XCTestCase {
    private func run(_ command: String, input: String = "", timeout: TimeInterval = 10, cancelAfter: TimeInterval? = nil) -> Result<String, ShellCommand.Failure> {
        let shell = ShellCommand(command: command, input: input, directory: URL(fileURLWithPath: NSTemporaryDirectory()), timeout: timeout)
        let done = expectation(description: command)
        var result: Result<String, ShellCommand.Failure>?
        shell.run { result = $0; done.fulfill() }
        if let cancelAfter {
            DispatchQueue.global().asyncAfter(deadline: .now() + cancelAfter) { shell.cancel() }
        }
        wait(for: [done], timeout: 15)
        return result!
    }

    func testFiltersStdin() {
        XCTAssertEqual(try run("sort -u", input: "b\na\nb\n").get(), "a\nb\n")
        XCTAssertEqual(try run("awk '{print $2}'", input: "x 1\ny 2\n").get(), "1\n2\n")
        XCTAssertEqual(try run("tr a-z A-Z", input: "中文 abc\n").get(), "中文 ABC\n")
    }

    func testWorkingDirectory() {
        let output = try? run("pwd -P").get()
        XCTAssertEqual(output?.trimmingCharacters(in: .newlines),
                       realpath(NSTemporaryDirectory(), nil).map { String(cString: $0) })
    }

    func testNonZeroExit() {
        XCTAssertEqual(run("echo oops >&2; exit 3"), .failure(.exit(status: 3, stderr: "oops")))
    }

    func testStderrCountsAsFailure() {
        XCTAssertEqual(run("cat; echo warn >&2", input: "a\n"), .failure(.stderr("warn")))
    }

    func testTimeout() {
        let start = Date()
        XCTAssertEqual(run("sleep 5 | cat", timeout: 0.5), .failure(.timedOut(0.5)))
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
    }

    func testTimeoutWithBackgroundProcessHoldingPipes() {
        // 后台进程占着输出管道，shell 卡在 wait 上；超时要结束整个进程组并立刻返回
        let start = Date()
        XCTAssertEqual(run("sleep 300 & echo hi; wait", timeout: 0.5), .failure(.timedOut(0.5)))
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
    }

    func testExitWithBackgroundProcessDoesNotHang() {
        // shell 已退出，但后台进程还开着 stdout：限时等待后用已读到的输出收尾
        let start = Date()
        XCTAssertEqual(try run("sleep 300 & echo hi", timeout: 10).get(), "hi\n")
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
    }

    func testCancel() {
        XCTAssertEqual(run("sleep 5", cancelAfter: 0.3), .failure(.cancelled))
    }

    func testCancelWithBackgroundProcess() {
        let start = Date()
        XCTAssertEqual(run("sleep 300 & sleep 300 | cat", cancelAfter: 0.3), .failure(.cancelled))
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
    }

    func testCommandIgnoringLargeInput() {
        // 命令不读 stdin 就退出时不能卡住或崩溃
        XCTAssertEqual(try run("echo hi", input: String(repeating: "x", count: 1_000_000)).get(), "hi\n")
    }

    func testTextConventions() {
        XCTAssertEqual(ShellCommand.input(for: "a\nb"), "a\nb\n")
        XCTAssertEqual(ShellCommand.input(for: "a\n"), "a\n")
        XCTAssertEqual(ShellCommand.replacement(for: "b\na\n", original: "a\nb"), "b\na")
        XCTAssertEqual(ShellCommand.replacement(for: "b\r\na\n", original: "a\nb\n"), "b\na\n")
    }
}
