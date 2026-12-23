import Foundation

struct Ink: Hashable {
    var r: Double, g: Double, b: Double, a: Double = 1
    init(_ hex: UInt32, _ a: Double = 1) {
        r = Double((hex >> 16) & 255) / 255; g = Double((hex >> 8) & 255) / 255; b = Double(hex & 255) / 255; self.a = a
    }
    static let black = Ink(0x20243A), grey = Ink(0x8A8F9C), light = Ink(0xD8DBE0), red = Ink(0xE0402F), blue = Ink(0x2C6FBB), white = Ink(0xFFFFFF)
}

/// Drawing commands in millimetres. The app draws them into a PDF or on screen, the tests into SVG.
enum InkItem {
    enum Align { case left, center, right }
    case path([V2], closed: Bool, fill: Ink?, stroke: Ink?, width: Double, dash: [Double])
    /// `size` is the font size in mm; `width` wraps the text; `at` is the top left (or top centre / right) of the block.
    case text(String, at: V2, size: Double, bold: Bool, ink: Ink, align: Align, width: Double?, angle: Double, display: Bool)
    case image(String, Box2)
    case clip(Box2, [InkItem])

    static func line(_ a: V2, _ b: V2, _ ink: Ink, _ w: Double, dash: [Double] = []) -> InkItem {
        .path([a, b], closed: false, fill: nil, stroke: ink, width: w, dash: dash)
    }
    static func box(_ b: Box2, fill: Ink? = nil, stroke: Ink? = nil, width: Double = 0.3, dash: [Double] = []) -> InkItem {
        .path([V2(b.minX, b.minY), V2(b.maxX, b.minY), V2(b.maxX, b.maxY), V2(b.minX, b.maxY)], closed: true, fill: fill, stroke: stroke, width: width, dash: dash)
    }
    static func label(_ s: String, _ at: V2, _ size: Double, bold: Bool = false, _ ink: Ink = .black, _ align: Align = .left, width: Double? = nil, angle: Double = 0, display: Bool = false) -> InkItem {
        .text(s, at: at, size: size, bold: bold, ink: ink, align: align, width: width, angle: angle, display: display)
    }

    func shifted(_ d: V2, scale k: Double = 1) -> InkItem {
        switch self {
        case let .path(p, c, f, s, w, dash): return .path(p.map { $0 * k + d }, closed: c, fill: f, stroke: s, width: w, dash: dash)
        case let .text(t, at, size, b, i, al, w, ang, disp): return .text(t, at: at * k + d, size: size, bold: b, ink: i, align: al, width: w, angle: ang, display: disp)
        case let .image(n, b): return .image(n, Box2(b.minX * k + d.x, b.minY * k + d.y, b.maxX * k + d.x, b.maxY * k + d.y))
        case let .clip(b, items): return .clip(Box2(b.minX * k + d.x, b.minY * k + d.y, b.maxX * k + d.x, b.maxY * k + d.y), items.map { $0.shifted(d, scale: k) })
        }
    }
}

struct InkPage { var w: Double, h: Double; var items: [InkItem] }

enum Units: String, Codable, CaseIterable {
    case cm, inch

    /// "42.5 cm" or "16 3/4″".
    func text(_ mm: Double, comma: Bool = false, unit: Bool = true) -> String {
        switch self {
        case .cm:
            if unit, mm > 0, mm < 9.5 { return "\(Int(mm.rounded())) mm" }
            let v = (mm).rounded() / 10
            var s = v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
            if comma { s = s.replacingOccurrences(of: ".", with: ",") }
            return unit ? s + " cm" : s
        case .inch:
            let e = Int((mm / 25.4 * 8).rounded()), whole = e / 8
            var num = e % 8, den = 8
            while num > 0 && num % 2 == 0 { num /= 2; den /= 2 }
            let s = num == 0 ? "\(whole)" : (whole > 0 ? "\(whole) \(num)/\(den)" : "\(num)/\(den)")
            return unit ? s + "″" : s
        }
    }

    /// The step the size sliders move in.
    var tick: Double { self == .cm ? 5 : 25.4 / 4 }
    func snap(_ mm: Double) -> Double { (mm / tick).rounded() * tick }

    /// Fabric length to buy, rounded up: 5 cm steps or eighths of a yard.
    func fabric(_ mm: Double, comma: Bool = false) -> String {
        switch self {
        case .cm:
            let m = (mm / 50).rounded(.up) * 50
            return m < 1000 ? "\(Int(m / 10)) cm" : { let s = String(format: "%.2f m", m / 1000); return comma ? s.replacingOccurrences(of: ".", with: ",") : s }()
        case .inch:
            let e = Int((mm / 914.4 * 8).rounded(.up)), whole = e / 8
            var num = e % 8, den = 8
            while num > 0 && num % 2 == 0 { num /= 2; den /= 2 }
            return (num == 0 ? "\(whole)" : (whole > 0 ? "\(whole) \(num)/\(den)" : "\(num)/\(den)")) + " yd"
        }
    }
}

enum SVG {
    static func esc(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;") }
    private static func n(_ v: Double) -> String { String(format: "%.3f", v) }
    private static func css(_ i: Ink) -> String { String(format: "#%02x%02x%02x", Int((i.r * 255).rounded()), Int((i.g * 255).rounded()), Int((i.b * 255).rounded())) }

    static func render(_ item: InkItem, wrap: (String, Double, Bool, Double) -> [String] = { s, _, _, _ in [s] }) -> String {
        switch item {
        case let .path(p, closed, fill, stroke, w, dash):
            var d = ""
            for (i, q) in p.enumerated() { d += (i == 0 ? "M" : "L") + n(q.x) + " " + n(q.y) }
            if closed { d += "Z" }
            var a = "fill=\"\(fill.map(css) ?? "none")\""
            if let f = fill, f.a < 1 { a += " fill-opacity=\"\(n(f.a))\"" }
            if let s = stroke { a += " stroke=\"\(css(s))\" stroke-width=\"\(n(w))\" stroke-linejoin=\"round\""; if s.a < 1 { a += " stroke-opacity=\"\(n(s.a))\"" } }
            if !dash.isEmpty { a += " stroke-dasharray=\"\(dash.map(n).joined(separator: " "))\"" }
            return "<path d=\"\(d)\" \(a)/>"
        case let .text(t, at, size, bold, ink, align, width, angle, display):
            let anchor = align == .left ? "start" : (align == .center ? "middle" : "end")
            let lines = width.map { wrap(t, size, bold, $0) } ?? [t]
            let rot = angle == 0 ? "" : " transform=\"rotate(\(n(angle)) \(n(at.x)) \(n(at.y)))\""
            let family = display ? "Bagsmith Display" : "Inter, Helvetica, Arial, sans-serif"
            return lines.enumerated().map { (i: Int, l: String) -> String in
                let y: Double = at.y + size * (0.95 + 1.3 * Double(i))
                return "<text x=\"\(n(at.x))\" y=\"\(n(y))\" font-size=\"\(n(size))\" font-family=\"\(family)\" font-weight=\"\(bold ? 700 : 400)\" fill=\"\(css(ink))\" text-anchor=\"\(anchor)\"\(rot)>\(esc(l))</text>"
            }.joined(separator: "\n")
        case let .image(_, b): return "<rect x=\"\(n(b.minX))\" y=\"\(n(b.minY))\" width=\"\(n(b.w))\" height=\"\(n(b.h))\" fill=\"#e9ebe6\"/>"
        case let .clip(b, items):
            let sum: Double = b.minX * 7 + b.minY * 131, more: Double = b.w * 1009 + b.h * 77
            let id = "c\(abs(Int(sum + more)))"
            return "<clipPath id=\"\(id)\"><rect x=\"\(n(b.minX))\" y=\"\(n(b.minY))\" width=\"\(n(b.w))\" height=\"\(n(b.h))\"/></clipPath><g clip-path=\"url(#\(id))\">" + items.map { render($0, wrap: wrap) }.joined(separator: "\n") + "</g>"
        }
    }

    static func page(_ p: InkPage, wrap: @escaping (String, Double, Bool, Double) -> [String]) -> String {
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(n(p.w))mm\" height=\"\(n(p.h))mm\" viewBox=\"0 0 \(n(p.w)) \(n(p.h))\"><rect width=\"100%\" height=\"100%\" fill=\"#fff\"/>\n" + p.items.map { render($0, wrap: wrap) }.joined(separator: "\n") + "\n</svg>"
    }
}
