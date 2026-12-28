import AppKit
import ApplicationServices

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

