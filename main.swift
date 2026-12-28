import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ServiceManagement

// MARK: - Shortcuts file

enum Action: Equatable {
    case place(x: Double, y: Double, w: Double, h: Double)
    case center
    case restore
}

struct Shortcut {
    let keyCode: UInt32
    let modifiers: UInt32
    let display: String
    let name: String
    let action: Action
}

struct ParseError: Error { let message: String }

let keyCodes: [String: (Int, String)] = {
    var k: [String: (Int, String)] = [
        "left": (kVK_LeftArrow, "←"), "right": (kVK_RightArrow, "→"),
        "up": (kVK_UpArrow, "↑"), "down": (kVK_DownArrow, "↓"),
        "return": (kVK_Return, "↩"), "delete": (kVK_Delete, "⌫"),
        "space": (kVK_Space, "Space"), "tab": (kVK_Tab, "⇥"),
        "minus": (kVK_ANSI_Minus, "-"), "equals": (kVK_ANSI_Equal, "="),
    ]
    let ansi: [(String, Int)] = [
        ("a", kVK_ANSI_A), ("b", kVK_ANSI_B), ("c", kVK_ANSI_C), ("d", kVK_ANSI_D), ("e", kVK_ANSI_E),
        ("f", kVK_ANSI_F), ("g", kVK_ANSI_G), ("h", kVK_ANSI_H), ("i", kVK_ANSI_I), ("j", kVK_ANSI_J),
        ("k", kVK_ANSI_K), ("l", kVK_ANSI_L), ("m", kVK_ANSI_M), ("n", kVK_ANSI_N), ("o", kVK_ANSI_O),
        ("p", kVK_ANSI_P), ("q", kVK_ANSI_Q), ("r", kVK_ANSI_R), ("s", kVK_ANSI_S), ("t", kVK_ANSI_T),
        ("u", kVK_ANSI_U), ("v", kVK_ANSI_V), ("w", kVK_ANSI_W), ("x", kVK_ANSI_X), ("y", kVK_ANSI_Y),
        ("z", kVK_ANSI_Z), ("0", kVK_ANSI_0), ("1", kVK_ANSI_1), ("2", kVK_ANSI_2), ("3", kVK_ANSI_3),
        ("4", kVK_ANSI_4), ("5", kVK_ANSI_5), ("6", kVK_ANSI_6), ("7", kVK_ANSI_7), ("8", kVK_ANSI_8),
        ("9", kVK_ANSI_9),
    ]
    for (name, code) in ansi { k[name] = (code, name.uppercased()) }
    return k
}()

func parseAmount(_ s: String) throws -> Double {
    var value: Double?
    if s.hasSuffix("%") {
        value = Double(s.dropLast()).map { $0 / 100 }
    } else if s.contains("/") {
        let p = s.split(separator: "/", omittingEmptySubsequences: false).map { Double($0) }
        if p.count == 2, let a = p[0], let b = p[1], b != 0 { value = a / b }
    } else {
        value = Double(s)
    }
    guard let v = value, v.isFinite, v >= 0, v <= 1 else {
        throw ParseError(message: "“\(s)” should be a fraction like 1/3 or a percentage like 60%")
    }
    return v
}

func parseAction(_ s: String) throws -> Action {
    let parts = s.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    if parts.count == 1 {
        switch parts[0].lowercased() {
        case "center", "centre": return .center
        case "restore": return .restore
        default: break
        }
    }
    guard parts.count == 4 else {
        throw ParseError(message: "expected four sizes (left top width height), center or restore")
    }
    let n = try parts.map(parseAmount)
    guard n[2] > 0, n[3] > 0 else { throw ParseError(message: "width and height must be more than 0") }
    guard n[0] + n[2] <= 1.001, n[1] + n[3] <= 1.001 else {
        throw ParseError(message: "this shape goes past the edge of the screen")
    }
    return .place(x: n[0], y: n[1], w: n[2], h: n[3])
}

func parseKeys(_ s: String) throws -> (UInt32, UInt32, String) {
    var mods = 0
    var key: (Int, String)?
    for part in s.lowercased().split(separator: "+").map({ $0.trimmingCharacters(in: .whitespaces) }) {
        switch part {
        case "ctrl", "control": mods |= controlKey
        case "opt", "option", "alt": mods |= optionKey
        case "cmd", "command": mods |= cmdKey
        case "shift": mods |= shiftKey
        default:
            guard let k = keyCodes[part] else { throw ParseError(message: "unknown key “\(part)”") }
            guard key == nil else { throw ParseError(message: "use only one key besides the modifiers") }
            key = k
        }
    }
    guard let k = key else { throw ParseError(message: "no key given") }
    guard mods & (controlKey | optionKey | cmdKey) != 0 else {
        throw ParseError(message: "add ctrl, opt or cmd so normal typing still works")
    }
    let symbols = (mods & controlKey != 0 ? "⌃" : "") + (mods & optionKey != 0 ? "⌥" : "")
        + (mods & shiftKey != 0 ? "⇧" : "") + (mods & cmdKey != 0 ? "⌘" : "")
    return (UInt32(k.0), UInt32(mods), symbols + k.1)
}

func parseShortcuts(_ text: String) -> (shortcuts: [Shortcut], errors: [String]) {
    var out: [Shortcut] = [], errors: [String] = []
    for (i, raw) in text.components(separatedBy: .newlines).enumerated() {
        let halves = raw.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        let body = halves[0].trimmingCharacters(in: .whitespaces)
        if body.isEmpty { continue }
        let label = halves.count > 1 ? halves[1].trimmingCharacters(in: .whitespaces) : ""
        do {
            let sides = body.split(separator: "=", maxSplits: 1).map(String.init)
            guard sides.count == 2 else { throw ParseError(message: "expected “keys = shape”") }
            let (code, mods, display) = try parseKeys(sides[0])
            let action = try parseAction(sides[1])
            if out.contains(where: { $0.keyCode == code && $0.modifiers == mods }) {
                throw ParseError(message: "\(display) is already used above")
            }
            let name = label.isEmpty ? sides[1].trimmingCharacters(in: .whitespaces) : label
            out.append(Shortcut(keyCode: code, modifiers: mods, display: display, name: name, action: action))
        } catch {
            errors.append("Line \(i + 1): \((error as? ParseError)?.message ?? "\(error)")")
        }
    }
    return (out, errors)
}

// MARK: - Moving windows

// Accessibility measures from the top left of the main screen; AppKit from the bottom left.
func flipped(_ r: CGRect) -> CGRect {
    let top = NSScreen.screens.first?.frame.maxY ?? 0
    return CGRect(x: r.minX, y: top - r.maxY, width: r.width, height: r.height)
}

func usableArea(for window: CGRect) -> CGRect? {
    func overlap(_ s: NSScreen) -> CGFloat {
        let i = flipped(s.frame).intersection(window)
        return i.isNull ? 0 : i.width * i.height
    }
    guard let best = NSScreen.screens.max(by: { overlap($0) < overlap($1) }) else { return nil }
    return flipped(overlap(best) > 0 ? best.visibleFrame : (NSScreen.main ?? best).visibleFrame)
}

func targetFrame(x: Double, y: Double, w: Double, h: Double, in a: CGRect) -> CGRect {
    // Round the edges, not the sizes, so neighbouring windows meet exactly.
    let l = (a.minX + a.width * x).rounded(), r = (a.minX + a.width * (x + w)).rounded()
    let t = (a.minY + a.height * y).rounded(), b = (a.minY + a.height * (y + h)).rounded()
    return CGRect(x: l, y: t, width: r - l, height: b - t)
}

func attribute(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
    var v: CFTypeRef?
    return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
}

func frame(of w: AXUIElement) -> CGRect? {
    guard let p = attribute(w, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
          let s = attribute(w, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
    var point = CGPoint.zero, size = CGSize.zero
    AXValueGetValue(p as! AXValue, .cgPoint, &point)
    AXValueGetValue(s as! AXValue, .cgSize, &size)
    return CGRect(origin: point, size: size)
}

func setPosition(_ w: AXUIElement, _ p: CGPoint) {
    var p = p
    if let v = AXValueCreate(.cgPoint, &p) { AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, v) }
}

func setSize(_ w: AXUIElement, _ s: CGSize) {
    var s = s
    if let v = AXValueCreate(.cgSize, &s) { AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, v) }
}

func near(_ a: CGRect, _ b: CGRect) -> Bool {
    abs(a.minX - b.minX) < 3 && abs(a.minY - b.minY) < 3 && abs(a.width - b.width) < 3 && abs(a.height - b.height) < 3
}

final class Mover {
    private var history: [(window: AXUIElement, original: CGRect, last: CGRect)] = []

    /// Returns false if there was no window that could be moved.
    func perform(_ action: Action, pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard let ref = attribute(app, kAXFocusedWindowAttribute) ?? attribute(app, kAXMainWindowAttribute),
              CFGetTypeID(ref) == AXUIElementGetTypeID() else { return false }
        let window = ref as! AXUIElement
        if attribute(window, "AXFullScreen") as? Bool == true { return false }
        guard let current = frame(of: window), let area = usableArea(for: current) else { return false }

        // Some apps animate or ignore moves while this is on, so pause it.
        let enhanced = "AXEnhancedUserInterface"
        let wasEnhanced = attribute(app, enhanced) as? Bool == true
        if wasEnhanced { AXUIElementSetAttributeValue(app, enhanced as CFString, kCFBooleanFalse) }
        defer { if wasEnhanced { AXUIElementSetAttributeValue(app, enhanced as CFString, kCFBooleanTrue) } }

        let index = history.firstIndex { CFEqual($0.window, window) }
        switch action {
        case .restore:
            guard let i = index else { return false }
            apply(history[i].original, to: window, within: nil)
            history.remove(at: i)
            return true
        case .center:
            let p = CGPoint(x: max(area.minX, (area.midX - current.width / 2).rounded()),
                            y: max(area.minY, (area.midY - current.height / 2).rounded()))
            setPosition(window, p)
        case let .place(x, y, w, h):
            apply(targetFrame(x: x, y: y, w: w, h: h, in: area), to: window, within: area)
        }
        let result = frame(of: window) ?? current
        if let i = index {
            let original = near(history[i].last, current) ? history[i].original : current
            history[i] = (window, original, result)
        } else {
            history.append((window, current, result))
            if history.count > 100 { history.removeFirst() }
        }
        return !near(result, current) || action == .center || isAt(result, action, area)
    }

    private func isAt(_ r: CGRect, _ action: Action, _ area: CGRect) -> Bool {
        guard case let .place(x, y, w, h) = action else { return true }
        return near(r, targetFrame(x: x, y: y, w: w, h: h, in: area))
    }

    private func apply(_ target: CGRect, to window: AXUIElement, within area: CGRect?) {
        // Size first so it fits, then move, then size again in case the old spot limited it.
        setSize(window, target.size)
        setPosition(window, target.origin)
        setSize(window, target.size)
        // An app with a minimum size may end up bigger than asked: keep it on screen.
        if let area = area, let got = frame(of: window) {
            let p = CGPoint(x: max(area.minX, min(target.minX, area.maxX - got.width)),
                            y: max(area.minY, min(target.minY, area.maxY - got.height)))
            if abs(p.x - got.minX) > 1 || abs(p.y - got.minY) > 1 { setPosition(window, p) }
        }
    }
}

// MARK: - Menu bar app

let configURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/WindowKeys/layouts.txt")

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let mover = Mover()
    var statusItem: NSStatusItem!
    var shortcuts: [Shortcut] = []
    var hotKeys: [EventHotKeyRef] = []

    func applicationDidFinishLaunching(_ n: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "rectangle.split.3x1", accessibilityDescription: "WindowKeys")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            (NSApp.delegate as? AppDelegate)?.run(Int(id.id))
            return noErr
        }, 1, &spec, nil, nil)

        load()
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    func run(_ index: Int) {
        guard shortcuts.indices.contains(index) else { return }
        guard AXIsProcessTrusted() else { openAccessibility(); return }
        guard let app = NSWorkspace.shared.frontmostApplication,
              mover.perform(shortcuts[index].action, pid: app.processIdentifier) else { NSSound.beep(); return }
    }

    func load() {
        let fm = FileManager.default
        if !fm.fileExists(atPath: configURL.path), let bundled = Bundle.main.url(forResource: "layouts", withExtension: "txt") {
            try? fm.createDirectory(at: configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.copyItem(at: bundled, to: configURL)
        }
        hotKeys.forEach { UnregisterEventHotKey($0) }
        hotKeys = []
        guard let text = try? String(contentsOf: configURL, encoding: .utf8) else {
            shortcuts = []
            show("Couldn’t read the shortcuts file", configURL.path)
            return
        }
        let parsed = parseShortcuts(text)
        shortcuts = parsed.shortcuts
        var errors = parsed.errors
        for (i, s) in shortcuts.enumerated() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x574B_4559, id: UInt32(i))
            let status = RegisterEventHotKey(s.keyCode, s.modifiers, id, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref = ref { hotKeys.append(ref) } else {
                errors.append("\(s.display) (\(s.name)) couldn’t be turned on; another app may be using it")
            }
        }
        NSLog("WindowKeys: %d shortcuts on, %d problems", hotKeys.count, errors.count)
        if !errors.isEmpty { show("Some shortcuts were skipped", errors.joined(separator: "\n")) }
    }

    func show(_ title: String, _ detail: String) {
        DispatchQueue.main.async {
            let a = NSAlert()
            a.messageText = title
            a.informativeText = detail
            NSApp.activate(ignoringOtherApps: true)
            a.runModal()
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector?, tag: Int = 0) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.tag = tag
            menu.addItem(item)
            return item
        }
        if !AXIsProcessTrusted() {
            _ = add("Allow Accessibility Access…", #selector(openAccessibility))
            menu.addItem(.separator())
        }
        for (i, s) in shortcuts.enumerated() { _ = add("\(s.display)   \(s.name)", #selector(pick(_:)), tag: i) }
        menu.addItem(.separator())
        _ = add("Edit Shortcuts…", #selector(edit))
        _ = add("Reload Shortcuts", #selector(reload))
        add("Open at Login", #selector(toggleLogin)).state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit WindowKeys", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
    }

    @objc func pick(_ sender: NSMenuItem) { run(sender.tag) }
    @objc func reload() { load() }
    @objc func edit() {
        let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        NSWorkspace.shared.open([configURL], withApplicationAt: textEdit, configuration: NSWorkspace.OpenConfiguration())
    }
    @objc func openAccessibility() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { show("Couldn’t change Open at Login", error.localizedDescription) }
    }
}

// MARK: - Start

let args = CommandLine.arguments
if args.count == 3, args[1] == "--check" {
    // Check a shortcuts file without starting the app.
    guard let text = try? String(contentsOfFile: args[2], encoding: .utf8) else { print("can't read file"); exit(2) }
    let r = parseShortcuts(text)
    r.shortcuts.forEach { print("\($0.display)\t\($0.name)\t\($0.action)") }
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
        let f = w.flatMap { frame(of: $0 as! AXUIElement) } ?? .null
        print("\(ok ? "ok " : "no ") [\(spec)] -> x=\(Int(f.minX)) y=\(Int(f.minY)) w=\(Int(f.width)) h=\(Int(f.height))")
    }
    exit(0)
}

let delegate = AppDelegate()
let app = NSApplication.shared
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
