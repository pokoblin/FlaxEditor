// Launches an app (optionally with one file), and reports for each run:
//   window_ms  time from the launch request until the app shows its first document window
//   idle_ms    time until the app's CPU use settles (no more than 1% of a core over one second),
//              which covers file loading, layout and syntax highlighting done in the background
//   cpu_ms     CPU time the process used up to that point
//   footprint_mb  physical memory footprint once idle (the "Memory" column in Activity Monitor)
// The app is launched without being activated, with window restoration turned off, and is quit after each run.
//
// Usage: measure <App.app> <file|-> <runs> [label]
// Prints one JSON object per run, then a summary line with medians.
// MEASURE_TIMEOUT=<seconds> changes the per-run limit (default 300); MEASURE_TRACE=1 prints the CPU and memory samples.

import AppKit
import Darwin

let idleWindowMs = 1000.0
let idleCpuFraction = 0.01
let pollMs = 2.0
let timeoutMs = (Double(ProcessInfo.processInfo.environment["MEASURE_TIMEOUT"] ?? "") ?? 300) * 1000

func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e6 }

func rusage(_ pid: pid_t) -> (cpuMs: Double, footprint: UInt64)? {
    var info = rusage_info_v4()
    let ok = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
    }
    guard ok == 0 else { return nil }
    var timebase = mach_timebase_info_data_t()
    mach_timebase_info(&timebase)
    let ticks = Double(info.ri_user_time + info.ri_system_time)
    return (ticks * Double(timebase.numer) / Double(timebase.denom) / 1e6, info.ri_phys_footprint)
}

/// A normal-layer window at least 200×150 owned by pid (dialogs, panels and menus are smaller or on other layers).
func hasDocumentWindow(_ pid: pid_t) -> Bool {
    guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return false }
    return list.contains { w in
        guard (w[kCGWindowOwnerPID as String] as? pid_t) == pid,
              (w[kCGWindowLayer as String] as? Int) == 0,
              let b = w[kCGWindowBounds as String] as? [String: Double] else { return false }
        return (b["Width"] ?? 0) >= 200 && (b["Height"] ?? 0) >= 150
    }
}

struct Run: Codable { let windowMs: Double; let idleMs: Double; let cpuMs: Double; let footprintMB: Double }

func launch(app: URL, file: URL?) -> (pid_t, Double)? {
    let config = NSWorkspace.OpenConfiguration()
    config.activates = false
    config.createsNewApplicationInstance = true
    config.addsToRecentItems = false
    config.arguments = ["-ApplePersistenceIgnoreState", "YES"]
    var result: NSRunningApplication?
    var failure: Error?
    let done = DispatchSemaphore(value: 0)
    let start = now()
    let handler: (NSRunningApplication?, Error?) -> Void = { result = $0; failure = $1; done.signal() }
    if let file {
        NSWorkspace.shared.open([file], withApplicationAt: app, configuration: config, completionHandler: handler)
    } else {
        NSWorkspace.shared.openApplication(at: app, configuration: config, completionHandler: handler)
    }
    while done.wait(timeout: .now()) == .timedOut { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.001)) }
    if let failure { fputs("launch failed: \(failure)\n", stderr); return nil }
    guard let pid = result?.processIdentifier else { return nil }
    return (pid, start)
}

func quit(_ pid: pid_t) {
    guard let app = NSRunningApplication(processIdentifier: pid) else { return }
    app.terminate()
    let deadline = now() + 10_000
    while !app.isTerminated && now() < deadline { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05)) }
    if !app.isTerminated { app.forceTerminate() }
    // Give LaunchServices a moment before the next instance starts.
    Thread.sleep(forTimeInterval: 1.0)
}

func measure(app: URL, file: URL?) -> Run? {
    guard let (pid, start) = launch(app: app, file: file) else { return nil }
    defer { quit(pid) }
    var windowAt: Double?
    var samples: [(t: Double, cpu: Double, fp: Double)] = []
    var lastSample = 0.0
    while now() - start < timeoutMs {
        let t = now()
        if windowAt == nil, hasDocumentWindow(pid) { windowAt = t }
        if t - lastSample >= 50, let u = rusage(pid) {
            lastSample = t
            samples.append((t, u.cpuMs, Double(u.footprint) / 1_048_576))
            // Idle: the window is up and over the last idleWindowMs the process used at most idleCpuFraction of a core.
            let quietBudget = idleWindowMs * idleCpuFraction
            if let windowAt, let base = samples.last(where: { $0.t <= t - idleWindowMs }), base.t >= windowAt,
               u.cpuMs - base.cpu <= quietBudget {
                // Settled at the first sample after which the process did no more real work.
                let settled = samples.first { $0.t >= windowAt && u.cpuMs - $0.cpu <= quietBudget + (t - $0.t) * idleCpuFraction }!
                if ProcessInfo.processInfo.environment["MEASURE_TRACE"] != nil {
                    for s in samples { fputs(String(format: "  t=%7.0f cpu=%7.1f footprint=%6.1f\n", s.t - start, s.cpu, s.fp), stderr) }
                    fputs(String(format: "  window=%.0f\n", windowAt - start), stderr)
                }
                return Run(windowMs: windowAt - start, idleMs: settled.t - start, cpuMs: settled.cpu,
                           footprintMB: Double(u.footprint) / 1_048_576)
            }
        }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: pollMs / 1000))
    }
    fputs("timed out after \(Int(timeoutMs / 1000)) s\n", stderr)
    return nil
}

func median(_ xs: [Double]) -> Double {
    let s = xs.sorted()
    return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
}

let args = CommandLine.arguments
guard args.count >= 4, let runs = Int(args[3]) else {
    fputs("usage: measure <App.app> <file|-> <runs> [label]\n", stderr)
    exit(2)
}
let app = URL(fileURLWithPath: args[1])
let file = args[2] == "-" ? nil : URL(fileURLWithPath: args[2])
let label = args.count > 4 ? args[4] : app.deletingPathExtension().lastPathComponent

_ = NSApplication.shared  // a connection to the window server for CGWindowList
let encoder = JSONEncoder()
encoder.keyEncodingStrategy = .convertToSnakeCase
var results: [Run] = []
for i in 1...runs {
    guard let r = measure(app: app, file: file) else { continue }
    results.append(r)
    let line = String(data: try! encoder.encode(r), encoding: .utf8)!
    print("\(label) run \(i): \(line)")
    fflush(stdout)
}
guard !results.isEmpty else { exit(1) }
let summary: [String: Any] = [
    "label": label, "file": file?.lastPathComponent ?? "-", "runs": results.count,
    "window_ms": median(results.map(\.windowMs)).rounded(),
    "idle_ms": median(results.map(\.idleMs)).rounded(),
    "cpu_ms": median(results.map(\.cpuMs)).rounded(),
    "footprint_mb": (median(results.map(\.footprintMB)) * 10).rounded() / 10,
]
let data = try! JSONSerialization.data(withJSONObject: summary, options: [.sortedKeys])
print("SUMMARY " + String(data: data, encoding: .utf8)!)
