import Foundation

/// One sewing step as a short film. Every position is a pure function of time, so it can be paused, scrubbed and
/// turned around while it plays. World: millimetres, y up, z towards the viewer, the table at y = 0.
final class Film {
    /// What a side of the cloth looks like. `wrong` is the back of the fabric.
    enum Skin: Hashable { case cloth(Cloth, wrong: Bool), paper, stiff, batting, zip, zipBack, strap, bias }
    enum Ink: Int { case now, before, chalk, line, baste }
    enum Tool { case none, needle, cutter }

    final class Sheet {
        let flat: [V2], index: [Int32]
        let face: Skin, back: Skin
        let pose: (V2, Double) -> V3
        let alpha: (Double) -> Double
        init(_ m: (flat: [V2], index: [Int32]), face: Skin, back: Skin, alpha: @escaping (Double) -> Double, pose: @escaping (V2, Double) -> V3) {
            flat = m.flat; index = m.index; self.face = face; self.back = back; self.alpha = alpha; self.pose = pose
        }
        /// The direction the right side faces at a point of the piece.
        func up(_ q: V2, _ t: Double) -> V3 {
            let e = 0.6
            let dx: V3 = pose(V2(q.x + e, q.y), t) - pose(V2(q.x - e, q.y), t)
            let dy: V3 = pose(V2(q.x, q.y + e), t) - pose(V2(q.x, q.y - e), t)
            return V3.cross(dy, dx).unit
        }
    }

    /// A line of stitches (or chalk, or a cut) drawn on a sheet. It follows the cloth wherever that goes.
    struct Thread {
        var host: Int
        var dashes: [(V2, V2)]
        /// +1 on the right side, -1 on the wrong side.
        var side: Double
        var ink: Ink
        var tool: Tool
        var act: Act
        var width: Double
        var lift: Double
        var alpha: (Double) -> Double
    }

    /// Cord, pulled along a path.
    struct Rope {
        var radius: Double
        var path: (Double) -> [V3]
        var alpha: (Double) -> Double
    }

    struct Prop {
        enum Kind: Hashable { case snapTop, snapBase, ring(Double), slider(Double), pull, pin, iron, knot, stick(Double) }
        var kind: Kind
        var alpha: (Double) -> Double
        /// Where it is, which way is up, and which way it points.
        var place: (Double) -> (at: V3, up: V3, along: V3)
    }

    enum Fit { case all, spot(Double, (Double) -> V3) }
    struct Cut {
        var at: Double, yaw: Double, pitch: Double, fit: Fit, room: Double
        var spin: (Double) -> Double
        var centre = V3(0, 0, 0), half = V2(1, 1), deep = 0.0
    }
    struct Frame { var target: V3; var yaw: Double, pitch: Double; var half: V2; var deep: Double }

    var length = 0.0
    var sheets: [Sheet] = [], threads: [Thread] = [], ropes: [Rope] = [], props: [Prop] = [], cuts: [Cut] = []
    /// The moment that says most, for the still picture.
    var poster = 0.6

    /// Yaw and pitch in degrees; `half` is half the width and height to show around the target.
    func frame(_ t: Double) -> Frame {
        func still(_ c: Cut) -> Frame {
            var f = Frame(target: c.centre, yaw: c.yaw + c.spin(t), pitch: c.pitch, half: c.half, deep: c.deep)
            if case .spot(let r, let at) = c.fit { f.target = at(t); f.half = V2(r, r); f.deep = 0 }
            return f
        }
        guard var f = cuts.first.map(still) else { return Frame(target: V3(0, 0, 0), yaw: 0, pitch: 50, half: V2(200, 200), deep: 0) }
        for c in cuts.dropFirst() {
            let e = Ease.smooth((t - c.at) / 1.5)
            if e <= 0 { break }
            let g = still(c)
            f = Frame(target: V3.lerp(f.target, g.target, e), yaw: f.yaw + (g.yaw - f.yaw) * e, pitch: f.pitch + (g.pitch - f.pitch) * e,
                      half: V2.lerp(f.half, g.half, e), deep: f.deep + (g.deep - f.deep) * e)
        }
        f.yaw += 2.5 * sin(t * 0.55)   // the camera is held by a hand, not a tripod
        return f
    }

    static func axes(yaw: Double, pitch: Double) -> (right: V3, up: V3, to: V3) {
        let a = yaw * Double.pi / 180, b = pitch * Double.pi / 180
        let to = V3(sin(a) * cos(b), sin(b), cos(a) * cos(b)), right = V3(cos(a), 0, -sin(a))
        return (right, V3.cross(to, right).unit, to)
    }

    /// Finds what each camera position has to show, over the whole time it holds.
    func settleCameras() {
        for i in cuts.indices {
            guard case .all = cuts[i].fit else { continue }
            let from = cuts[i].at + (i == 0 ? 0 : 0.7), to = max(from + 0.1, i + 1 < cuts.count ? cuts[i + 1].at : length)
            var lo = V3(1e9, 1e9, 1e9), hi = V3(-1e9, -1e9, -1e9)
            for k in 0...8 {
                let t = from + (to - from) * Double(k) / 8
                let (r, u, d) = Film.axes(yaw: cuts[i].yaw + cuts[i].spin(t), pitch: cuts[i].pitch)
                for s in sheets where s.alpha(t) > 0.15 {
                    for j in stride(from: 0, to: s.flat.count, by: 2) {
                        let p = s.pose(s.flat[j], t), q = V3(V3.dot(p, r), V3.dot(p, u), V3.dot(p, d))
                        lo = V3(min(lo.x, q.x), min(lo.y, q.y), min(lo.z, q.z)); hi = V3(max(hi.x, q.x), max(hi.y, q.y), max(hi.z, q.z))
                    }
                }
            }
            guard hi.x > lo.x else { continue }
            let (r, u, d) = Film.axes(yaw: cuts[i].yaw, pitch: cuts[i].pitch), m = (lo + hi) * 0.5
            cuts[i].centre = r * m.x + u * m.y + d * m.z
            cuts[i].half = V2(max(20, (hi.x - lo.x) / 2), max(20, (hi.y - lo.y) / 2)) * cuts[i].room
            cuts[i].deep = (hi.z - lo.z) * 0.3
        }
    }
}

enum Ease {
    /// Starts and stops without a jolt: speed and acceleration are zero at both ends.
    static func smooth(_ x: Double) -> Double {
        let t = min(1, max(0, x))
        return t * t * t * (t * (t * 6 - 15) + 10)
    }
    static func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
    /// |x| with a rounded bottom.
    static func bend(_ x: Double, _ r: Double) -> Double { (x * x + r * r).squareRoot() }
}

/// A stretch of time in which something happens.
struct Act {
    var from: Double, to: Double
    static let done = Act(from: -2, to: -1), never = Act(from: 1e6, to: 1e6 + 1)
    func raw(_ t: Double) -> Double { min(1, max(0, (t - from) / max(to - from, 1e-6))) }
    func callAsFunction(_ t: Double) -> Double { Ease.smooth(raw(t)) }
    /// Steady speed in the middle, soft at both ends: how a seam runs.
    func steady(_ t: Double) -> Double {
        let x = raw(t), s = 0.12, v = 1 / (1 - s)
        if x < s { return v * x * x / (2 * s) }
        if x > 1 - s { let y = 1 - x; return 1 - v * y * y / (2 * s) }
        return v * (x - s / 2)
    }
}

/// Flat shapes cut into triangles that can bend.
enum Lattice {
    static func mesh(_ outline: [V2], xs: [Double] = [], ys: [Double] = [], cell: Double, splits: [(V2, V2)] = []) -> (flat: [V2], index: [Int32]) {
        let b = Box2(outline), signed = zip(outline, outline.dropFirst() + outline.prefix(1)).reduce(0.0) { $0 + $1.0.x * $1.1.y - $1.0.y * $1.1.x }
        // always wound the same way round, so the right side stays the right side
        let outline = signed < 0 ? Array(outline.reversed()) : outline
        func lines(_ lo: Double, _ hi: Double, _ at: [Double]) -> [Double] {
            var stops = [lo] + at.filter { $0 > lo + 0.3 && $0 < hi - 0.3 }.sorted() + [hi]
            stops = stops.enumerated().filter { $0.offset == 0 || $0.element - stops[$0.offset - 1] > 0.3 }.map(\.element)
            var out = [lo]
            for (a, c) in zip(stops, stops.dropFirst()) {
                let n = max(1, Int(((c - a) / cell).rounded(.up)))
                for i in 1...n { out.append(a + (c - a) * Double(i) / Double(n)) }
            }
            return out
        }
        let corners = outline.count <= 16
        let gx = lines(b.minX, b.maxX, xs + (corners ? outline.map(\.x) : [])), gy = lines(b.minY, b.maxY, ys + (corners ? outline.map(\.y) : []))
        var flat: [V2] = [], index: [Int32] = [], seen: [SIMD2<Int>: Int32] = [:]
        func add(_ q: V2) -> Int32 {
            let k = SIMD2<Int>(Int((q.x * 50).rounded()), Int((q.y * 50).rounded()))
            if let i = seen[k] { return i }
            let i = Int32(flat.count); flat.append(q); seen[k] = i
            return i
        }
        let around = Double(0.2)
        for (y0, y1) in zip(gy, gy.dropFirst()) { for (x0, x1) in zip(gx, gx.dropFirst()) {
            var polys: [[V2]]
            let box = [V2(x0, y0), V2(x1, y0), V2(x1, y1), V2(x0, y1)]
            if corners, isRectilinear(outline) {
                if !Geo.contains(outline, V2((x0 + x1) / 2, (y0 + y1) / 2)) { continue }
                polys = [box]
            } else {
                var p = outline
                p = clip(p, V2(x0, 0), V2(1, 0)); p = clip(p, V2(x1, 0), V2(-1, 0)); p = clip(p, V2(0, y0), V2(0, 1)); p = clip(p, V2(0, y1), V2(0, -1))
                polys = [p]
            }
            for (at, n) in splits { polys = polys.flatMap { [clip($0, at, n), clip($0, at, n * -1)] } }
            for p in polys where p.count > 2 && Geo.area(p) > around {
                let ids = p.map(add)
                for i in 1..<(ids.count - 1) where ids[0] != ids[i] && ids[i] != ids[i + 1] && ids[0] != ids[i + 1] { index += [ids[0], ids[i], ids[i + 1]] }
            }
        } }
        return (flat, index)
    }

    static func isRectilinear(_ p: [V2]) -> Bool {
        p.indices.allSatisfy { let q = p[($0 + 1) % p.count]; return abs(q.x - p[$0].x) < 0.01 || abs(q.y - p[$0].y) < 0.01 }
    }

    /// Keeps the part of a polygon on the side of the line that `n` points to.
    static func clip(_ p: [V2], _ at: V2, _ n: V2) -> [V2] {
        guard !p.isEmpty else { return [] }
        var out: [V2] = []
        for i in p.indices {
            let a = p[i], b = p[(i + 1) % p.count]
            let da: Double = (a.x - at.x) * n.x + (a.y - at.y) * n.y, db: Double = (b.x - at.x) * n.x + (b.y - at.y) * n.y
            if da >= -1e-9 { out.append(a) }
            if (da > 1e-9 && db < -1e-9) || (da < -1e-9 && db > 1e-9) { out.append(V2.lerp(a, b, da / (da - db))) }
        }
        return out
    }

    /// Cuts a path into stitches of `on`, `off` apart.
    static func dashes(_ path: [V2], on: Double, off: Double) -> [(V2, V2)] {
        var out: [(V2, V2)] = []
        for (a, b) in zip(path, path.dropFirst()) {
            let len = (b - a).length
            if len < 0.01 { continue }
            // short pieces of a curve become one stitch each, long lines are divided evenly
            let n = max(1, Int((len / (on + off)).rounded())), step = len / Double(n), gap = min(off, step * 0.3)
            for i in 0..<n {
                let s = Double(i) * step
                out.append((V2.lerp(a, b, (s + gap / 2) / len), V2.lerp(a, b, (s + step - gap / 2) / len)))
            }
        }
        return out
    }

    /// Thins a dense curve so that its stitches are about as long as the others.
    static func thin(_ p: [V2], _ step: Double) -> [V2] {
        guard p.count > 2 else { return p }
        var out = [p[0]]
        for i in 1..<(p.count - 1) {
            let before = (p[i] - p[i - 1]).unit, after = (p[i + 1] - p[i]).unit
            let bend = before.x * after.x + before.y * after.y
            if bend < 0.9 || (p[i] - out[out.count - 1]).length >= step { out.append(p[i]) }
        }
        out.append(p[p.count - 1])
        return out
    }

    static func zigzag(_ path: [V2], step: Double, wide: Double) -> [(V2, V2)] {
        var pts: [V2] = [], left = true
        for (a, b) in zip(path, path.dropFirst()) {
            let len = (b - a).length, d = (b - a).unit, n = V2(d.y, -d.x)
            let k = max(1, Int((len / step).rounded()))
            for i in 0..<k { pts.append(V2.lerp(a, b, (Double(i) + 0.5) / Double(k)) + n * (left ? wide / 2 : -wide / 2)); left.toggle() }
        }
        return Array(zip(pts, pts.dropFirst()))
    }

    static func rect(_ a: V2, _ b: V2) -> [V2] { [V2(a.x, a.y), V2(b.x, a.y), V2(b.x, b.y), V2(a.x, b.y)] }
}

/// A sheet that rolls along its length. The direction at every point is given; the length never changes.
final class Curl {
    private let len: Double, angle: (Double, Double) -> Double
    private var time = Double.nan
    private var table: [(z: Double, y: Double, a: Double)] = []
    private static let n = 32
    /// `angle(u, t)`: direction at `u` (0...1 along the sheet), 0 = along, 90° = up.
    init(_ length: Double, _ angle: @escaping (Double, Double) -> Double) { len = max(length, 1); self.angle = angle }
    /// Turned like the page of a book, the free end leading.
    static func page(_ length: Double, _ act: Act, turn: Double = .pi, lead: Double = 0.55) -> Curl {
        Curl(length) { u, t in turn * Ease.smooth(act.raw(t) * (1 + lead) - lead * (1 - u)) }
    }

    /// Distance along, height, and direction at `s` from the hinge.
    func at(_ s: Double, _ t: Double) -> (z: Double, y: Double, a: Double) {
        if t != time { fill(t) }
        if s <= 0 { return (s * cos(table[0].a), s * sin(table[0].a), table[0].a) }
        let x = min(s / len * Double(Curl.n), Double(Curl.n) - 1e-6), i = Int(x), f = x - Double(i), p = table[i], q = table[i + 1]
        let over = max(0, s - len), a: Double = p.a + (q.a - p.a) * f
        return (p.z + (q.z - p.z) * f + over * cos(a), p.y + (q.y - p.y) * f + over * sin(a), a)
    }
    private func fill(_ t: Double) {
        time = t; table = []
        let step = len / Double(Curl.n)
        var z = 0.0, y = 0.0
        for i in 0...Curl.n {
            let a: Double = angle(Double(i) / Double(Curl.n), t)
            if i > 0 { let mid: Double = (table[i - 1].a + a) / 2; z += cos(mid) * step; y += sin(mid) * step }
            table.append((z, y, a))
        }
    }
}

/// A crease: everything beyond the line rolls up and over by `angle` (180° = folded flat).
struct Crease {
    var at: V2, to: V2          // a point on the line, and the direction of the moving part (x, z)
    var act: Act
    var gap = 1.6               // height of the fold once it is flat
    var turn = Double.pi
    var back = Act.never        // unfolds again
    var soft = 14.0
    func callAsFunction(_ v: V3, _ t: Double, base: Double = 0, down: Bool = false) -> V3 {
        let s: Double = (v.x - at.x) * to.x + (v.z - at.y) * to.y
        if s <= 0 { return v }
        let e = act(t) * (1 - back(t)), a = turn * e
        if a < 1e-4 { return v }
        let k: Double = down ? -1 : 1
        let h: Double = (v.y - base) * k, l: Double = gap * Double.pi / 2 + soft * sin(Double.pi * e)
        let phi: Double = a * min(s / l, 1)
        var x: Double = l / a * sin(phi), y: Double = l / a * (1 - cos(phi))
        if s > l { x += (s - l) * cos(a); y += (s - l) * sin(a) }
        x -= h * sin(phi); y += h * cos(phi)
        return V3(v.x + to.x * (x - s), base + k * y, v.z + to.y * (x - s))
    }
}
