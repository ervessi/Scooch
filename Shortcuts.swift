import AppKit
import Carbon.HIToolbox

// MARK: - Shortcuts file

enum Action: Equatable {
    case place(x: Double, y: Double, w: Double, h: Double)
    case center
    case restore
}

struct KeyCombo: Equatable {
    let keyCode: UInt32
    let modifiers: UInt32
    let display: String     // ⌃⌥D
    let text: String        // ctrl+opt+d, as written in the file
    let keyName: String     // d

    static func == (a: KeyCombo, b: KeyCombo) -> Bool { a.keyCode == b.keyCode && a.modifiers == b.modifiers }

    init(keyName: String, modifiers mods: Int) throws {
        guard let k = keyCodes[keyName] else { throw ParseError(message: "unknown key “\(keyName)”") }
        guard mods & (controlKey | optionKey | cmdKey) != 0 else {
            throw ParseError(message: "add ctrl, opt or cmd so normal typing still works")
        }
        let used = [(controlKey, "⌃", "ctrl"), (optionKey, "⌥", "opt"), (shiftKey, "⇧", "shift"), (cmdKey, "⌘", "cmd")]
            .filter { mods & $0.0 != 0 }
        keyCode = UInt32(k.0)
        modifiers = UInt32(mods)
        display = used.map { $0.1 }.joined() + k.1
        text = (used.map { $0.2 } + [keyName]).joined(separator: "+")
        self.keyName = keyName
    }
}

struct Shortcut {
    let keys: KeyCombo
    let name: String
    let action: Action
    let isCustom: Bool      // listed under "# My shapes"
    let line: Int           // position in the file
}

let customMarker = "# My shapes"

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

func parseKeys(_ s: String) throws -> KeyCombo {
    var mods = 0
    var key: String?
    for part in s.lowercased().split(separator: "+").map({ $0.trimmingCharacters(in: .whitespaces) }) {
        switch part {
        case "ctrl", "control": mods |= controlKey
        case "opt", "option", "alt": mods |= optionKey
        case "cmd", "command": mods |= cmdKey
        case "shift": mods |= shiftKey
        default:
            guard key == nil else { throw ParseError(message: "use only one key besides the modifiers") }
            key = part
        }
    }
    guard let k = key else { throw ParseError(message: "no key given") }
    return try KeyCombo(keyName: k, modifiers: mods)
}

func parseShortcuts(_ text: String) -> (shortcuts: [Shortcut], errors: [String]) {
    var out: [Shortcut] = [], errors: [String] = [], custom = false
    for (i, raw) in text.components(separatedBy: "\n").enumerated() {
        if raw.trimmingCharacters(in: .whitespacesAndNewlines) == customMarker { custom = true }
        let halves = raw.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        let body = halves[0].trimmingCharacters(in: .whitespacesAndNewlines)
        if body.isEmpty { continue }
        let label = halves.count > 1 ? halves[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
        do {
            let sides = body.split(separator: "=", maxSplits: 1).map(String.init)
            guard sides.count == 2 else { throw ParseError(message: "expected “keys = shape”") }
            let keys = try parseKeys(sides[0])
            let action = try parseAction(sides[1])
            if out.contains(where: { $0.keys == keys }) { throw ParseError(message: "\(keys.display) is already used above") }
            let name = label.isEmpty ? sides[1].trimmingCharacters(in: .whitespaces) : label
            out.append(Shortcut(keys: keys, name: name, action: action, isCustom: custom, line: i))
        } catch {
            errors.append("Line \(i + 1): \((error as? ParseError)?.message ?? "\(error)")")
        }
    }
    return (out, errors)
}

/// 0.3333 becomes "1/3"; anything that isn't a simple fraction becomes a percentage.
func formatAmount(_ v: Double) -> String {
    if v == 0 { return "0" }
    for d in 1...12 where abs(v * Double(d) - (v * Double(d)).rounded()) < 1e-6 {
        let n = Int((v * Double(d)).rounded())
        return d == 1 ? "\(n)" : "\(n)/\(d)"
    }
    return String(format: "%.4g%%", v * 100)
}

/// Adds a shape to the end of the file, under "# My shapes".
func adding(name: String, keys: KeyCombo, shape: CGRect, to text: String) -> String {
    var t = text
    if !t.isEmpty, !t.hasSuffix("\n") { t += "\n" }
    if !t.components(separatedBy: "\n").contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines) == customMarker }) {
        t += "\n\(customMarker)\n"
    }
    let sizes = [shape.minX, shape.minY, shape.width, shape.height].map { formatAmount(Double($0)) }.joined(separator: " ")
    let label = name.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    return t + "\(keys.text) = \(sizes)" + (label.isEmpty ? "" : "   # \(label)") + "\n"
}

func removing(_ s: Shortcut, from text: String) -> String? {
    var lines = text.components(separatedBy: "\n")
    // Only remove the line if it still holds the same shortcut.
    guard lines.indices.contains(s.line), let keys = lines[s.line].split(separator: "=").first,
          (try? parseKeys(String(keys))) == s.keys else { return nil }
    lines.remove(at: s.line)
    return lines.joined(separator: "\n")
}
