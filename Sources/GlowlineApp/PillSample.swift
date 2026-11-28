import Foundation
import GlowlineCore

extension Pill {
    static func sample(_ kind: Kind) -> Pill {
        let store = Store()
        store.apply(.pill(source: "preview", id: kind.rawValue, kind: kind, text: "preview " + kind.rawValue, zone: .center, ttl: 600, open: nil), now: Date())
        return store.snapshot().pills[0]
    }
}
