import GlowlineCore
import SwiftUI

struct LayoutSettingsView: View {
    @ObservedObject var layout = BarLayout.shared
    @State private var trusted = AXIsProcessTrusted()

    private func bind<T>(_ key: WritableKeyPath<LayoutSettings, T>) -> Binding<T> {
        Binding(get: { layout.settings[keyPath: key] }, set: { value in
            var next = layout.settings
            next[keyPath: key] = value
            layout.save(next)
        })
    }

    private func placing(_ title: String, _ key: WritableKeyPath<LayoutSettings, Placing>) -> some View {
        Picker(title, selection: bind(key)) {
            Text("Automatic").tag(Placing.auto)
            Text("After the app menus").tag(Placing.afterMenus)
            Text("Centered").tag(Placing.centered)
            Text("Before the status icons").tag(Placing.beforeStatus)
        }
    }

    var body: some View {
        Form {
            Section("Displays") {
                Picker("Displays", selection: bind(\.displays)) {
                    Text("All displays").tag(DisplayTarget.all)
                    Text("Primary only").tag(DisplayTarget.primary)
                    Text("Active screen").tag(DisplayTarget.active)
                }
                Text("Choose whether Glowline appears on every connected display, only the primary display, or only the screen with the active window.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Space") {
                Picker("Compact pills", selection: bind(\.compact)) {
                    Text("Automatic").tag(CompactMode.auto)
                    Text("Always").tag(CompactMode.always)
                    Text("Never").tag(CompactMode.never)
                }
                Text("Automatic uses compact pills on displays with a notch or narrower than \(Int(layout.settings.compactBelowWidth)) points. When space runs out, pills shrink to a value, then to a dot, and the least important ones fold into a +N pill.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Hang pills below the menu bar when they do not fit", isOn: bind(\.dropBelow))
                Slider(value: bind(\.margin), in: 0...40, step: 2) { Text("Margin around menus and icons") }
                Slider(value: bind(\.gap), in: 4...24, step: 1) { Text("Space between pills") }
            }
            Section("Where each group goes") {
                placing("Left group", \.left)
                placing("Center group", \.center)
                placing("Right group", \.right)
            }
            Section("Hidden menu bar and full screen") {
                Picker("Show", selection: bind(\.hiddenBar)) {
                    Text("Strip only").tag(HiddenBarMode.stripOnly)
                    Text("Strip and urgent pills").tag(HiddenBarMode.urgent)
                    Text("Everything").tag(HiddenBarMode.all)
                }
            }
            Section("Placement accuracy") {
                Toggle("Improve placement (needs Accessibility)", isOn: bind(\.useAccessibility))
                if layout.settings.useAccessibility && !trusted {
                    Text("Glowline is not allowed to use Accessibility yet. Without it, menu widths are estimated.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Ask macOS for permission") {
                        layout.requestAccessibility()
                    }
                } else {
                    Text(layout.settings.useAccessibility
                         ? "Menu and status icon positions are measured exactly."
                         : "Off: app menu widths are estimated from a list of common apps, and unknown apps get extra room.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            let now = AXIsProcessTrusted()
            if now != trusted {
                trusted = now
                layout.probe.refresh()
            }
        }
    }
}
