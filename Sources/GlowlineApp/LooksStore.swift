import AppKit
import GlowlineCore

final class LooksStore: ObservableObject {
    static let shared = LooksStore()

    @Published private(set) var looks = Looks.standard
    @Published private(set) var problems: [String] = []
    private(set) var revision = 0
    private var requests = StripRequests()
    private var stamp: Date?
    private var timer: DispatchSourceTimer?
    let path: String

    init(path: String = Looks.path, watch: Bool = true) {
        self.path = path
        read()
        guard watch else { return }
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + 1, repeating: 1.0, leeway: .milliseconds(300))
        t.setEventHandler { [weak self] in self?.poll() }
        t.resume()
        timer = t
    }

    private func modified() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date
    }

    private func read() {
        stamp = modified()
        let r = Looks.load(path)
        looks = r.looks
        problems = r.problems
    }

    private func poll() {
        guard modified() != stamp else { return }
        let before = looks
        read()
        if looks != before { changed() }
    }

    private func changed() {
        revision += 1
        Bar.refreshAll()
    }

    func strip(_ effect: Effect) -> StripLook {
        requests.look(for: effect, base: looks.strip(effect))
    }

    func pill(_ kind: Kind) -> PillLook { looks.pill(kind) }

    func note(_ line: String) {
        let before = requests
        requests.note(line)
        if requests != before { changed() }
    }

    func update(_ change: (inout Looks) -> Void) {
        var next = looks
        change(&next)
        guard next != looks else { return }
        looks = next
        problems = []
        next.save(path)
        stamp = modified()
        changed()
    }

    func reset() {
        update { $0 = Looks.standard }
    }

    func preview(_ effect: Effect, seconds: Double = 4) {
        var look = looks.strip(effect)
        look.enabled = true
        Bar.previewAll(look, seconds: seconds)
    }

    func preview(_ kind: Kind, seconds: Double = 4) {
        Bar.previewAll(kind, seconds: seconds)
    }
}
