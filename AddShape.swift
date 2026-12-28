import AppKit
import Carbon.HIToolbox
import SwiftUI

final class ShapeDraft: ObservableObject {
    static let columns = 12, rows = 6
    @Published var shape = CGRect(x: 1.0 / 6, y: 0, width: 2.0 / 3, height: 1)
    @Published var name = ""
    @Published var keys: KeyCombo?
    @Published var recording = false { didSet { if recording != oldValue { onRecording(recording) } } }
    @Published var problem: String?

    let existing: [Shortcut]
    let aspect: CGFloat
    var onRecording: (Bool) -> Void = { _ in }
    var onSave: (ShapeDraft) -> Void = { _ in }
    var onCancel: () -> Void = {}

    init(existing: [Shortcut], aspect: CGFloat) {
        self.existing = existing
        self.aspect = aspect
        // Suggest the first free number key.
        keys = (1...9).compactMap { try? KeyCombo(keyName: "\($0)", modifiers: controlKey | optionKey) }
            .first { k in !existing.contains { $0.keys == k } }
    }

    /// Selects the block of grid squares between two points, given as parts of the screen.
    func select(from a: CGPoint, to b: CGPoint) {
        func cell(_ v: CGFloat, _ n: Int) -> Int { min(n - 1, max(0, Int(v * CGFloat(n)))) }
        let c = [cell(a.x, Self.columns), cell(b.x, Self.columns)].sorted()
        let r = [cell(a.y, Self.rows), cell(b.y, Self.rows)].sorted()
        shape = CGRect(x: CGFloat(c[0]) / CGFloat(Self.columns), y: CGFloat(r[0]) / CGFloat(Self.rows),
                       width: CGFloat(c[1] - c[0] + 1) / CGFloat(Self.columns), height: CGFloat(r[1] - r[0] + 1) / CGFloat(Self.rows))
    }

    enum Side { case left, top, width, height }

    func percent(_ s: Side) -> Double {
        switch s {
        case .left: return shape.minX * 100
        case .top: return shape.minY * 100
        case .width: return shape.width * 100
        case .height: return shape.height * 100
        }
    }

    func setPercent(_ s: Side, _ value: Double) {
        guard value.isFinite else { return }
        var v = min(1, max(0, value / 100))
        let twelfth = (v * 12).rounded() / 12
        if abs(v - twelfth) < 0.0006 { v = twelfth }    // 33.3 means a third
        var r = shape
        switch s {
        case .left: r.origin.x = min(v, 0.95); r.size.width = min(r.width, 1 - r.minX)
        case .top: r.origin.y = min(v, 0.95); r.size.height = min(r.height, 1 - r.minY)
        case .width: r.size.width = max(0.05, v); r.origin.x = min(r.minX, 1 - r.width)
        case .height: r.size.height = max(0.05, v); r.origin.y = min(r.minY, 1 - r.height)
        }
        if r != shape { shape = r }
    }

    var clash: String? {
        guard let k = keys, let s = existing.first(where: { $0.keys == k }) else { return nil }
        return "\(k.display) is already used for “\(s.name)”"
    }
    var canSave: Bool { keys != nil && clash == nil && !recording }

    /// Handles one key press while recording.
    func record(keyCode: Int, flags: NSEvent.ModifierFlags) {
        var mods = 0
        if flags.contains(.control) { mods |= controlKey }
        if flags.contains(.option) { mods |= optionKey }
        if flags.contains(.shift) { mods |= shiftKey }
        if flags.contains(.command) { mods |= cmdKey }
        if keyCode == kVK_Escape { problem = nil; recording = false; return }
        guard let name = keyCodes.first(where: { $0.value.0 == keyCode })?.key else {
            problem = "That key can’t be used. Try a letter, number or arrow."
            return
        }
        guard let combo = try? KeyCombo(keyName: name, modifiers: mods) else {
            problem = "Hold Control, Option or Command as well."
            return
        }
        keys = combo
        problem = nil
        recording = false
    }
}

struct AddShapeView: View {
    @ObservedObject var draft: ShapeDraft
    private let tint = LinearGradient(colors: [Color(red: 0.36, green: 0.95, blue: 0.89), Color(red: 0.11, green: 0.55, blue: 1)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Drag across the screen below to draw your shape.").foregroundStyle(.secondary)
            screen
            HStack(spacing: 14) {
                number("Left", .left); number("Top", .top); number("Width", .width); number("Height", .height)
            }
            Divider()
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                GridRow {
                    Text("Name")
                    TextField("Such as “Browser”", text: $draft.name).frame(width: 240)
                }
                GridRow {
                    Text("Keys")
                    HStack(spacing: 10) {
                        Button { draft.problem = nil; draft.recording.toggle() } label: {
                            Text(draft.recording ? "Press your keys now…" : (draft.keys?.display ?? "Choose keys"))
                                .frame(minWidth: 150)
                        }
                        Text(message).font(.callout).foregroundStyle(isWarning ? Color.red : Color.secondary)
                    }
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { draft.onCancel() }.keyboardShortcut(draft.recording ? nil : .cancelAction)
                Button("Add Shape") { draft.onSave(draft) }.keyboardShortcut(draft.recording ? nil : .defaultAction)
                    .disabled(!draft.canSave)
            }
        }
        .padding(22)
        .frame(width: 600)
    }

    private var isWarning: Bool { draft.problem != nil || draft.clash != nil }
    private var message: String {
        draft.problem ?? draft.clash ?? (draft.recording ? "Esc to cancel" : "Click to change")
    }

    // As wide as the window allows, in the proportions of the real screen.
    private var previewSize: CGSize {
        let height = min(340, 556 / draft.aspect)
        return CGSize(width: height * draft.aspect, height: height)
    }

    private var screen: some View {
        GeometryReader { g in
            let s = g.size
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10).fill(Color(red: 0.06, green: 0.08, blue: 0.18))
                Path { p in
                    for i in 1..<ShapeDraft.columns {
                        let x = s.width * CGFloat(i) / CGFloat(ShapeDraft.columns)
                        p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: s.height))
                    }
                    for i in 1..<ShapeDraft.rows {
                        let y = s.height * CGFloat(i) / CGFloat(ShapeDraft.rows)
                        p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: s.width, y: y))
                    }
                }.stroke(Color.white.opacity(0.13), lineWidth: 1)
                RoundedRectangle(cornerRadius: 7).fill(tint)
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.white.opacity(0.5), lineWidth: 1))
                    .frame(width: max(4, s.width * draft.shape.width - 6), height: max(4, s.height * draft.shape.height - 6))
                    .offset(x: s.width * draft.shape.minX + 3, y: s.height * draft.shape.minY + 3)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                draft.select(from: CGPoint(x: v.startLocation.x / s.width, y: v.startLocation.y / s.height),
                             to: CGPoint(x: v.location.x / s.width, y: v.location.y / s.height))
            })
        }
        .frame(width: previewSize.width, height: previewSize.height)
        .frame(maxWidth: .infinity)
        .accessibilityLabel("Screen preview")
    }

    private func number(_ title: String, _ side: ShapeDraft.Side) -> some View {
        let value = Binding(get: { draft.percent(side) }, set: { draft.setPercent(side, $0) })
        return HStack(spacing: 4) {
            Text(title)
            TextField(title, value: value, format: .number.precision(.fractionLength(0...1)))
                .labelsHidden().multilineTextAlignment(.trailing).frame(width: 48)
            Text("%").foregroundStyle(.secondary)
        }
    }
}
