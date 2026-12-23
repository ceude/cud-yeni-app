import Foundation

/// A bag on its way from flat to finished: where every point of every piece is, upright, base at the bottom,
/// front towards +z, right side out. `open` runs from lying flat (0) to its full shape (1).
struct BagBody {
    enum Kind { case box, wedge, brick, pillow, sleeve, drum, satchel, roll }
    let bag: BagPattern, kind: Kind
    /// Pieces that make up one layer, with their copies (0 front, 1 back).
    let parts: [(id: PieceID, copy: Int)]
    let tall: Double
    private let s: BagSpec
    let gap: Double     // length of the turning opening

    init(_ bag: BagPattern, gap: Double = 120) {
        self.bag = bag; s = bag.spec; self.gap = gap
        let deep = s.d / 2
        switch s.pattern {
        case .tote, .drawstring, .basket:
            kind = deep < 1 ? .pillow : .box; parts = [(.panel, 0), (.panel, 1)]; tall = s.h + (s.pattern == .basket ? s.extra : 0)
        case .pouch: kind = .pillow; parts = [(.panel, 0), (.panel, 1)]; tall = s.h - Drafter.zipGap / 2
        case .gym: kind = .pillow; parts = [(.panel, 0), (.panel, 1)]; tall = s.h
        case .cosmetic: kind = .wedge; parts = [(.panel, 0), (.panel, 1)]; tall = s.h
        case .boxy: kind = .brick; parts = [(.panel, 0), (.panel, 1)]; tall = s.h
        case .sleeve: kind = .sleeve; parts = [(.front, 0), (.back, 1)]; tall = Drafter.sleeveSize(s).h
        case .bucket: kind = .drum; tall = s.h; parts = (bag.piece(.side)?.quantity[.outer] ?? 1) == 2 ? [(.side, 0), (.side, 1), (.base, 0)] : [(.side, 0), (.base, 0)]
        case .crossbody: kind = .satchel; parts = [(.panel, 0), (.panel, 1), (.gusset, 0)]; tall = s.h
        case .barrel: kind = .roll; parts = [(.body, 0), (.end, 0), (.end, 1)]; tall = s.h
        }
    }

    var wide: Double { switch kind { case .sleeve: return Drafter.sleeveSize(s).w; case .drum: return s.w; default: return s.w } }
    var c: Double { s.d / 2 }

    /// Lines the cloth folds along, so the mesh has edges there.
    func breaks(_ id: PieceID) -> (xs: [Double], ys: [Double], splits: [(V2, V2)]) {
        switch (kind, id) {
        case (.box, _): return ([0, c, c + s.w, s.w + 2 * c, s.w / 2 + c], [0, tall, tall + c], [])
        case (.wedge, _):
            let h = bag.piece(.panel)!.corner, lean = Box2(bag.piece(.panel)!.stitch).maxY - h, len = s.w + 2 * c, a = V2(c, lean).unit
            // three lines close together make a clean crease
            let creases = [-3.0, 0, 3].flatMap { k in [(V2(k, 0), V2(a.y, -a.x)), (V2(len - k, 0), V2(-a.y, -a.x))] }
            return ([0, c, c + s.w, len], [0, lean, lean + c], creases)
        case (.brick, _):
            let e = s.h / 2, t = s.w + s.h, half = (s.d - Drafter.zipGap) / 2
            return ([0, e, t - e, t], [0, half, half + e, half + s.h, half + s.h + s.d / 2], [])
        case (.satchel, .gusset):
            let run = Solids.uLength(w: s.w, h: s.h, r: min(s.w, s.h) * 0.22)
            return ([0, run], [0, s.d], [])
        case (.sleeve, _): return ([0, wide], [id == .back ? s.extra : 0], [])
        case (.drum, .side): return ([0, Box2(bag.piece(.side)!.stitch).maxX], [0, s.h], [])
        default: return ([], [0], [])
        }
    }

    /// Two folds meeting in a corner with the square cut out: `u` and `v` are the distances beyond each fold.
    private func corner(_ u: Double, _ v: Double, _ c: Double, _ a: Double) -> (du: Double, dv: Double, dn: Double) {
        func strip(_ x: Double) -> (Double, Double) { (min(x, c) * cos(a) + max(0, x - c), min(x, c) * sin(a)) }
        if u <= 0 && v <= 0 { return (u, v, 0) }
        let k = Ease.smooth(a / (Double.pi / 2)), q = 0.7071
        if v <= 0 { let r = strip(u); return (r.0, v, r.1) }
        if u <= 0 { let r = strip(v); return (u, r.0, r.1) }
        // seam allowances of the corner: they end up as one fin pointing outwards
        // (its two layers lie next to each other, not in each other)
        let side = 0.5 * k * min(1, min(u, v) / 2)
        if u >= v { let r = strip(u); return (r.0 + v * q * k + side, v * Ease.mix(1, q, k) - side, r.1) }
        let r = strip(v)
        return (u * Ease.mix(1, q, k) - side, r.0 + u * q * k + side, r.1)
    }

    /// `slit` opens the turning gap by that many millimetres.
    func at(_ id: PieceID, _ copy: Int, _ q: V2, _ open: Double, slit: Double = 0) -> V3 {
        var p = half(id, copy, q, open, slit)
        // two seam allowances lying on each other are still two layers
        switch kind {
        case .box, .wedge, .pillow, .sleeve: p.z += id == .back ? -0.7 : 0.7
        default: break
        }
        if copy == 1 && kind != .roll && kind != .drum && kind != .sleeve { p = V3(-p.x, p.y, -p.z) }
        return p
    }

    /// Moved towards the middle by `d` millimetres: a layer that sits inside another one.
    func shrink(_ v: V3, _ d: Double) -> V3 {
        if kind == .drum { let k = 1 - d / max(s.w / 2, 1); return V3(v.x * k, v.y, v.z * k) }
        func f(_ a: Double, _ least: Double) -> Double { let m = abs(a); return (a < 0 ? -1 : 1) * max(m - d, m * least) }
        return V3(f(v.x, 0.9), v.y, f(v.z, kind == .brick ? 0.8 : 0.35))
    }

    private func mouth(_ x: Double, _ slit: Double) -> Double { let k = 1 - (2 * x / gap) * (2 * x / gap); return k > 0 ? slit * k : 0 }

    private func half(_ id: PieceID, _ copy: Int, _ q: V2, _ open: Double, _ slit: Double) -> V3 {
        let angle = open * Double.pi / 2
        switch kind {
        case .box:
            let zf = c * sin(angle), x = q.x - c - s.w / 2, side: Double = x < 0 ? -1 : 1
            let r = corner(abs(x) - s.w / 2, q.y - tall, c, angle)
            var z = zf - r.dn
            if q.y > tall + c * 0.55 { z += mouth(x, slit) }
            return V3(side * (s.w / 2 + r.du), -r.dv, z)
        case .wedge:
            let lean = Box2(bag.piece(.panel)!.stitch).maxY - c, zf = c * sin(angle), sn = zf / lean, cs = (1 - sn * sn).squareRoot(), top = lean * cs
            let x = q.x - c - s.w / 2, side: Double = x < 0 ? -1 : 1, u = abs(x) - s.w / 2
            if q.y > lean {
                let v = q.y - lean, r = corner(max(u, 0), v, c, angle)
                var z = zf - r.dn
                if v > c * 0.55 { z += mouth(x, slit) }
                return V3(side * (min(abs(x), s.w / 2) + max(0, r.du)), -r.dv, z)
            }
            let edge = c * (1 - max(0, q.y) / lean)      // beyond this the side triangle starts
            if u <= edge { return V3(x, top - q.y * cs, q.y * sn) }
            // triangle (0,0) (c,H) (0,H), folded back to the side seam
            let h1 = max(0, q.y) / lean, room = max(c * h1, 1e-6), f = min(1, (u - edge) / room), over = max(0, u - edge - room)
            let foot = c * cos(angle), low = top - (lean * lean - (c - foot) * (c - foot)).squareRoot()
            let a = V3(s.w / 2 + edge, top - q.y * cs, q.y * sn)
            let b = V3(s.w / 2 + c + (foot - c) * h1, top + (low - top) * h1, 0)
            let p = V3.lerp(a, b, f)
            return V3(side * (p.x + over), p.y, p.z)
        case .brick:
            let e = s.h / 2, t = s.w + s.h, z0 = Drafter.zipGap / 2, half = (s.d - Drafter.zipGap) / 2
            let x = q.x - t / 2, side: Double = x < 0 ? -1 : 1, upper = q.y < half + e
            let v = upper ? q.y - half : half + s.h - q.y
            let r = corner(abs(x) - s.w / 2, v, e, angle)
            let y = e * sin(angle) - r.dn
            var z = z0 + half + r.dv
            if !upper { z -= z0 }          // the bottom is closed by a seam, the top by the zip
            if !upper && v < 0 { z = s.d / 2 + v + mouth(x, slit) * (v < -s.d / 2 + 2 || q.y > half + s.h + s.d * 0.3 ? 1 : 0) } else if !upper { z += z0 }
            return V3(side * (s.w / 2 + r.du), e * sin(angle) + (upper ? y + 0.7 : -y - 0.7), z)
        case .pillow:
            let w = s.w, u = min(1, max(0, q.x / w)), v = min(1, max(0, q.y / tall)), closed = s.pattern == .pouch
            let bulge: Double = min(w, tall) * 0.13 * open
            let across: Double = pow(max(0, 4 * u * (1 - u)), 0.6), along: Double = closed ? pow(max(0, 4 * v * (1 - v)), 0.6) : pow(max(0, 1 - v * v * v), 0.7)
            var z: Double = bulge * across * along
            if v > 0.97 { z += mouth(q.x - w / 2, slit) }
            return V3(q.x - w / 2, tall - q.y, z)
        case .sleeve:
            let (w, h) = Drafter.sleeveSize(s), f = s.extra, front = id == .front
            let y = front ? q.y : q.y - f, u = min(1, max(0, q.x / w)), v = min(1, max(0, y / h))
            var z: Double = (s.d / 2 + 4) * open * pow(max(0, 4 * u * (1 - u)), 0.4) * pow(max(0, 1 - v * v * v * v), 0.4)
            if y < 0 { z *= max(0, 1 + y / 40) }
            if v > 0.97 { z += mouth(q.x - w / 2, slit) }
            return front ? V3(q.x - w / 2, h - y, z) : V3(w / 2 - q.x, h - y, -z)
        case .drum:
            let r = s.w / 2
            if id == .base {
                let x = q.x - r, y = q.y - r   // the notch at the top of the disc meets the left side seam
                // its seam allowance lies on that of the side
                let far = max((x * x + y * y).squareRoot(), 1e-6), d = max(0, far - r) * open, k = (far - 0.3 * d) / far
                return V3(y * k, -0.35 * d, x * k)
            }
            let len = Box2(bag.piece(.side)!.stitch).maxX, two = parts.count == 3, l2 = two ? len : len / 2
            let back = two ? copy == 1 : q.x > l2, x = two ? q.x : (back ? q.x - l2 : q.x)
            let beta = max(0.002, open * Double.pi / 2), big = l2 / (2 * beta), ang = 2 * beta * (min(1, max(0, x / l2)) - 0.5)
            let over = x < 0 ? x : max(0, x - l2)
            // the two sides never touch: lying flat they are two layers, open only the seam allowances are
            let apart = max(0.9 * (1 - open), 0.7 * min(1, abs(over) / 2))
            var p = V3(big * sin(ang) + over, s.h - q.y, big * (cos(ang) - cos(beta)) + apart)
            if q.y > s.h { // the lower seam allowance turns outwards
                let d = q.y - s.h, k = 1 + d * 0.7 * open / max(r, 1)
                p = V3(p.x * k, -d * Ease.mix(1, 0.35, open), p.z * k)
            }
            return back ? V3(-p.x, p.y, -p.z) : p
        case .satchel:
            let w = s.w, h = s.h, r = min(w, h) * 0.22
            if id == .gusset {
                let o = BagBody.edge(q.x, w: w, h: h, r: r), v = min(s.d - 0.7, max(0.7, q.y)), out = max(0, -q.y, q.y - s.d)
                return V3(o.p.x + o.n.x * out - w / 2, h - o.p.y - o.n.y * out, c - v)
            }
            return V3(q.x - w / 2, h - q.y, c + 0.7)
        case .roll:
            let r = s.h / 2, z = Drafter.zipGap / 2
            if id == .end {
                let right = copy == 0
                return right ? V3(s.w / 2, r + (r - q.y), -(q.x - r)) : V3(-s.w / 2, r + (r - q.y), q.x - r)
            }
            // the round seam allowances flare outwards
            let a = (z + q.y) / r, over = max(0, -q.x, q.x - s.w), far = r + over * 0.95
            return V3(min(s.w, max(0, q.x)) - s.w / 2, r + cos(a) * far, sin(a) * far)
        }
    }

    /// Left side, round corner, bottom, round corner, right side of a U-shaped edge: point and outward direction.
    static func edge(_ s: Double, w: Double, h: Double, r: Double) -> (p: V2, n: V2) {
        let run = Solids.uLength(w: w, h: h, r: r), a = h - r, q = Double.pi * r / 2, b = w - 2 * r
        if s > run / 2 { let m = edge(run - s, w: w, h: h, r: r); return (V2(w - m.p.x, m.p.y), V2(-m.n.x, m.n.y)) }
        if s <= a { return (V2(0, s), V2(-1, 0)) }
        if s <= a + q { let g = (s - a) / r; return (V2(r - cos(g) * r, h - r + sin(g) * r), V2(-cos(g), sin(g))) }
        return (V2(r + min(s - a - q, b), h), V2(0, 1))
    }

    /// Turns a wrong-side-out body into its mirror image.
    static func inside(_ p: V3) -> V3 { V3(-p.x, p.y, p.z) }
}
