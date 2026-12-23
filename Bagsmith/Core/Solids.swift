import Foundation

/// A rectangular part of a flat piece and where it ends up on the finished bag.
struct Patch {
    enum Surface: Hashable { case cloth(PieceID, Cloth), zip }
    var surface: Surface
    var us: [Double], vs: [Double]
    /// Position on the flat piece and in space for `u`, `v` in 0...1.
    var map: (Double, Double) -> (V2, V3)
    /// Lies on top of the bag (flap, turned-down cuff): follows the cloth underneath instead of being simulated.
    var draped = false
    enum Hang { case flap, cuff(Int) }
    /// How a draped part hangs: over the opening, or folded down over the wall that many patches before it.
    var hang = Hang.flap
    /// Starts from a guessed shape, so only the simulated result is true to the flat size.
    var guessed = false
    /// Which of several equal pieces this belongs to (front 0, back 1).
    var copy = 0

    static func steps(_ n: Int) -> [Double] { (0...max(n, 1)).map { Double($0) / Double(max(n, 1)) } }

    /// The other half of the bag: the same piece turned half around the vertical axis.
    var turned: Patch {
        var p = self
        let m = map
        p.copy = 1
        p.map = { u, v in let (f, s) = m(u, v); return (f, V3(-s.x, s.y, -s.z)) }
        return p
    }
}

struct StrapSpec {
    enum Style { case planar, sling }
    var a: V3, b: V3
    /// Direction the strap leans to.
    var out: V3
    var length: Double, width: Double
    var style: Style
    /// Between the layers of the top seam, under the hem on the inside, or sewn on the cloth: its place for a distance across and a distance up from the end.
    enum Seat { case between, hem(Double), cloth((V3, Double, Double) -> V3) }
    var seat = Seat.between
    /// Hangs in two rings on tabs instead, with a slider.
    var rings = false
    var webbing = false
}

/// A drawstring pulled tight at height `y`; `amount` is how much of the width disappears.
struct Pinch { var y: Double; var amount: Double }

struct BagSolid {
    var patches: [Patch]
    var straps: [StrapSpec] = []
    /// Where the squares that hold the straps come through to the outside, as the middle of the strap at the top edge.
    var squares: [(piece: PieceID, at: V2)] = []
    var pinch: Pinch?
    var pressure = 1.0
    /// How firmly the bag keeps the shape it is sewn to. A bound seam around a circle stays round, a plain wall may sink.
    var hold = 0.024
    var backpack = false
    var openTop = false
    var size: V3
}

enum Solids {
    static func cell(_ w: Double, _ h: Double, _ d: Double) -> Double { max(4, (w + h + d) / 42) }
    static func div(_ len: Double, _ cell: Double) -> Int { max(2, Int((len / cell).rounded())) }

    private static func quad(_ s: Patch.Surface, _ nu: Int, _ nv: Int, _ f: [V2], _ p: [V3]) -> Patch {
        Patch(surface: s, us: Patch.steps(nu), vs: Patch.steps(nv), map: { u, v in
            (V2.lerp(V2.lerp(f[0], f[1], u), V2.lerp(f[3], f[2], u), v), V3.lerp(V3.lerp(p[0], p[1], u), V3.lerp(p[3], p[2], u), v))
        })
    }

    /// 1 in the middle of the zip, tapering to 0 at both ends, where the tape is sewn into the side seams.
    private static func taper(_ u: Double, _ len: Double) -> Double { min(1, min(u, 1 - u) * len / min(60, len / 3)) }

    // MARK: Open box (tote, drawstring, basket)

    static func openBox(w: Double, h: Double, d: Double, cuff: Double = 0) -> BagSolid {
        if d < 1 { return openPillow(w: w, h: h) }
        let c = d / 2, k = cell(w, h, d), nw = div(w, k), nh = div(h, k), nc = div(c, k), y0 = cuff
        let P = Patch.Surface.cloth(.panel, .outer)
        var half = [
            quad(P, nw, nh, [V2(c, y0), V2(c + w, y0), V2(c + w, y0 + h), V2(c, y0 + h)], [V3(-w / 2, h, c), V3(w / 2, h, c), V3(w / 2, 0, c), V3(-w / 2, 0, c)]),
            quad(P, nc, nh, [V2(0, y0), V2(c, y0), V2(c, y0 + h), V2(0, y0 + h)], [V3(-w / 2, h, 0), V3(-w / 2, h, c), V3(-w / 2, 0, c), V3(-w / 2, 0, 0)]),
            quad(P, nc, nh, [V2(c + w, y0), V2(2 * c + w, y0), V2(2 * c + w, y0 + h), V2(c + w, y0 + h)], [V3(w / 2, h, c), V3(w / 2, h, 0), V3(w / 2, 0, 0), V3(w / 2, 0, c)]),
            quad(P, nw, nc, [V2(c, y0 + h), V2(c + w, y0 + h), V2(c + w, y0 + h + c), V2(c, y0 + h + c)], [V3(-w / 2, 0, c), V3(w / 2, 0, c), V3(w / 2, 0, 0), V3(-w / 2, 0, 0)]),
        ]
        if cuff >= 5 {
            let L = Patch.Surface.cloth(.panel, .lining), o = 3.0, nq = div(cuff, k), hw = w / 2 + o, hc = c + o, t = h + 2, b = h - cuff
            var cuffs = [
                quad(L, nw, nq, [V2(c, y0), V2(c + w, y0), V2(c + w, 0), V2(c, 0)], [V3(-hw, t, hc), V3(hw, t, hc), V3(hw, b, hc), V3(-hw, b, hc)]),
                quad(L, nc, nq, [V2(0, y0), V2(c, y0), V2(c, 0), V2(0, 0)], [V3(-hw, t, 0), V3(-hw, t, hc), V3(-hw, b, hc), V3(-hw, b, 0)]),
                quad(L, nc, nq, [V2(c + w, y0), V2(2 * c + w, y0), V2(2 * c + w, 0), V2(c + w, 0)], [V3(hw, t, hc), V3(hw, t, 0), V3(hw, b, 0), V3(hw, b, hc)]),
            ]
            // around the edge in small steps, then down
            let round = [0, 1.5, 3, 4.5, 6, 7.5].map { $0 / cuff }, rows = round + Patch.steps(nq).filter { $0 > round.last! + 3 / cuff }
            for i in cuffs.indices { cuffs[i].draped = true; cuffs[i].hang = .cuff(4); cuffs[i].vs = rows }
            half += cuffs
        }
        return BagSolid(patches: half + half.map(\.turned), openTop: true, size: V3(w, h, d))
    }

    /// Two flat panels sewn on three sides, a little open at the top.
    static func openPillow(w: Double, h: Double) -> BagSolid {
        let k = cell(w, h, 0), bulge = min(w, h) * 0.13
        var p = Patch(surface: .cloth(.panel, .outer), us: Patch.steps(div(w, k)), vs: Patch.steps(div(h, k)), map: { u, v in
            (V2(u * w, v * h), V3((u - 0.5) * w, h * (1 - v), bulge * pow(max(0, 4 * u * (1 - u)), 0.6) * pow(max(0, 1 - v * v * v), 0.7)))
        })
        p.guessed = true
        return BagSolid(patches: [p, p.turned], openTop: true, size: V3(w, h, bulge * 2))
    }

    // MARK: Zip pouches

    static func pillow(w: Double, h: Double) -> BagSolid {
        let k = cell(w, h, 0), bulge = min(w, h) * 0.14, z = Drafter.zipGap / 2, nu = div(w, k)
        var p = Patch(surface: .cloth(.panel, .outer), us: Patch.steps(nu), vs: Patch.steps(div(h, k)), map: { u, v in
            let b = bulge * pow(max(0, 16 * u * (1 - u) * v * (1 - v)), 0.55)
            return (V2(u * w, v * h), V3((u - 0.5) * w, h * (1 - v), b + z * taper(u, w) * (1 - v)))
        })
        p.guessed = true
        let zip = Patch(surface: .zip, us: Patch.steps(nu), vs: [0, 0.5, 1], map: { u, v in
            (V2(u * w, (v - 0.5) * 2 * z), V3((u - 0.5) * w, h, (0.5 - v) * 2 * z * taper(u, w)))
        })
        return BagSolid(patches: [p, p.turned, zip], pressure: 1.5, size: V3(w, h, bulge * 2))
    }

    /// Flat base, zip along the top: the sides fold into triangles.
    static func wedge(w: Double, h: Double, d: Double) -> BagSolid {
        let c = d / 2, y = (h * h - c * c).squareRoot(), k = cell(w, h, d), nw = div(w + d, k), nh = div(h, k), nc = div(c, k)
        let z = Drafter.zipGap / 2, len = w + d, P = Patch.Surface.cloth(.panel, .outer)
        var front = quad(P, nw, nh, [V2(0, 0), V2(len, 0), V2(c + w, h), V2(c, h)], [V3(-len / 2, y, 0), V3(len / 2, y, 0), V3(w / 2, 0, c), V3(-w / 2, 0, c)])
        let flat = front.map
        front.map = { u, v in let (f, s) = flat(u, v); return (f, V3(s.x, s.y, s.z + z * taper(u, len) * (1 - v))) }
        let half = [
            front,
            quad(P, nc, nh, [V2(0, 0), V2(0, 0), V2(c, h), V2(0, h)], [V3(-len / 2, y, 0), V3(-len / 2, y, 0), V3(-w / 2, 0, c), V3(-w / 2, 0, 0)]),
            quad(P, nc, nh, [V2(len, 0), V2(len, 0), V2(len, h), V2(c + w, h)], [V3(len / 2, y, 0), V3(len / 2, y, 0), V3(w / 2, 0, 0), V3(w / 2, 0, c)]),
            quad(P, nw, nc, [V2(c, h), V2(c + w, h), V2(c + w, h + c), V2(c, h + c)], [V3(-w / 2, 0, c), V3(w / 2, 0, c), V3(w / 2, 0, 0), V3(-w / 2, 0, 0)]),
        ]
        let zip = Patch(surface: .zip, us: Patch.steps(nw), vs: [0, 0.5, 1], map: { u, v in
            (V2(u * len, (v - 0.5) * 2 * z), V3((u - 0.5) * len, y, (0.5 - v) * 2 * z * taper(u, len)))
        })
        return BagSolid(patches: half + half.map(\.turned) + [zip], pressure: 1.4, size: V3(len, y, d))
    }

    static func closedBox(w: Double, h: Double, d: Double, zip g: Double) -> BagSolid {
        let c = d / 2, z = g / 2, s = c - z, k = cell(w, h, d), nw = div(w, k), nh = max(1, div(h, k) / 2), ns = div(s, k), e = h / 2
        let P = Patch.Surface.cloth(.panel, .outer), x = w / 2, t = w + h
        // rows on the flat piece: zip edge 0, top fold s, bottom fold s + h, bottom seam s + h + c
        func strip(_ y0: Double, _ y1: Double, _ z0: Double, _ z1: Double, _ n: Int, top: Bool) -> [Patch] {
            let y = top ? h : 0.0, r = e + w
            func rect(_ a: Double, _ b: Double) -> [V2] { [V2(a, y0), V2(b, y0), V2(b, y1), V2(a, y1)] }
            func place(_ x0: Double, _ h0: Double, _ x1: Double, _ h1: Double) -> [V3] { [V3(x0, h0, z0), V3(x1, h1, z0), V3(x1, h1, z1), V3(x0, h0, z1)] }
            let middle: Patch = quad(P, nw, n, rect(e, r), place(-x, y, x, y))
            let left: Patch = quad(P, nh, n, rect(0, e), place(-x, e, -x, y))
            let right: Patch = quad(P, nh, n, rect(r, t), place(x, y, x, e))
            return [middle, left, right]
        }
        var half = strip(0, s, z, c, ns, top: true)
        half.append(quad(P, nw, nh * 2, [V2(e, s), V2(e + w, s), V2(e + w, s + h), V2(e, s + h)], [V3(-x, h, c), V3(x, h, c), V3(x, 0, c), V3(-x, 0, c)]))
        half += strip(s + h, s + h + s, c, z, ns, top: false)
        half += strip(s + h + s, s + h + c, z, 0, 1, top: false)
        func tape(_ n: Int, _ f0: Double, _ f1: Double, _ a: V3, _ b: V3) -> Patch {
            let flat: [V2] = [V2(f0, -z), V2(f1, -z), V2(f1, z), V2(f0, z)]
            let space: [V3] = [V3(a.x, a.y, z), V3(b.x, b.y, z), V3(b.x, b.y, -z), V3(a.x, a.y, -z)]
            return quad(.zip, n, 2, flat, space)
        }
        let zips = [tape(nh, 0, e, V3(-x, e, 0), V3(-x, h, 0)), tape(nw, e, e + w, V3(-x, h, 0), V3(x, h, 0)), tape(nh, e + w, t, V3(x, h, 0), V3(x, e, 0))]
        return BagSolid(patches: half + half.map(\.turned) + zips, pressure: 1.2, size: V3(w, h, d))
    }

    /// Short steps along a flap, and around its rounded corners the very points of the pattern.
    private static func flapRows(_ long: Double, _ r: Double) -> [Double] {
        let plain = max(1, div(long - r, 7))
        var out: [Double] = (0...plain).map { (i: Int) -> Double in Double(i) / Double(plain) * (long - r) / long }
        for i in 1...10 { let a: Double = Double(i) / 10 * Double.pi / 2; out.append((long - r + r * sin(a)) / long) }
        return out
    }

    // MARK: Sleeve

    static func sleeve(w: Double, h: Double, t: Double, flap f: Double, r: Double) -> BagSolid {
        let k = cell(w, h, 0), bulge = t / 2 + 4, nu = div(w, k), nv = div(h, k)
        func depth(_ u: Double, _ v: Double) -> Double { bulge * pow(max(0, 4 * u * (1 - u)), 0.25) * pow(max(0, 1 - v * v * v * v), 0.4) }
        var front = Patch(surface: .cloth(.front, .outer), us: Patch.steps(nu), vs: Patch.steps(nv), map: { u, v in (V2(u * w, v * h), V3((u - 0.5) * w, h * (1 - v), depth(u, v))) })
        var back = Patch(surface: .cloth(.back, .outer), us: Patch.steps(nu), vs: Patch.steps(nv), map: { u, v in (V2(u * w, f + v * h), V3((0.5 - u) * w, h * (1 - v), -depth(u, v))) })
        front.guessed = true; back.guessed = true
        // across the opening in short steps, then down the front; the rounded corners keep the points of the pattern
        let rows = flapRows(f, r)
        var lid = Patch(surface: .cloth(.back, .outer), us: Patch.steps(nu), vs: rows, map: { u, v in
            let y = f * (1 - v), inset = y < r ? r - max(0, r * r - (r - y) * (r - y)).squareRoot() : 0
            let x = inset + u * (w - 2 * inset)
            return (V2(x, y), V3(w / 2 - x, h, -depth(x / w, 0)))
        })
        lid.draped = true
        var out = BagSolid(patches: [front, back, lid], pressure: 0.35, openTop: true, size: V3(w, h, bulge * 2))
        out.hold = 0.04
        return out
    }

    // MARK: Gusseted bag with flap

    static func uLength(w: Double, h: Double, r: Double) -> Double { 2 * (h - r) + (w - 2 * r) + .pi * r }

    static func gusseted(w: Double, h: Double, d: Double, r: Double, flap f: Double, flapW fw: Double, flapR fr: Double) -> BagSolid {
        let k = cell(w, h, d), straight = h - r, run = straight + .pi * r / 2, c = d / 2
        let ns = div(straight, k), na = max(5, div(.pi * r / 2, k)), nb = div(w - 2 * r, k), nd = div(d, k)
        let quarter: Double = Double.pi * r / 2
        let sideSamples: [Double] = (0...ns).map { (i: Int) -> Double in Double(i) / Double(ns) * straight / run }
        let bendSamples: [Double] = (1...na).map { (i: Int) -> Double in (straight + Double(i) / Double(na) * quarter) / run }
        let samples: [Double] = sideSamples + bendSamples
        /// Left edge of the panel at distance `s` from the top.
        func edge(_ s: Double) -> V2 {
            if s <= straight { return V2(0, s) }
            let a = (s - straight) / r
            return V2(r - cos(a) * r, h - r + sin(a) * r)
        }
        let front = Patch(surface: .cloth(.panel, .outer), us: Patch.steps(nb), vs: samples, map: { u, v in
            let l = edge(v * run), x = l.x + u * (w - 2 * l.x)
            return (V2(x, l.y), V3(x - w / 2, h - l.y, c))
        })
        let G = Patch.Surface.cloth(.gusset, .outer), total = uLength(w: w, h: h, r: r)
        let left = Patch(surface: G, us: samples, vs: Patch.steps(nd), map: { u, v in let l = edge(u * run); return (V2(u * run, v * d), V3(l.x - w / 2, h - l.y, c - v * d)) })
        let right = Patch(surface: G, us: samples, vs: Patch.steps(nd), map: { u, v in let l = edge(u * run); return (V2(total - u * run, v * d), V3(w / 2 - l.x, h - l.y, c - v * d)) })
        let bottom = Patch(surface: G, us: Patch.steps(nb), vs: Patch.steps(nd), map: { u, v in (V2(run + u * (w - 2 * r), v * d), V3(r - w / 2 + u * (w - 2 * r), 0, c - v * d)) })
        let len = f + d
        let rows = flapRows(len, fr)
        var lid = Patch(surface: .cloth(.flap, .outer), us: Patch.steps(div(fw, k)), vs: rows, map: { u, v in
            let y = v * len, from = len - y, inset = from < fr ? fr - max(0, fr * fr - (fr - from) * (fr - from)).squareRoot() : 0
            let x = inset + u * (fw - 2 * inset)
            return (V2(x, y), V3(x - fw / 2, h, -c))
        })
        lid.draped = true
        return BagSolid(patches: [front, front.turned, left, bottom, right, lid], pressure: 1.0, openTop: true, size: V3(w, h, d))
    }

    // MARK: Round bags

    private static func disc(_ s: Patch.Surface, _ r: Double, _ us: [Double], _ rings: Int, mirror: Bool = false, copy: Int = 0, _ angle: @escaping (Double) -> Double, _ place: @escaping (Double, Double) -> V3) -> Patch {
        Patch(surface: s, us: us, vs: Patch.steps(rings), map: { u, v in
            let a = angle(u), q = r * v
            return (V2(r + (mirror ? -1 : 1) * sin(a) * q, r - cos(a) * q), place(sin(a) * q, cos(a) * q))
        }, copy: copy)
    }

    static func cylinder(d: Double, h: Double, halves: Int) -> BagSolid {
        let r = d / 2, around = .pi * d, k = cell(d, h, d), nv = div(h, k), n = 48 / halves, len = around / Double(halves)
        var out: [Patch] = (0..<halves).map { i in
            Patch(surface: .cloth(.side, .outer), us: Patch.steps(n), vs: Patch.steps(nv), map: { u, v in
                let share: Double = (u + Double(i)) / Double(halves)
                let a: Double = share * 2 * Double.pi - Double.pi / 2
                return (V2(u * len, v * h), V3(sin(a) * r, h * (1 - v), cos(a) * r))
            }, copy: i)
        }
        out.append(disc(.cloth(.base, .outer), r, Patch.steps(48), div(r, k), { $0 * 2 * .pi - .pi / 2 }, { V3($0, 0, $1) }))
        return BagSolid(patches: out, pressure: 0.6, openTop: true, size: V3(d, h, d))
    }

    static func barrel(w: Double, d: Double, zip g: Double) -> BagSolid {
        let r = d / 2, around = .pi * d - g, k = cell(w, d, d), n = 44, z = g / 2
        let body = Patch(surface: .cloth(.body, .outer), us: Patch.steps(div(w, k)), vs: Patch.steps(n), map: { u, v in
            let a = (z + v * around) / r
            return (V2(u * w, v * around), V3((u - 0.5) * w, r + cos(a) * r, sin(a) * r))
        })
        let zip = Patch(surface: .zip, us: Patch.steps(div(w, k)), vs: [0, 0.5, 1], map: { u, v in
            let a: Double = (0.5 - v) * g / r, y: Double = r + cos(a) * r
            return (V2(u * w, (v - 0.5) * g), V3((u - 0.5) * w, y, sin(a) * r))
        })
        // the ends share every point with the body and the zip
        let full = 2 * Double.pi * r
        let bodySamples: [Double] = (0...n).map { (i: Int) -> Double in (z + Double(i) / Double(n) * around) / full }
        let us: [Double] = bodySamples + [1.0, 1.0 + z / full]
        let ends: [Patch] = [1.0, -1.0].map { (side: Double) -> Patch in
            let x: Double = side * w / 2, right = side > 0
            let angle: (Double) -> Double = { (u: Double) -> Double in u * 2 * Double.pi }
            let place: (Double, Double) -> V3 = { (a: Double, b: Double) -> V3 in V3(x, r + b, a) }
            return disc(.cloth(.end, .outer), r, us, div(r, k), mirror: right, copy: right ? 0 : 1, angle, place)
        }
        var out = BagSolid(patches: [body, zip] + ends, pressure: 1.0, size: V3(w, d, d))
        out.hold = 0.07
        return out
    }
}
