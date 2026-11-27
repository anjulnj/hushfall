// main.swift: the entry point. With no arguments it starts the app (see SelfTest.swift and UITest.swift for the test modes).
import AppKit

let args = CommandLine.arguments
func value(after flag: String) -> String? {
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    return args[i + 1]
}

if args.contains("--selftest") { exit(SelfTest.run()) }
if let folder = value(after: "--render") {
    _ = NSApplication.shared
    do { try SelfTest.render(to: URL(fileURLWithPath: folder)); exit(0) }
    catch { print("render failed: \(error)"); exit(1) }
}

let application = NSApplication.shared
let delegate: AppDelegate
if let seconds = value(after: "--bench").flatMap(Double.init) {
    var s = Settings()                      // a fresh set, so your own choices are neither used nor changed
    s.theme = value(after: "--theme") ?? "snow"
    s.visitors = false
    s.followDay = false
    s.placement = value(after: "--placement") ?? "behind"
    delegate = AppDelegate(settings: s, saves: false)
    Bench.schedule(seconds: seconds, app: delegate, shot: args.contains("--then-pause") ? "pause" : nil)
} else if let folder = value(after: "--uitest") {
    delegate = AppDelegate(settings: Settings(), saves: false)
    UITest.schedule(app: delegate, folder: URL(fileURLWithPath: folder))
} else {
    // Only one Hushfall at a time: two would draw everything twice and fight over the shortcuts.
    let running = NSRunningApplication.runningApplications(withBundleIdentifier: "app.hushfall")
    if running.contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
        DistributedNotificationCenter.default().postNotificationName(AppDelegate.showRequest, object: nil, userInfo: nil, deliverImmediately: true)
        exit(0)
    }
    delegate = AppDelegate()
}
application.delegate = delegate
application.run()
