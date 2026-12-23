import SwiftUI
import UIKit

enum Weave: String, Codable, CaseIterable { case plain, stripe, wide, gingham, dots, check, petals, leaves, terrazzo, denim }

struct FabricChoice: Codable, Hashable {
    var weave: Weave
    var tint: Int
    /// File name of the user's own fabric photo and how wide the pictured piece is, in mm.
    var photo: String?
    var photoWidth: Double = 300
    init(_ w: Weave, _ t: Int) { weave = w; tint = t }

    var base: Ink { photo == nil ? Tints.all[min(max(tint, 0), Tints.all.count - 1)].base : Ink(0xD9DCD3) }
}

struct Tint { var base: Ink, print: Ink, third: Ink }
enum Tints {
    static let all: [Tint] = [
        Tint(base: Ink(0xF6F2E7), print: Ink(0x263A6B), third: Ink(0xD6492F)),
        Tint(base: Ink(0xF6F2E7), print: Ink(0xD6492F), third: Ink(0xEFB02C)),
        Tint(base: Ink(0xEDB02B), print: Ink(0xFBF4E0), third: Ink(0xD6492F)),
        Tint(base: Ink(0xD5503A), print: Ink(0xFBE9E0), third: Ink(0xF4BE4A)),
        Tint(base: Ink(0xEE9DB4), print: Ink(0xFFF4F4), third: Ink(0xC93A4B)),
        Tint(base: Ink(0x23827B), print: Ink(0xE9F3EC), third: Ink(0xF2B632)),
        Tint(base: Ink(0x9CCAE4), print: Ink(0xFFFFFF), third: Ink(0x28518C)),
        Tint(base: Ink(0x2E4377), print: Ink(0xF1F1EC), third: Ink(0xEE9DB4)),
        Tint(base: Ink(0x3F7356), print: Ink(0xEFF0DC), third: Ink(0xF19CB6)),
        Tint(base: Ink(0x34363E), print: Ink(0xE9E7E0), third: Ink(0xE8A93A)),
        // canvas and leather
        Tint(base: Ink(0xF3EEE2), print: Ink(0x1F2C4A), third: Ink(0xB4552D)),
        Tint(base: Ink(0xC39A6B), print: Ink(0xF5EDDF), third: Ink(0x5B3A22)),
        Tint(base: Ink(0xA4602F), print: Ink(0xF3E3D0), third: Ink(0x2A2320)),
        Tint(base: Ink(0x6C2631), print: Ink(0xEBD3C6), third: Ink(0xC9A25E)),
        Tint(base: Ink(0x20483D), print: Ink(0xE6E4D3), third: Ink(0xC9A25E)),
        Tint(base: Ink(0x1F2A44), print: Ink(0xE9E4D8), third: Ink(0xC46A3A)),
        Tint(base: Ink(0xCFC5B5), print: Ink(0x6B5E50), third: Ink(0xFFFFFF)),
        Tint(base: Ink(0xE4C9BA), print: Ink(0x8C4436), third: Ink(0xFFFFFF)),
        Tint(base: Ink(0xA9B59C), print: Ink(0xF4F1E6), third: Ink(0x3E5140)),
        Tint(base: Ink(0xD8692A), print: Ink(0xFBEBDD), third: Ink(0x3A241A)),
    ]
    /// How they are laid out in the shop. Saved bags keep their number.
    static let shelf = Array(10..<20) + Array(0..<10)
}

/// Draws fabrics as repeating tiles whose size in millimetres is known, so prints appear at true scale.
enum FabricArt {
    struct Tile { let image: UIImage; let mm: CGSize; let mirrored: Bool }
    private static let cache = NSCache<NSString, Box>()
    private final class Box { let t: Tile; init(_ t: Tile) { self.t = t } }

    static var folder: URL {
        let u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("fabrics")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    static func tile(_ f: FabricChoice) -> Tile {
        if let name = f.photo, let img = UIImage(contentsOfFile: folder.appendingPathComponent(name).path) {
            return Tile(image: img, mm: CGSize(width: f.photoWidth, height: f.photoWidth * img.size.height / max(img.size.width, 1)), mirrored: true)
        }
        let key = "\(f.weave.rawValue)-\(f.tint)" as NSString
        if let b = cache.object(forKey: key) { return b.t }
        let t = draw(f)
        cache.setObject(Box(t), forKey: key)
        return t
    }

    static func light(_ c: Ink) -> Double { c.r * 0.3 + c.g * 0.59 + c.b * 0.11 }
    /// How different two colours look, 0...1.
    static func apart(_ a: Ink, _ b: Ink) -> Double {
        let r: Double = a.r - b.r, g: Double = a.g - b.g, l: Double = a.b - b.b
        return ((r * r * 0.9 + g * g * 1.5 + l * l * 0.6) / 3).squareRoot()
    }
    /// The wrong side of a fabric: paler, or a little darker when the fabric is pale itself.
    private static func fade(_ c: Ink) -> (to: Ink, by: Double) { light(c) > 0.78 ? (Ink(0xA9A294), 0.42) : (Ink(0xFFFFFF), 0.6) }
    static func back(_ c: Ink) -> Ink { let f = fade(c); return Ink.mix(c, f.to, f.by) }
    static func wrong(_ f: FabricChoice) -> Tile {
        let key = "wrong-\(f.photo ?? f.weave.rawValue)-\(f.tint)-\(f.photoWidth)" as NSString
        if let b = cache.object(forKey: key) { return b.t }
        let t = tile(f), veil = fade(f.base), side = min(1024, max(t.image.size.width, t.image.size.height) * t.image.scale)
        let k = side / max(t.image.size.width, t.image.size.height), size = CGSize(width: t.image.size.width * k, height: t.image.size.height * k)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1; fmt.opaque = true
        let img = UIGraphicsImageRenderer(size: size, format: fmt).image { r in
            t.image.draw(in: CGRect(origin: .zero, size: size))
            r.cgContext.setFillColor(veil.to.ui.withAlphaComponent(veil.by).cgColor)
            r.cgContext.fill(CGRect(origin: .zero, size: size))
        }
        let out = Tile(image: img, mm: t.mm, mirrored: t.mirrored)
        cache.setObject(Box(out), forKey: key)
        return out
    }

    private static func draw(_ f: FabricChoice) -> Tile {
        let c = Tints.all[min(max(f.tint, 0), Tints.all.count - 1)]
        let mm: CGFloat
        switch f.weave { case .plain, .denim: mm = 40; case .stripe: mm = 48; case .wide: mm = 80; case .gingham: mm = 48; case .dots: mm = 44; case .check: mm = 60; case .petals: mm = 90; case .leaves: mm = 80; case .terrazzo: mm = 100 }
        let px: CGFloat = 1024, k = px / mm
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1; fmt.opaque = true
        let img = UIGraphicsImageRenderer(size: CGSize(width: px, height: px), format: fmt).image { r in
            let g = r.cgContext
            g.scaleBy(x: k, y: k)
            func fill(_ i: Ink, _ a: CGFloat = 1) { g.setFillColor(i.ui.withAlphaComponent(a).cgColor) }
            fill(c.base); g.fill(CGRect(x: 0, y: 0, width: mm, height: mm))
            fill(c.print)
            /// Repeats a motif across the tile's edges so the pattern joins up.
            func wrapped(_ x: CGFloat, _ y: CGFloat, _ reach: CGFloat, _ d: () -> Void) {
                for dx in [-mm, 0, mm] { for dy in [-mm, 0, mm] where x + dx > -reach && x + dx < mm + reach && y + dy > -reach && y + dy < mm + reach {
                    g.saveGState(); g.translateBy(x: x + dx, y: y + dy); d(); g.restoreGState()
                } }
            }
            var rnd = Seeded(UInt64(f.weave.hashOrder * 97 + 5))
            func n(_ a: Double, _ b: Double) -> CGFloat { CGFloat(rnd.range(a, b)) }
            switch f.weave {
            case .plain: break
            case .denim:
                g.setLineWidth(0.35); g.setStrokeColor(c.print.ui.withAlphaComponent(0.22).cgColor)
                for i in stride(from: -mm, to: mm, by: 1) { g.move(to: CGPoint(x: i, y: mm)); g.addLine(to: CGPoint(x: i + mm, y: 0)) }
                g.strokePath()
            case .stripe: for i in 0..<4 { g.fill(CGRect(x: CGFloat(i) * 12 + 1.5, y: 0, width: 4, height: mm)) }
            case .wide: for i in 0..<2 { g.fill(CGRect(x: CGFloat(i) * 40 + 10, y: 0, width: 20, height: mm)) }
            case .gingham:
                fill(c.print, 0.5)
                for i in 0..<4 { g.fill(CGRect(x: CGFloat(i) * 12, y: 0, width: 6, height: mm)); g.fill(CGRect(x: 0, y: CGFloat(i) * 12, width: mm, height: 6)) }
            case .dots: for (x, y) in [(11, 11), (33, 11), (0, 0), (22, 0), (0, 22), (22, 22), (11, 33), (33, 33)] as [(CGFloat, CGFloat)] { wrapped(x, y, 5) { g.fillEllipse(in: CGRect(x: -3, y: -3, width: 6, height: 6)) } }
            case .check:
                for i in 0..<2 { let o = CGFloat(i) * 30
                    fill(c.print, 0.85); g.fill(CGRect(x: o + 6, y: 0, width: 1.6, height: mm)); g.fill(CGRect(x: 0, y: o + 6, width: mm, height: 1.6))
                    fill(c.third, 0.85); g.fill(CGRect(x: o + 21, y: 0, width: 1.6, height: mm)); g.fill(CGRect(x: 0, y: o + 21, width: mm, height: 1.6))
                }
            case .petals:
                for (i, p) in [(16, 18), (58, 10), (36, 46), (78, 42), (14, 72), (58, 76)].enumerated() {
                    let s = n(0.85, 1.25), a = n(0, 6), alt = i % 3 == 1
                    wrapped(CGFloat(p.0), CGFloat(p.1), 14) {
                        g.rotate(by: a); g.scaleBy(x: s, y: s)
                        fill(alt ? c.third : c.print)
                        for j in 0..<6 { g.saveGState(); g.rotate(by: CGFloat(j) * .pi / 3); g.fillEllipse(in: CGRect(x: -2.6, y: -8.6, width: 5.2, height: 7.4)); g.restoreGState() }
                        fill(alt ? c.print : c.third); g.fillEllipse(in: CGRect(x: -2.1, y: -2.1, width: 4.2, height: 4.2))
                    }
                }
                fill(c.print, 0.9)
                for p in [(37, 22), (80, 66), (36, 84), (6, 44), (84, 14), (60, 56)] as [(CGFloat, CGFloat)] { wrapped(p.0, p.1, 3) { g.fillEllipse(in: CGRect(x: -1.2, y: -1.2, width: 2.4, height: 2.4)) } }
            case .leaves:
                for (i, p) in [(20, 20), (60, 20), (40, 60), (0, 60)].enumerated() {
                    wrapped(CGFloat(p.0), CGFloat(p.1), 24) {
                        g.rotate(by: i % 2 == 0 ? 0.5 : -0.6)
                        g.setStrokeColor(c.print.ui.cgColor); g.setLineWidth(0.7); g.move(to: CGPoint(x: 0, y: 17)); g.addLine(to: CGPoint(x: 0, y: -14)); g.strokePath()
                        for j in 0..<5 { for side in [-1.0, 1.0] as [CGFloat] {
                            g.saveGState(); g.translateBy(x: 0, y: 11 - CGFloat(j) * 5.6); g.rotate(by: side * 0.95)
                            fill(j == 4 ? c.third : c.print)
                            let q = CGMutablePath(); q.move(to: .zero); q.addQuadCurve(to: CGPoint(x: 0, y: -9.5), control: CGPoint(x: 4, y: -5)); q.addQuadCurve(to: .zero, control: CGPoint(x: -4, y: -5))
                            g.addPath(q); g.fillPath(); g.restoreGState()
                        } }
                    }
                }
            case .terrazzo:
                for i in 0..<34 {
                    let x = n(0, 100), y = n(0, 100), r = n(2, 6.5)
                    let pts: [CGPoint] = (0..<6).map { j in let a = CGFloat(j) / 6 * 2 * .pi, q = r * n(0.6, 1.1); return CGPoint(x: cos(a) * q, y: sin(a) * q * 0.8) }
                    let col = [c.print, c.third, Ink.mix(c.print, c.base, 0.5)][i % 3]
                    wrapped(x, y, 8) { fill(col); g.addLines(between: pts); g.closePath(); g.fillPath() }
                }
            }
            // threads
            g.setLineWidth(0.16)
            g.setStrokeColor(UIColor(white: 0, alpha: 0.07).cgColor)
            for i in stride(from: 0, to: mm, by: 0.5) { g.move(to: CGPoint(x: i, y: 0)); g.addLine(to: CGPoint(x: i, y: mm)) }
            g.strokePath()
            g.setStrokeColor(UIColor(white: 1, alpha: 0.10).cgColor)
            for i in stride(from: 0.25, to: mm, by: 0.5) { g.move(to: CGPoint(x: 0, y: i)); g.addLine(to: CGPoint(x: mm, y: i)) }
            g.strokePath()
        }
        return Tile(image: img, mm: CGSize(width: mm, height: mm), mirrored: false)
    }

    /// Average colour family for drawings on paper.
    static func bookColors(_ d: Design) -> BookColors {
        BookColors(outer: d.outer.base, lining: d.lining.base, accent: Ink(0xB4552D))
    }
}

extension Weave { var hashOrder: Int { Weave.allCases.firstIndex(of: self) ?? 0 } }

/// A sample of a fabric.
struct Swatch: View {
    var fabric: FabricChoice
    var size: CGFloat = 60
    var on = false
    /// Points per millimetre in the swatch.
    var scale: CGFloat = 1.5
    var body: some View {
        let t = FabricArt.tile(fabric), s = fabric.photo == nil ? t.mm.width * scale / t.image.size.width : size / t.image.size.width
        RoundedRectangle(cornerRadius: Corner.control, style: .continuous)
            .fill(ImagePaint(image: Image(uiImage: t.image), scale: s))
            .overlay { RoundedRectangle(cornerRadius: Corner.control, style: .continuous).strokeBorder(Theme.ink.opacity(0.08), lineWidth: 1) }
            .frame(width: size, height: size)
            .padding(4)
            .overlay { RoundedRectangle(cornerRadius: Corner.control + 4, style: .continuous).strokeBorder(Theme.ink, lineWidth: on ? 1.6 : 0) }
            .scaleEffect(on ? 1 : 0.94)
            .animation(Theme.snappy, value: on)
    }
}
