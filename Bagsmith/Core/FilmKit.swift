import Foundation

/// Puts a film together: a running clock, sheets cut from the real pieces, and seams that sew themselves.
final class Reel {
    let bag: BagPattern, film = Film()
    var clock = 0.0
    /// Typical size of what is shown; stitches and tools scale with it.
    var size: Double
    init(_ bag: BagPattern, size: Double) { self.bag = bag; self.size = size }

    var sa: Double { bag.spec.seam }
    typealias Pose = (V2, Double) -> V3
    typealias Fade = (Double) -> Double
    static let shown: Fade = { _ in 1 }

    // MARK: Time

    func act(_ d: Double, after: Double = 0) -> Act { let a = Act(from: clock + after, to: clock + after + d); clock = a.to; return a }
    func wait(_ d: Double) { clock += d }
    static func fadeIn(_ a: Act) -> Fade { { a($0) } }
    static func fadeOut(_ a: Act) -> Fade { { 1 - a($0) } }

    // MARK: Pieces

    func piece(_ id: PieceID) -> CutPiece { bag.piece(id) ?? bag.pieces[0] }
    var cell: Double { max(7, size / 26) }

    @discardableResult
    func sheet(_ outline: [V2], _ face: Film.Skin, _ back: Film.Skin, xs: [Double] = [], ys: [Double] = [], cell k: Double? = nil, splits: [(V2, V2)] = [],
               alpha: @escaping Fade = Reel.shown, _ pose: @escaping Pose) -> Int {
        film.sheets.append(Film.Sheet(Lattice.mesh(outline, xs: xs, ys: ys, cell: k ?? cell, splits: splits), face: face, back: back, alpha: alpha, pose: pose))
        return film.sheets.count - 1
    }

    @discardableResult
    func cloth(_ outline: [V2], _ c: Cloth, xs: [Double] = [], ys: [Double] = [], cell k: Double? = nil, splits: [(V2, V2)] = [],
               alpha: @escaping Fade = Reel.shown, _ pose: @escaping Pose) -> Int {
        sheet(outline, .cloth(c, wrong: false), .cloth(c, wrong: true), xs: xs, ys: ys, cell: k, splits: splits, alpha: alpha, pose)
    }

    // MARK: Lying on the table

    static func up(_ c: V2, _ h: Double = 0) -> Pose { { q, _ in V3(q.x - c.x, h, q.y - c.y) } }
    static func down(_ c: V2, _ h: Double = 0) -> Pose { { q, _ in V3(c.x - q.x, h, q.y - c.y) } }
    /// Lies beyond the far edge of another piece, right side up, and is turned over onto it: right sides together.
    static func over(_ c: V2, top: Double, long: Double, _ a: Act, _ h: Double = 2) -> Pose {
        let page = Curl.page(long, a)
        return { q, t in let p = page.at(q.y - top, t); return V3(c.x - q.x, p.y + h * a(t), top - c.y - p.z) }
    }

    // MARK: Seams

    /// Runs of the seam line with these tags, in sewing order.
    static func seams(_ p: CutPiece, _ tags: [SeamTag]) -> [[V2]] {
        let n = p.stitch.count
        var start = 0
        for i in 0..<n where !tags.contains(p.tags[(i + n - 1) % n]) { start = i; break }
        var out: [[V2]] = [], cur: [V2] = []
        for k in 0..<n {
            let i = (start + k) % n
            if tags.contains(p.tags[i]) { if cur.isEmpty { cur = [p.stitch[i]] }; cur.append(p.stitch[(i + 1) % n]) } else if !cur.isEmpty { out.append(cur); cur = [] }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }

    /// Leaves `gap` millimetres open around the point of the path nearest to `mid`. The second part comes first, so sewing starts and ends at the opening.
    static func opening(_ paths: [[V2]], at mid: V2, _ gap: Double) -> (sewn: [[V2]], left: [V2]) {
        var best = (d: Double.infinity, path: 0, s: 0.0)
        for (k, p) in paths.enumerated() {
            var run = 0.0
            for (a, b) in zip(p, p.dropFirst()) {
                let l = (b - a).length
                if l < 1e-6 { continue }
                let f = min(1, max(0, ((mid.x - a.x) * (b.x - a.x) + (mid.y - a.y) * (b.y - a.y)) / (l * l))), d = (V2.lerp(a, b, f) - mid).length
                if d < best.d { best = (d, k, run + f * l) }
                run += l
            }
        }
        let p = paths[best.path], total = Reel.long(p), g = min(gap, total * 0.6)
        let a = cut(p, 0, best.s - g / 2), left = cut(p, best.s - g / 2, best.s + g / 2), b = cut(p, best.s + g / 2, total)
        return ([b] + Array(paths[(best.path + 1)...]) + Array(paths[..<best.path]) + [a], left)
    }

    static func long(_ p: [V2]) -> Double { zip(p, p.dropFirst()).reduce(0) { $0 + ($1.1 - $1.0).length } }

    static func cut(_ p: [V2], _ from: Double, _ to: Double) -> [V2] {
        var out: [V2] = [], run = 0.0
        for (a, b) in zip(p, p.dropFirst()) {
            let l = (b - a).length, s0 = max(from, run), s1 = min(to, run + l)
            if s1 > s0, l > 0 {
                if out.isEmpty { out.append(V2.lerp(a, b, (s0 - run) / l)) }
                out.append(V2.lerp(a, b, (s1 - run) / l))
            }
            run += l
        }
        return out
    }

    /// The seam line moved outwards (into the seam allowance) by `d`.
    static func beside(_ paths: [[V2]], _ p: CutPiece, _ d: Double) -> [[V2]] {
        paths.map { path in
            path.indices.map { i in
                let a = path[max(i - 1, 0)], b = path[min(i + 1, path.count - 1)], u = (b - a).unit
                return path[i] + V2(u.y, -u.x) * d
            }
        }
    }

    /// Set for close-ups: stitches are drawn as if the scene were this big.
    var fine: Double?
    private var scale: Double { fine ?? size }
    var stitch: (on: Double, off: Double) { let k = max(3.0, scale / 48); return (k, k * 0.42) }

    /// Sews along paths on one or several sheets, one after the other. Returns when it happens.
    @discardableResult
    func sew(_ runs: [(host: Int, path: [V2])], side: Double, _ ink: Film.Ink = .now, tool: Film.Tool = .needle, time: Double? = nil, act given: Act? = nil,
             zigzag: Bool = false, alpha: @escaping Fade = Reel.shown) -> Act {
        let clean = runs.filter { $0.path.count > 1 }, lens = clean.map { Reel.long($0.path) }, total = max(lens.reduce(0, +), 1)
        let a = given ?? act(time ?? min(3.4, max(1.1, total / size * 1.15)))
        // one steady run over all parts
        var done = 0.0
        for (r, l) in zip(clean, lens) {
            let d: [(V2, V2)]
            let (on, off) = stitch
            switch ink {
            case .line, .chalk: d = Lattice.dashes(Lattice.thin(r.path, on), on: on * 1.6, off: ink == .line ? 0 : on * 0.8)
            default: d = zigzag ? Lattice.zigzag(Lattice.thin(r.path, 8), step: max(2.6, scale / 80), wide: min(sa * 0.6, max(4, scale / 60))) : Lattice.dashes(Lattice.thin(r.path, on), on: on, off: off)
            }
            let part = Act(from: a.from + (a.to - a.from) * (done / total), to: a.from + (a.to - a.from) * ((done + l) / total))
            let w = max(0.8, scale / 260) * (zigzag ? 0.75 : 1) * (ink == .chalk ? 0.8 : (ink == .line ? 0.6 : 1))
            film.threads.append(Film.Thread(host: r.host, dashes: d, side: side, ink: ink, tool: tool, act: clean.count == 1 ? a : part, width: w, lift: ink == .now ? 0.9 : 0.6, alpha: alpha))
            done += l
        }
        return a
    }

    /// Something that is already there when the film starts.
    func before(_ runs: [(host: Int, path: [V2])], side: Double, _ ink: Film.Ink = .before, zigzag: Bool = false, alpha: @escaping Fade = Reel.shown) {
        sew(runs, side: side, ink, tool: .none, act: .done, zigzag: zigzag, alpha: alpha)
    }

    // MARK: Camera

    func look(_ yaw: Double, _ pitch: Double, at t: Double? = nil, room: Double = 1.12, spin: @escaping (Double) -> Double = { _ in 0 }) {
        film.cuts.append(Film.Cut(at: t ?? clock, yaw: yaw, pitch: pitch, fit: .all, room: room, spin: spin))
    }
    func zoom(_ yaw: Double, _ pitch: Double, _ radius: Double, at t: Double? = nil, spin: @escaping (Double) -> Double = { _ in 0 }, on: @escaping (Double) -> V3) {
        film.cuts.append(Film.Cut(at: t ?? clock, yaw: yaw, pitch: pitch, fit: .spot(radius, on), room: 1, spin: spin))
    }

    func prop(_ k: Film.Prop.Kind, alpha: @escaping Fade = Reel.shown, _ place: @escaping (Double) -> (at: V3, up: V3, along: V3)) { film.props.append(Film.Prop(kind: k, alpha: alpha, place: place)) }
    /// Pins across a seam, heads outside, taken out one by one: `gone` says when. `into` points from the raw edge into the cloth.
    func pins(_ at: [(host: Int, q: V2, into: V2)], side: Double, long: Double? = nil, from: Double, gone: @escaping (Int) -> Double) {
        let l = long ?? min(46, max(24, size * 0.1))
        for (i, k) in at.enumerated() {
            let start = from + 0.13 * Double(i), end = gone(i), host = film.sheets[k.host]
            let come = Act(from: start, to: start + 0.45), go = Act(from: end - 0.3, to: end)
            prop(.stick(l), alpha: { come($0) * (1 - go($0)) }) { t in
                let p = host.pose(k.q, t), d = (host.pose(k.q + k.into * 4, t) - p).unit, up = host.up(k.q, t) * side
                // slides in along the cloth and out again the same way
                return (p + up * 1.6 - d * (l * 0.8 * (1 - come(t)) + l * 0.7 * go(t)), up, d)
            }
        }
    }
    func rope(_ r: Double, alpha: @escaping Fade = Reel.shown, _ path: @escaping (Double) -> [V3]) { film.ropes.append(Film.Rope(radius: r, path: path, alpha: alpha)) }

    func finish(hold: Double = 1.0, poster: Double? = nil) -> Film {
        film.length = clock + hold
        film.poster = poster ?? film.length * 0.62
        film.settleCameras()
        return film
    }
}

/// Turning a bag through its opening. `f` is the height of the fold that travels through the cloth.
struct Sock {
    var fold: (Double) -> Double
    /// Places where everything has to squeeze through: height, how much is left of width and depth, how far it reaches, where it is, and when.
    var necks: [(y: Double, kx: Double, kz: Double, reach: Double, z: Double, when: (Double) -> Double)]
    var round = 8.0
    /// false: pulled up and out. true: pushed down and in.
    var pushed = false
    /// How the inner layer keeps clear of the outer one: sideways, and by how much at the ends.
    var shrink: (V3) -> V3 = { V3($0.x * 0.95, $0.y, $0.z * 0.95) }
    var clear = 0.0
    /// The mouth of a flat bag gives way when something thick comes through: how wide, and how far.
    var swell: (wide: Double, by: Double)?
    /// Half the depth of the outer layer at a place: what is inside never gets thicker than that.
    var room: ((Double, Double) -> Double)?
    /// Beyond the first neck there is nothing around it any more.
    var free = true

    func callAsFunction(_ p: V3, _ t: Double) -> V3 {
        let f = fold(t), u: Double = pushed ? p.y - f : f - p.y
        let inner = Ease.smooth(u / (round * 2) + 0.5), way: Double = pushed ? -1 : 1
        let y: Double = f + way * (Ease.bend(u, round) - clear * inner)
        if inner <= 0 {
            let give = give(p.x, y, t)
            return V3(p.x, y, p.z + (p.z < 0 ? -give : give))
        }
        let s = shrink(p)
        var x: Double = p.x + (s.x - p.x) * inner, z: Double = p.z + (s.z - p.z) * inner
        for n in necks {
            let d: Double = (y - n.y) / n.reach, near: Double = exp(-d * d) * n.when(t) * inner
            if near < 0.004 { continue }
            let a = atan2(z - n.z, x), fold: Double = 1 + 0.10 * near * sin(a * 11 + y * 0.03)
            x *= (1 - near * (1 - n.kx)) * fold
            z = n.z * near + (z - n.z * near) * (1 - near * (1 - n.kz)) * fold
        }
        if let room, let n = necks.first {
            let most = max(1, room(x, free ? min(y, n.y - 1) : y) + give(x, y, t) - 4), held = min(abs(z), most)
            // out of the opening it is free again
            let hold: Double = free ? inner * Ease.smooth((n.y + 14 - y) / 28) : inner
            z += ((z < 0 ? -held : held) - z) * hold
        }
        return V3(x, y, z)
    }

    private func give(_ x: Double, _ y: Double, _ t: Double) -> Double {
        guard let swell, let n = necks.first else { return 0 }
        let d: Double = (y - n.y) / (n.reach * 0.8), across: Double = 1 - pow(x / (swell.wide * 0.8), 2)
        return across > 0 ? swell.by * n.when(t) * exp(-d * d) * across : 0
    }
}
