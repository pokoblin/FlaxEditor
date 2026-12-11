import CoreServices
import Foundation

/// FSEvents 目录监听。回调在主线程，参数为发生变化的目录路径（无尾部 /）和是否需要整体重扫。
final class FileWatcher {
    nonisolated(unsafe) private var stream: FSEventStreamRef?
    private let handler: (_ directories: [String], _ needsRescan: Bool) -> Void

    init(path: String, latency: TimeInterval = 0.3,
         handler: @escaping (_ directories: [String], _ needsRescan: Bool) -> Void) {
        self.handler = handler

        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil, release: nil, copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
            guard let info else { return }
            let watcher = Unmanaged<FileWatcher>.fromOpaque(info).takeUnretainedValue()
            let list = unsafeBitCast(paths, to: NSArray.self) as? [String] ?? []
            var rescan = false
            let rescanFlags = FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged)
            for i in 0..<count where flags[i] & rescanFlags != 0 { rescan = true }
            let directories = list.map { $0.count > 1 && $0.hasSuffix("/") ? String($0.dropLast()) : $0 }
            watcher.handler(directories, rescan)
        }
        stream = FSEventStreamCreate(
            nil, callback, &context, [path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagWatchRoot)
        )
        if let stream {
            FSEventStreamSetDispatchQueue(stream, .main)
            FSEventStreamStart(stream)
        }
    }

    nonisolated func stop() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }

    deinit { stop() }
}
