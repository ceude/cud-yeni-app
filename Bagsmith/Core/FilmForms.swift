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
    /// Half the distance between front and back at their seams. Without seam allowances the edges have to touch: 0.
    var apart = 0.7

    init(_ bag: BagPattern) {
        self.bag = bag; s = bag.spec; gap = bag.opening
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
        case (.box, _): return ([0, c, c + s.w, s.w + 2 * c, s.w / 2 + c], [0, tall, tall + c], diagonals(tall))
        case (.wedge, _):
            let h = bag.piece(.panel)!.corner, lean = Box2(bag.piece(.panel)!.stitch).maxY - h, len = s.w + 2 * c, a = V2(c, lean).unit
            // three lines close together make a clean crease
            let creases = [-3.0, 0, 3].flatMap { k in [(V2(k, 0), V2(a.y, -a.x)), (V2(len - k, 0), V2(-a.y, -a.x))] }
            return ([0, c, c + s.w, len], [0, lean, lean + c], creases + diagonals(lean))
        case (.brick, _):
            let e = s.h / 2, t = s.w + s.h, half = (s.d - Drafter.zipGap) / 2
            let folds = [-3.0, 0, 3].flatMap { k in [(V2(e, half + k), V2(1, 1).unit), (V2(t - e, half + k), V2(-1, 1).unit), (V2(e, half + s.h + k), V2(-1, 1).unit), (V2(t - e, half + s.h + k), V2(1, 1).unit)] }
            return ([0, e, t - e, t], [0, half, half + e, half + s.h, half + s.h + s.d / 2], folds)
        case (.satchel, .gusset):
            let run = Solids.uLength(w: s.w, h: s.h, r: min(s.w, s.h) * 0.22)
            return ([0, run], [0, s.d], [])
        // flat bags bulge right from the seam: a narrow strip along it follows that
        case (.pillow, _): return ([6, s.w - 6], [0, tall - 6], [])
        case (.sleeve, _): let top = id == .back ? s.extra : 0; return ([0, 6, wide - 6, wide], [top, top + tall - 6], [])
        case (.drum, .side): return ([0, Box2(bag.piece(.side)!.stitch).maxX], [0, s.h], [])
        default: return ([], [0], [])
        }
    }

    /// The lines along which front and back fold when a corner is pulled flat.
    private func diagonals(_ y: Double) -> [(V2, V2)] {
        [-4.0, 0, 4].flatMap { k in [(V2(c, y + k), V2(1, 1).unit), (V2(c + s.w, y + k), V2(-1, 1).unit)] }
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

    /// The angle between the two strips that meet at a corner, for the side of the bag (-1 or 1) and the front (0) or back (1):
    /// a quarter turn in a box, 0 pulled flat.
    typealias Pull = (Double, Int) -> Double

    /// `slit` opens the turning gap by that many millimetres. `spread` lays the allowances of side and bottom seams open:
    /// 0 = still together, 1 = flat on both sides of the seam. `tug` pulls corners flat.
    func at(_ id: PieceID, _ copy: Int, _ q: V2, _ open: Double, slit: Double = 0, spread: Double = 0, tug: Pull? = nil) -> V3 {
        let paired = kind == .box || kind == .wedge || kind == .pillow || kind == .sleeve
        /// Before the back is turned round: two seam allowances lying on each other are still two layers.
        func one(_ q: V2) -> V3 {
            var p = half(id, copy, q, open, slit)
            if paired { p.z += id == .back ? -apart : apart }
            return p
        }
        var p: V3
        if spread > 0, let r = reach(id) {
            // the point on the seam, and how far beyond it the allowance reaches
            let side: Double = q.x < 0 ? -q.x : max(0, q.x - r.x), foot: Double = paired ? max(0, q.y - r.y) : 0
            let e = V2(min(r.x, max(0, q.x)), foot > 0 ? r.y : q.y)
            p = one(e)
            if side > 0 {
                let up: V3 = kind == .brick ? V3(0, q.y < (s.d - Drafter.zipGap) / 2 + s.h / 2 ? 1 : -1, 0) : V3(0, 0, kind == .drum && q.x > 0 ? -1 : 1)
                p = p + laid(p, one(V2(e.x + (q.x < 0 ? 3 : -3), e.y)), V3(p.x < 0 ? -1 : 1, 0, 0), up, side, spread)
            }
            if foot > 0 { p = p + laid(p, one(V2(e.x, e.y - 3)), V3(0, -1, 0), V3(0, 0, 1), foot, spread) }
        } else { p = one(q) }
        if let tug, kind == .box || kind == .wedge || kind == .brick { p = tugged(p, q, copy, tug, spread) }
        if copy == 1 && kind != .roll && kind != .drum && kind != .sleeve { p = V3(-p.x, p.y, -p.z) }
        return p
    }

    /// Where the side seams and the bottom seam run on a piece that has them.
    private func reach(_ id: PieceID) -> V2? {
        switch (kind, id) {
        case (.box, _): return V2(s.w + 2 * c, tall + c)
        case (.wedge, _): return V2(s.w + 2 * c, Box2(bag.piece(.panel)!.stitch).maxY)
        case (.pillow, _): return V2(s.w, tall)
        case (.brick, _): return V2(s.w + s.h, 1e6)
        case (.drum, .side): return V2(Box2(bag.piece(.side)!.stitch).maxX, s.h)
        default: return nil
        }
    }

    /// An allowance turning from straight out (`f`) back over its own side of the seam; `side` is where it lifts to when the cloth is flat.
    private func laid(_ e: V3, _ inner: V3, _ f: V3, _ side: V3, _ d: Double, _ k: Double) -> V3 {
        let t = (inner - e).unit, along = V3.dot(t, f), rest = t - f * along
        let up: V3 = rest.length < 0.05 ? side : rest.unit
        let whole = atan2(max(rest.length, 0.001), along), a = whole * k
        // it lies on the cloth, not in it
        return f * (cos(a) * d + sin(whole) * 0.9 * k) + up * (sin(a) * d - cos(whole) * 0.9 * k)
    }

    /// Half the length of a sewn-across corner.
    var corner: Double { kind == .brick ? s.h / 2 : c }

    /// A corner taken between two fingers: the wall comes down onto the base, the cloth beside them folds along the diagonal.
    /// Further away the bag keeps its shape. In a bag that opens on both sides the front takes the place of the base.
    private func tugged(_ v: V3, _ at: V2, _ copy: Int, _ tug: Pull, _ spread: Double) -> V3 {
        let brick = kind == .brick, k = corner, half = (s.d - Drafter.zipGap) / 2
        let fold: Double = kind == .box ? tall : (brick ? half : Box2(bag.piece(.panel)!.stitch).maxY - c)
        let x: Double = at.x - s.w / 2 - k, side: Double = x < 0 ? -1 : 1, upper = !brick || at.y < half + k
        let mine = copy == 1 ? -side : side, theta = tug(mine, copy), quarter = Double.pi / 2
        // a box that opens has two corners at each end: the cloth between them follows both
        let other = brick ? tug(mine, 1 - copy) : quarter
        if theta > quarter - 1e-4 && other > quarter - 1e-4 { return v }
        let laid = spread > 0, least: Double = laid ? -k : -1e4
        let q = max(s.w / 2 - abs(x), least), p = max(upper ? fold - at.y : at.y - half - s.h, brick ? -1e4 : least)
        let far = (brick ? min(s.w, s.d) : min(s.w, fold)) * 0.94, near = min(k * 1.15, far / 5)
        let lift: Double = laid && abs(x) > s.w / 2 + k ? 0.9 : 0
        if brick {
            var o = v
            if theta <= quarter - 1e-4 {
                let m = Tug.shift(p, q, theta, near: near, far: far, lift: lift)
                o = V3(o.x - side * m.b, o.y + (upper ? m.n : -m.n), o.z - m.a)
            }
            if other <= quarter - 1e-4, s.d - p < far {
                let m = Tug.shift(s.d - p, q, other, near: near, far: far, lift: lift)
                o = V3(o.x - side * m.b, o.y + (upper ? m.n : -m.n), o.z + m.a)
            }
            return o
        }
        let m = Tug.shift(p, q, theta, near: near, far: far, lift: lift)
        var o = v
        if kind == .wedge {
            // the front of a wedge leans back; close to the corner it stands up first
            let straight: V3
            if q < 0 { straight = V3(side * s.w / 2, p, max(0, c + q)) } else if p < 0 { straight = V3(side * (s.w / 2 - q), 0, max(0, c + p)) } else { straight = V3(side * (s.w / 2 - q), p, c) }
            if q > -c + 0.01, p > -c + 0.01, p > -0.01 || q > -0.01 { o = V3.lerp(v, straight, m.flat) }
        }
        return V3(o.x - side * m.b, o.y + m.a, o.z + m.n)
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
            // the opening lies in the middle of the bottom, between the front and the side strip
            if id == .gusset {
                let o = BagBody.edge(q.x, w: w, h: h, r: r), v = min(s.d - 0.7, max(0.7, q.y)), out = max(0, -q.y, q.y - s.d)
                let run = Solids.uLength(w: w, h: h, r: r), give = mouth(q.x - run / 2, slit) * Ease.smooth(1 - max(0, q.y) / 26)
                return V3(o.p.x + o.n.x * out - w / 2, h - o.p.y - o.n.y * out, c - v - give)
            }
            let give = copy == 0 ? mouth(q.x - w / 2, slit) * Ease.smooth(1 - max(0, h - q.y) / 26) : 0
            return V3(q.x - w / 2, h - q.y, c + 0.7 + give)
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

/// The corner of a boxed bag on its way from a box to flat. Two strips meet at the seam: the wall, `p` above it, and
/// the base, `q` away from it. Their sides are joined by a quarter of the front, which folds in half as they close.
enum Tug {
    /// How far a point moves from where it is in a box: along the wall (`a`), along the base (`b`) and sideways out of the bag (`n`).
    static func shift(_ p: Double, _ q: Double, _ theta: Double, near: Double, far: Double, lift: Double = 0) -> (a: Double, b: Double, n: Double, flat: Double) {
        let quarter = Double.pi / 2, pp = max(p, 0), qq = max(q, 0)
        let r = pow(pow(pp, 4) + pow(qq, 4), 0.25)
        let gone: Double = r <= near ? 0 : min(1, log(r / near) / log(far / near))
        let t = theta + (quarter - theta) * Ease.smooth(gone), flat = 1 - t / quarter
        let sn = sin(t), cs = cos(t), half = t / 2, gap = 1.7 * flat
        if p >= 0 && q >= 0 {
            // folded along the diagonal, softly
            let d = p - q, s = (p + q - (d * d + 0.016 * p * q).squareRoot()) / 2
            let k = 1 / (2 * cos(half) * cos(half)), al = 0.70710678 / cos(half), be = max(0, 1 - al * al).squareRoot()
            let a: Double = s * sn * k + sn * (p - s), b: Double = s * (1 + cs) * k + cs * (p - s) + (q - s)
            return (a - p + gap * Ease.smooth((p - q) / 8 + 0.5), b - q, 1.41421356 * be * s, flat)
        }
        if p >= 0 { return ((sn - 1) * p + gap + lift * cs, cs * p + lift * (1 - sn), 0, flat) }
        if q >= 0 { return (0, 0, 0, flat) }
        // allowances of the corner: one fin, pointing away from the bag
        let f = min(-p, -q), wall = -q > -p
        return (-f * (sin(half) - 0.70710678) + (wall ? gap : 0), -f * (cos(half) - 0.70710678), 0, flat)
    }
}
