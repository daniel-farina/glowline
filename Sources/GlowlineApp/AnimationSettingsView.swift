import AppKit
import GlowlineCore
import SwiftUI

extension Color {
    init(hex: String) {
        let h = HexColor(hex) ?? HexColor(r: 1, g: 1, b: 1)
        self.init(.sRGB, red: h.r, green: h.g, blue: h.b, opacity: h.a)
    }

    var hex: String {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return Palette.white }
        return HexColor(r: Double(c.redComponent), g: Double(c.greenComponent), b: Double(c.blueComponent), a: Double(c.alphaComponent)).hex
    }
}

func alertName(_ effect: Effect) -> String {
    switch effect {
    case .idle: return "Idle"
    case .wave: return "Gentle reminder"
    case .done: return "Done"
    case .rainbow: return "Rainbow"
    case .working: return "Working"
    case .needs: return "Needs you"
    case .blocked: return "Blocked"
    case .critical: return "Critical"
    }
}

struct AnimationSettingsView: View {
    @ObservedObject var store: LooksStore
    @State private var effect: Effect = .working
    @State private var kind: Kind = .working

    init(store: LooksStore = .shared) {
        self.store = store
    }

    private var look: StripLook { store.looks.strip(effect) }
    private var pill: PillLook { store.looks.pill(kind) }

    private func set(_ change: @escaping (inout StripLook) -> Void) {
        let e = effect
        store.update { looks in
            var l = looks.strip(e)
            change(&l)
            looks.strips[e] = l
        }
    }

    private func setPill(_ change: @escaping (inout PillLook) -> Void) {
        let k = kind
        store.update { looks in
            var l = looks.pill(k)
            change(&l)
            looks.pills[k] = l
        }
    }

    private func slider(_ title: String, _ value: Double, _ range: ClosedRange<Double>, _ write: @escaping (inout StripLook, Double) -> Void) -> some View {
        HStack {
            Text(title).frame(width: 80, alignment: .leading)
            Slider(value: Binding(get: { value }, set: { v in set { write(&$0, v) } }), in: range)
            Text(String(format: "%.2f", value)).font(.system(.caption, design: .monospaced)).frame(width: 40, alignment: .trailing)
        }
    }

    var body: some View {
        Form {
            Section("Strip animation for each alert") {
                Picker("Alert", selection: $effect) {
                    ForEach(Effect.allCases.reversed(), id: \.self) { Text(alertName($0)).tag($0) }
                }
                Toggle("Show a strip animation for this alert", isOn: Binding(get: { look.enabled }, set: { v in set { $0.enabled = v } }))
                Picker("Style", selection: Binding(get: { look.style }, set: { v in set { $0.style = v; $0.colors = [] } })) {
                    ForEach(StripStyles.all, id: \.id) { Text($0.name).tag($0.id) }
                }
                if let info = StripStyles.info(look.style), look.style != StripStyles.none {
                    Text(info.summary).font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Text("Colors").frame(width: 80, alignment: .leading)
                        ForEach(Array(look.palette.enumerated()), id: \.offset) { i, hex in
                            ColorPicker("", selection: Binding(get: { Color(hex: hex) }, set: { c in
                                set { l in
                                    var p = l.palette
                                    if i < p.count { p[i] = c.hex }
                                    l.colors = p
                                }
                            }), supportsOpacity: false).labelsHidden()
                        }
                        Button("+") { set { l in l.colors = l.palette + [Palette.white] } }.disabled(look.palette.count >= 8)
                        Button("-") { set { l in l.colors = Array(l.palette.dropLast()) } }.disabled(look.palette.count <= 1)
                        Spacer()
                    }
                    slider("Speed", look.speed, StripLook.speedRange) { $0.speed = $1 }
                    slider("Intensity", look.intensity, StripLook.intensityRange) { $0.intensity = $1 }
                    slider("Glow", look.glow, StripLook.glowRange) { $0.glow = $1 }
                    slider("Thickness", look.thickness, StripLook.thicknessRange) { $0.thickness = $1.rounded() }
                }
                HStack {
                    Button("Preview") { store.preview(effect) }
                    Button("Reset this alert") { let e = effect; store.update { $0.strips[e] = Looks.standard(e) } }
                    Spacer()
                }
            }
            Section("Pill look for each kind") {
                Picker("Kind", selection: $kind) {
                    ForEach(Kind.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                Picker("Style", selection: Binding(get: { pill.style }, set: { v in setPill { $0.style = v } })) {
                    ForEach(PillStyles.all, id: \.id) { Text($0.name).tag($0.id) }
                }
                if let info = PillStyles.info(pill.style) {
                    Text(info.summary).font(.caption).foregroundStyle(.secondary)
                }
                Picker("Border", selection: Binding(get: { pill.border }, set: { v in setPill { $0.border = v } })) {
                    ForEach(BorderMotion.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                Picker("Icon", selection: Binding(get: { pill.icon }, set: { v in setPill { $0.icon = v } })) {
                    ForEach(IconMotion.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                Picker("Attention", selection: Binding(get: { pill.attention }, set: { v in setPill { $0.attention = v } })) {
                    ForEach(Attention.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                Picker("Entrance", selection: Binding(get: { pill.entrance }, set: { v in setPill { $0.entrance = v } })) {
                    ForEach(Entrance.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                HStack {
                    Button("Preview") { store.preview(kind) }
                    Button("Reset this kind") { let k = kind; store.update { $0.pills[k] = Looks.standard(k) } }
                    Spacer()
                }
            }
            Section {
                Text(store.path).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                if !store.problems.isEmpty {
                    Text(store.problems.joined(separator: "\n")).font(.caption).foregroundStyle(.orange)
                }
                HStack {
                    Button("Show in Finder") {
                        if !FileManager.default.fileExists(atPath: store.path) { store.looks.save(store.path) }
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: store.path)])
                    }
                    Button("Reset everything") { store.reset() }
                    Spacer()
                }
            } header: {
                Text("Animations file")
            } footer: {
                Text("Flashing styles never exceed two flashes per second. With reduced motion on, every style uses its calm version.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
    }
}
