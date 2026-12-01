import AppKit
import GlowlineCore
import QuartzCore

struct IconArt {
    let image: CGImage
    let size: CGSize
    let align: CGRect
    let name: String
}

enum IconPainter {
    static let pointSize: CGFloat = 11.5
    static let weight: NSFont.Weight = .semibold

    private static var cache: [String: IconArt] = [:]
    private static var missing: Set<String> = []

    static let shells = [".circle.fill", ".octagon.fill", ".triangle.fill", ".seal.fill", ".square.fill", ".diamond.fill", ".hexagon.fill", ".shield.fill"]

    static func contained(_ name: String) -> Bool {
        shells.contains { name.hasSuffix($0) }
    }

    static func spoken(_ spec: IconSpec) -> String? {
        guard case let .symbol(names, _) = spec, let n = names.first, !n.contains("."), n.count <= 6 else { return nil }
        return n.uppercased()
    }

    static func exists(_ name: String) -> Bool {
        NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
    }

    static func art(_ ref: IconSpec, color: CGColor, scale: CGFloat, pointSize: CGFloat = IconPainter.pointSize, inner: CGColor? = nil) -> IconArt? {
        guard case let .symbol(names, variable) = ref else { return nil }
        let tone = (color.components ?? []).map { String(Int(($0 * 255).rounded())) }.joined(separator: ".")
        for name in names {
            if missing.contains(name) { continue }
            let key = "\(name)|\(variable.map { String(Int(($0 * 100).rounded())) } ?? "")|\(tone)|\(scale)|\(pointSize)|\(inner == nil ? "" : "in")"
            if let hit = cache[key] { return hit }
            guard let made = draw(name, variable: variable, color: color, scale: scale, pointSize: pointSize, inner: inner) else {
                missing.insert(name)
                continue
            }
            cache[key] = made
            return made
        }
        return nil
    }

    private static func draw(_ name: String, variable: Double?, color: CGColor, scale: CGFloat, pointSize: CGFloat, inner: CGColor?) -> IconArt? {
        let base = variable.map { NSImage(systemSymbolName: name, variableValue: $0, accessibilityDescription: nil) } ?? NSImage(systemSymbolName: name, accessibilityDescription: nil)
        let shape = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight, scale: .medium)
        let tone = NSColor(cgColor: color) ?? .white
        let paint = IconPainter.contained(name)
            ? NSImage.SymbolConfiguration(paletteColors: [inner.flatMap { NSColor(cgColor: $0) } ?? NSColor(srgbRed: 0.03, green: 0.03, blue: 0.055, alpha: 1), tone])
            : NSImage.SymbolConfiguration(hierarchicalColor: tone)
        guard let img = base?.withSymbolConfiguration(shape.applying(paint)), img.size.width > 0, img.size.height > 0 else { return nil }
        let pw = Int((img.size.width * scale).rounded(.up))
        let ph = Int((img.size.height * scale).rounded(.up))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pw, pixelsHigh: ph, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                         isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        let size = CGSize(width: CGFloat(pw) / scale, height: CGFloat(ph) / scale)
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        img.draw(in: NSRect(origin: .zero, size: img.size), from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        guard let cg = rep.cgImage else { return nil }
        var align = img.alignmentRect
        if align.width <= 0 || align.height <= 0 { align = CGRect(origin: .zero, size: img.size) }
        return IconArt(image: cg, size: size, align: align, name: name)
    }

    static func layer(_ art: IconArt, scale: CGFloat) -> CALayer {
        let l = CALayer()
        l.anchorPoint = .zero
        l.bounds = CGRect(origin: .zero, size: art.size)
        l.contents = art.image
        l.contentsScale = scale
        l.contentsGravity = .resize
        l.magnificationFilter = .nearest
        l.minificationFilter = .nearest
        return l
    }

    static func preview(_ raw: String, size: CGFloat = 14) -> NSImage? {
        guard case let .symbol(names, _)? = Icons.ref(raw) else { return nil }
        for n in names {
            if let i = NSImage(systemSymbolName: n, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: size, weight: .medium)) { return i }
        }
        return nil
    }

    static func symbolName(_ spec: IconSpec?) -> String? {
        guard case let .symbol(names, _)? = spec else { return nil }
        return names.first { exists($0) }
    }

    static func menuImage(_ spec: IconSpec?, size: CGFloat = 13) -> NSImage? {
        guard let name = symbolName(spec) else { return nil }
        let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: size, weight: .medium))
        img?.isTemplate = true
        return img
    }

    static func menuSymbol(_ name: String, size: CGFloat = 13) -> NSImage? {
        let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: size, weight: .medium))
        img?.isTemplate = true
        return img
    }
}
