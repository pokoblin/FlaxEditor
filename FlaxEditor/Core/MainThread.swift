import Foundation

/// 在主线程执行：已在主线程就当场执行，否则排到主线程（AppKit 偶尔会在后台线程调用的回调里用）
nonisolated func performOnMain(_ body: @escaping @MainActor @Sendable () -> Void) {
    if Thread.isMainThread {
        MainActor.assumeIsolated(body)
    } else {
        DispatchQueue.main.async(execute: body)
    }
}

/// 在主线程同步执行并返回结果
nonisolated func performOnMainAndWait<T: Sendable>(_ body: @MainActor () throws -> T) rethrows -> T {
    if Thread.isMainThread {
        return try MainActor.assumeIsolated(body)
    }
    return try DispatchQueue.main.sync { try MainActor.assumeIsolated(body) }
}

/// 跨线程读取的计数器
nonisolated final class AtomicCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = 0

    var value: Int {
        lock.lock(); defer { lock.unlock() }
        return storage
    }

    func increment() {
        lock.lock(); storage += 1; lock.unlock()
    }
}

/// 把不是 Sendable 的值带过线程边界：调用方保证同一时间只在一处使用
nonisolated struct UncheckedSendable<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}
