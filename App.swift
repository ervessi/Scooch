import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

var configURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/Scooch/layouts.txt")

/// The heading a built-in shape is listed under.
func group(of action: Action) -> String {
    guard case let .place(_, _, w, h) = action else { return "Whole Window" }
    func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.002 }
    if close(w, 1), close(h, 1) { return "Whole Window" }
    if w < 0.998, h < 0.998 { return "Corners" }
    if close(w, 1.0 / 3) || close(w, 2.0 / 3) || close(h, 1.0 / 3) || close(h, 2.0 / 3) { return "Thirds" }
    return "Halves"
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    let mover = Mover()
    let menu = NSMenu()
    var statusItem: NSStatusItem!
    var shortcuts: [Shortcut] = []
    var hotKeys: [EventHotKeyRef] = []
    var addWindow: NSWindow?
    var keyMonitor: Any?

    func applicationDidFinishLaunching(_ n: Notification) {
        start()
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    // Opening the app again from Finder shows the Add Shape window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        addShape()
        return false
    }

    func start() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = "Scooch"
        statusItem.button?.image = menuBarImage()
        statusItem.button?.toolTip = "Scooch"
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
    }

    func run(_ index: Int) {
        guard shortcuts.indices.contains(index) else { return }
        guard AXIsProcessTrusted() else { openAccessibility(); return }
        guard let app = NSWorkspace.shared.frontmostApplication,
              mover.perform(shortcuts[index].action, pid: app.processIdentifier) else { NSSound.beep(); return }
    }

    // MARK: Shortcuts

    func load() {
        let fm = FileManager.default
        if !fm.fileExists(atPath: configURL.path), let bundled = Bundle.main.url(forResource: "layouts", withExtension: "txt") {
            try? fm.createDirectory(at: configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.copyItem(at: bundled, to: configURL)
        }
        guard let text = try? String(contentsOf: configURL, encoding: .utf8) else {
            shortcuts = []
            stopKeys()
            show("Couldn’t read the shortcuts file", configURL.path)
            return
        }
        let parsed = parseShortcuts(text)
        shortcuts = parsed.shortcuts
        let errors = parsed.errors + startKeys()
        if !errors.isEmpty { show("Some shortcuts were skipped", errors.joined(separator: "\n")) }
    }

    func stopKeys() {
        hotKeys.forEach { UnregisterEventHotKey($0) }
        hotKeys = []
    }

    @discardableResult func startKeys() -> [String] {
        stopKeys()
        var errors: [String] = []
        for (i, s) in shortcuts.enumerated() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x5343_4348, id: UInt32(i))
            let status = RegisterEventHotKey(s.keys.keyCode, s.keys.modifiers, id, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref = ref { hotKeys.append(ref) } else {
                errors.append("\(s.keys.display) (\(s.name)) couldn’t be turned on; another app may be using it")
            }
        }
        return errors
    }

    /// Changes the shortcuts file and turns the result on. Returns false if it couldn't be saved.
    func change(_ edit: (String) -> String?) -> Bool {
        guard let text = try? String(contentsOf: configURL, encoding: .utf8), let new = edit(text) else {
            show("Couldn’t save your change", "The shortcuts file has changed or can’t be read. Choose Reload Shortcuts and try again.")
            return false
        }
        do { try new.write(to: configURL, atomically: true, encoding: .utf8) } catch {
            show("Couldn’t save your change", error.localizedDescription)
            return false
        }
        load()
        return true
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

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        menu.removeAllItems()
        @discardableResult func add(_ title: String, _ action: Selector, symbol: String? = nil) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            if let symbol = symbol { setImage(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), on: item) }
            menu.addItem(item)
            return item
        }
        if !AXIsProcessTrusted() {
            add("Turn On Accessibility to Move Windows…", #selector(openAccessibility), symbol: "exclamationmark.triangle.fill")
            menu.addItem(.separator())
        }
        let indexed = Array(shortcuts.enumerated())
        for title in ["Halves", "Thirds", "Corners", "Whole Window"] {
            let items = indexed.filter { !$0.element.isCustom && group(of: $0.element.action) == title }
            if items.isEmpty { continue }
            menu.addItem(.sectionHeader(title: title))
            items.forEach { menu.addItem(menuItem($0.offset, $0.element, #selector(pick(_:)))) }
        }
        let mine = indexed.filter { $0.element.isCustom }
        menu.addItem(.sectionHeader(title: "My Shapes"))
        mine.forEach { menu.addItem(menuItem($0.offset, $0.element, #selector(pick(_:)))) }
        add("Add My Own Shape…", #selector(addShape), symbol: "plus.rectangle.on.rectangle")
        if !mine.isEmpty {
            let parent = add("Remove a Shape", #selector(removeShape(_:)), symbol: "trash")
            parent.action = nil
            let sub = NSMenu()
            mine.forEach { sub.addItem(menuItem($0.offset, $0.element, #selector(removeShape(_:)), showKeys: false)) }
            parent.submenu = sub
        }
        menu.addItem(.separator())
        add("Edit Shortcuts File…", #selector(edit), symbol: "doc.text")
        add("Reload Shortcuts", #selector(reload), symbol: "arrow.clockwise")
        add("Open at Login", #selector(toggleLogin)).state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Scooch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
    }

    func setImage(_ image: NSImage?, on item: NSMenuItem) {
        item.image = image
        // macOS 27 hides menu pictures unless asked not to. Older developer tools don't have this setting.
        #if compiler(>=6.4)
        if #available(macOS 27.0, *) { item.preferredImageVisibility = .visible }
        #endif
    }

    func menuItem(_ index: Int, _ s: Shortcut, _ action: Selector, showKeys: Bool = true) -> NSMenuItem {
        let item = NSMenuItem(title: s.name, action: action, keyEquivalent: "")
        item.target = self
        item.tag = index
        setImage(picture(for: s.action), on: item)
        if showKeys {
            let special: [String: Int] = ["left": NSLeftArrowFunctionKey, "right": NSRightArrowFunctionKey, "up": NSUpArrowFunctionKey,
                                          "down": NSDownArrowFunctionKey, "return": 13, "delete": 8, "space": 32, "tab": 9, "minus": 45, "equals": 61]
            item.keyEquivalent = special[s.keys.keyName].flatMap { UnicodeScalar($0) }.map { String(Character($0)) } ?? s.keys.keyName
            var mask: NSEvent.ModifierFlags = []
            let m = Int(s.keys.modifiers)
            if m & controlKey != 0 { mask.insert(.control) }
            if m & optionKey != 0 { mask.insert(.option) }
            if m & shiftKey != 0 { mask.insert(.shift) }
            if m & cmdKey != 0 { mask.insert(.command) }
            item.keyEquivalentModifierMask = mask
        }
        return item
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
    @objc func removeShape(_ sender: NSMenuItem) {
        guard shortcuts.indices.contains(sender.tag) else { return }
        let s = shortcuts[sender.tag]
        let a = NSAlert()
        a.messageText = "Remove “\(s.name)”?"
        a.informativeText = "\(s.keys.display) will stop working. You can add the shape again later."
        a.addButton(withTitle: "Remove")
        a.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn { _ = change { removing(s, from: $0) } }
    }

    // MARK: Add Shape window

    @objc func addShape() {
        if let w = addWindow {
            NSApp.activate(ignoringOtherApps: true)
            w.makeKeyAndOrderFront(nil)
            return
        }
        let area = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        let draft = ShapeDraft(existing: shortcuts, aspect: area.width / max(1, area.height))
        draft.onRecording = { [weak self, weak draft] on in
            guard let self = self else { return }
            if let m = self.keyMonitor { NSEvent.removeMonitor(m); self.keyMonitor = nil }
            guard on else { self.startKeys(); return }
            self.stopKeys()     // so existing shortcuts can be seen here instead of firing
            self.keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                draft?.record(keyCode: Int(event.keyCode), flags: event.modifierFlags)
                return nil
            }
        }
        draft.onCancel = { [weak self] in self?.addWindow?.close() }
        draft.onSave = { [weak self] d in
            guard let self = self, d.canSave, let keys = d.keys else { return }
            let name = d.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let saved = self.change { adding(name: name.isEmpty ? "My shape" : name, keys: keys, shape: d.shape, to: $0) }
            if saved { self.addWindow?.close() }
        }
        let w = NSWindow(contentViewController: NSHostingController(rootView: AddShapeView(draft: draft)))
        w.title = "Add My Own Shape"
        w.styleMask = [.titled, .closable]
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.center()
        addWindow = w
        self.draft = draft
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }
    var draft: ShapeDraft?

    func windowWillClose(_ n: Notification) {
        guard n.object as? NSWindow === addWindow else { return }
        draft?.recording = false
        draft = nil
        addWindow = nil
    }
    func windowDidResignKey(_ n: Notification) {
        if n.object as? NSWindow === addWindow { draft?.recording = false }
    }
}
