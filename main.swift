import AppKit
import ApplicationServices

let args = CommandLine.arguments
if args.count == 3, args[1] == "--check" {
    // Check a shortcuts file without starting the app.
    guard let text = try? String(contentsOfFile: args[2], encoding: .utf8) else { print("can't read file"); exit(2) }
    let r = parseShortcuts(text)
    r.shortcuts.forEach { print("\($0.keys.display)\t\($0.name)\t\($0.action)") }
    r.errors.forEach { print("ERROR \($0)") }
    exit(r.errors.isEmpty ? 0 : 1)
}
if args.count >= 4, args[1] == "--apply", let pid = pid_t(args[2]) {
    // Apply shapes in turn to one app's window, printing the result. Used for testing.
    guard AXIsProcessTrusted() else { print("no accessibility access"); exit(3) }
    let mover = Mover()
    for spec in args[3...] {
        guard let action = try? parseAction(spec) else { print("bad shape: \(spec)"); exit(2) }
        let ok = mover.perform(action, pid: pid)
        usleep(150_000)
        let app = AXUIElementCreateApplication(pid)
        let w = attribute(app, kAXFocusedWindowAttribute) ?? attribute(app, kAXMainWindowAttribute)
        guard let f = w.flatMap({ frame(of: $0 as! AXUIElement) }) else { print("no window to move"); exit(1) }
        print("\(ok ? "ok " : "no ") [\(spec)] -> x=\(Int(f.minX)) y=\(Int(f.minY)) w=\(Int(f.width)) h=\(Int(f.height))")
    }
    exit(0)
}

let delegate = AppDelegate()
let app = NSApplication.shared
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
