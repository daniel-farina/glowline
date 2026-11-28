import AppKit
import GlowlineCore
import SwiftUI

enum IconPrefs {
    static let key = Control.Key.iconSet.rawValue
    static var set: IconSet = read(Settings().d)

    static func read(_ d: UserDefaults) -> IconSet {
        IconSet(rawValue: d.string(forKey: key) ?? "") ?? .symbols
    }

    static func reload(_ d: UserDefaults) {
        set = read(d)
    }
}

extension Controller {
    func setIconSet(_ value: IconSet) {
        settings.d.set(value.rawValue, forKey: IconPrefs.key)
        IconPrefs.reload(settings.d)
        syncModel()
        render()
    }

    func setPillIcon(source: String, id: String, icon: String?) {
        var set = engine.set
        set.setPill(source: source, id: id, icon: icon)
        saveRules(set)
    }
}

struct IconPickerButton: View {
    let current: String?
    let pick: (String?) -> Void
    @State private var open = false
    @State private var query = ""

    private var shown: String? {
        guard let current, !current.isEmpty else { return nil }
        return current.hasPrefix(Icons.prefix) ? String(current.dropFirst(Icons.prefix.count)) : current
    }

    var body: some View {
        Button {
            open.toggle()
        } label: {
            if let shown, IconPainter.exists(shown) {
                Image(systemName: shown).frame(width: 18)
            } else if let shown {
                Text(shown).frame(width: 18)
            } else {
                Image(systemName: "circle.dashed").foregroundStyle(.tertiary).frame(width: 18)
            }
        }
        .buttonStyle(.borderless)
        .help(shown.map { "Icon: \($0)" } ?? "Icon: the default for this pill")
        .popover(isPresented: $open, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Search icons, or type any symbol name or emoji", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        let q = query.trimmingCharacters(in: .whitespaces)
                        if !q.isEmpty {
                            pick(q)
                            open = false
                        }
                    }
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 4), count: 9), spacing: 4) {
                        ForEach(Icons.search(query).map(\.name).filter(IconPainter.exists), id: \.self) { name in
                            Button {
                                pick(name)
                                open = false
                            } label: {
                                Image(systemName: name)
                                    .frame(width: 28, height: 28)
                                    .background(shown == name ? Color.accentColor.opacity(0.25) : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            .help(name)
                        }
                    }
                }
                .frame(height: 220)
                HStack {
                    Button("Use the default") {
                        pick(nil)
                        open = false
                    }
                    Spacer()
                    Text("Press Return to use what you typed").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(12)
            .frame(width: 340)
        }
    }
}
