import Foundation

/// Straps, tabs, rings, cords and the zip slider, put on the settled bag the way the steps say.
struct Trims {
    /// The settled cloth: finds where any point of the bag as drawn has gone.
    var bag: Drape
    var tris: [(Int, Int, Int)]
    /// The same before a cord pulled the bag together: its folds are finer than this mesh.
    var loose: [V3] = []

    /// A place on the cloth, not just on an edge of it.
    func on(_ p: V3) -> (at: V3, out: V3) {
        var best = Double.infinity, at = p, out = V3(0, 0, 1)
        for (a, b, c) in tris {
            let A = bag.start[a], e = bag.start[b] - A, f = bag.start[c] - A, d = p - A, n = V3.cross(e, f), q = V3.dot(n, n)
            if q < 1e-9 { continue }
            let v = V3.dot(V3.cross(d, f), n) / q, w = V3.dot(V3.cross(e, d), n) / q, off = abs(V3.dot(d, n)) / q.squareRoot()
            let outside = max(0, -v, -w, v + w - 1), far = off + outside * 1000
            if far < best {
                best = far
                at = bag.pos[a] * (1 - v - w) + bag.pos[b] * v + bag.pos[c] * w
                out = (bag.skin[a] * (1 - v - w) + bag.skin[b] * v + bag.skin[c] * w).unit
            }
        }
        return (at, out)
    }

    // MARK: Bands

    struct Row {
        var left: V3, right: V3, face: V3
        var bend: V3 = V3(0, 0, 0)
        var thick = 1.0
        var turned: Row { var r = self; r.left = right; r.right = left; return r }
    }

    /// A band of cloth: rounded long edges, with the topstitching pressed in. `bend` moves the middle of a row against its ends.
    static func band(_ rows: [Row], half t: Double, stitched: Bool, from start: Double = 0) -> MeshPart {
        var part = MeshPart(material: .strap)
        guard let first = rows.first else { return part }
        let w = (first.right - first.left).length
        // the section: how far in from the edge, and how high
        var side: [(x: Double, y: Double)] = [(0, 0), (t * 0.13, 0.5 * t), (t * 0.5, 0.87 * t), (t, t)]
        if stitched && w > 14 { side += [(2.3, t * 1.02), (3, t * 0.76), (3.8, t * 1.03), (5.6, t * 1.12)] } else { side += [(t + 1.2, t * 1.03)] }
        var line: [(x: Double, y: Double)] = side + [(w / 2, side.last!.y)]
        line += side.reversed().map { (w - $0.x, $0.y) }
        line += side.dropFirst().map { (w - $0.x, -$0.y) }
        line += [(w / 2, -side.last!.y)]
        line += side.dropLast(0).reversed().map { ($0.x, -$0.y) }
        let n = line.count
        part.ring = n
        var normal: [V2] = []
        for j in 0..<n {
            let a = line[j == 0 ? n - 2 : j - 1], b = line[j == n - 1 ? 1 : j + 1]
            normal.append(V2(-(b.y - a.y), b.x - a.x).unit)
        }
        var run = start
        for i in rows.indices {
            let r = rows[i], across = (r.right - r.left).unit
            if i > 0 { run += ((r.left + r.right) * 0.5 + r.bend - (rows[i - 1].left + rows[i - 1].right) * 0.5 - rows[i - 1].bend).length }
            for j in 0..<n {
                let q = line[j], s = q.x / w, dome = 4 * s * (1 - s)
                part.positions.append(V3.lerp(r.left, r.right, s) + r.bend * dome + r.face * (q.y * r.thick))
                part.normals.append((across * normal[j].x + r.face * normal[j].y).unit)
                part.uv.append(V2(run, q.x))
            }
        }
        for i in 0..<Int32(rows.count - 1) { for j in 0..<Int32(n - 1) {
            let a = i * Int32(n) + j, b = a + 1, c = a + Int32(n), d = c + 1
            part.indices += [a, c, b, b, c, d]
        } }
        if stitched {
            // where the strap is under a seam nobody sees them
            let end: Double = start < 0 ? run + start : run
            part.rows = [(V2(max(1, start + 1), 3), V2(end - 1, 3)), (V2(max(1, start + 1), w - 3), V2(end - 1, w - 3))]
        }
        // the right way round: the face of the band looks along `face`
        let k = Int(part.indices.count / 2) / 3 * 3
        let p = part.positions[Int(part.indices[k])], g = V3.cross(part.positions[Int(part.indices[k + 1])] - p, part.positions[Int(part.indices[k + 2])] - p)
        if V3.dot(g, part.normals[Int(part.indices[k])]) < 0 { for t in stride(from: 0, to: part.indices.count, by: 3) { part.indices.swapAt(t + 1, t + 2) } }
        return part
    }

    /// Rows along a line in space.
    static func rows(_ path: [V3], across: (Int) -> V3, width: Double) -> [Row] {
        path.indices.map { (i: Int) -> Row in
            let t = (path[min(i + 1, path.count - 1)] - path[max(i - 1, 0)]).unit, a = across(i).unit
            return Row(left: path[i] - a * (width / 2), right: path[i] + a * (width / 2), face: V3.cross(a, t).unit)
        }
    }

    // MARK: Straps

    /// The free arch from `a` to `b`.
    static func arch(_ s: StrapSpec, _ a: V3, _ b: V3) -> [V3] {
        let mid = (a + b) * 0.5, half = (b - a) * 0.5
        let lean = (V3(0, 1, 0) + s.out.unit * (s.style == .planar ? 0.2 : 0)).unit
        // close steps at both ends, where it bends into the seam
        let stops: [Double] = (0...64).map { (i: Int) -> Double in let q = Double(i) / 64; return (q - sin(2 * Double.pi * q) * 0.095) * Double.pi }
        func curve(_ h: Double) -> [V3] {
            stops.map { (t: Double) -> V3 in
                let c = cos(t), si = max(0, sin(t)), cx = c < 0 ? -pow(-c, 0.8) : pow(c, 0.8)
                return mid - half * cx + lean * (h * pow(si, 0.8))
            }
        }
        func len(_ p: [V3]) -> Double { var l = 0.0; for i in 1..<p.count { l += (p[i] - p[i - 1]).length }; return l }
        var lo = 1.0, hi = s.length
        for _ in 0..<24 { let m = (lo + hi) / 2; if len(curve(m)) < s.length { lo = m } else { hi = m } }
        return curve(lo)
    }

    /// One strap from seam to seam, with its ends fastened as the pattern says.
    func strap(_ s: StrapSpec) -> [MeshPart] {
        if s.rings { return ringed(s) }
        let half: Double = s.webbing ? 1.0 : 1.55, cross = s.style == .sling ? V3(0, 0, 1) : V3(1, 0, 0), w = s.width
        /// The strap where it is fastened: `l` counts from where it leaves the bag, below zero is under the seam.
        struct End { var left: V3, right: V3, mid: V3, out: V3, up: V3 }
        var under = 7.0, off = -0.65
        if case .hem(let deep) = s.seat { under = deep; off = -(1.9 + half) }
        if case .cloth = s.seat { under = 22; off = half * 2 + 0.2 }
        func end(_ p: V3) -> End {
            if case .cloth(let place) = s.seat {
                let m = on(place(p, 0, 0)), u = on(place(p, 0, 12)).at
                return End(left: on(place(p, -w / 2, 0)).at, right: on(place(p, w / 2, 0)).at, mid: m.at, out: m.out, up: (u - m.at).unit)
            }
            let m = bag.edge(p), up = V3(0, 1, 0)
            return End(left: bag.edge(p - cross * (w / 2)).at, right: bag.edge(p + cross * (w / 2)).at, mid: m.at, out: m.out, up: (up - m.out * V3.dot(up, m.out)).unit)
        }
        let ends = [end(s.a), end(s.b)]
        let path = Self.arch(s, ends[0].mid + ends[0].out * off, ends[1].mid + ends[1].out * off)
        var l = [0.0]
        for i in 1..<path.count { l.append(l[i - 1] + (path[i] - path[i - 1]).length) }
        let long = l.last!, reach = min(s.style == .planar ? 70 : 46, long * 0.2)
        func held(_ e: End, _ d: Double, _ o: Double) -> Row {
            let bend = e.mid - (e.left + e.right) * 0.5, lift = e.up * d + e.out * o
            return Row(left: e.left + lift, right: e.right + lift, face: e.out, bend: bend)
        }
        var rows: [Row] = []
        let steps: [Double] = stride(from: under, to: 0.5, by: -max(2, under / 6)).map { $0 }
        func fixed(_ e: End, _ p: V3, _ d: Double) -> Row {
            var r: Row
            if case .cloth(let place) = s.seat {
                // lies on the bag, its end folded under
                let m = on(place(p, 0, -d)), a = on(place(p, -w / 2, -d)).at, b = on(place(p, w / 2, -d)).at
                r = Row(left: a + m.out * off, right: b + m.out * off, face: m.out, bend: m.at - (a + b) * 0.5)
            } else { r = held(e, -d, off) }
            if case .between = s.seat { r.thick = 0.36 }
            return r
        }
        // a closed end
        var cap: [Double] = []
        if case .between = s.seat {} else { cap = [0.02, 0.6, 0.9] }
        for c in cap { var r = fixed(ends[0], s.a, under + (1 - c) * 1.2); r.thick = c; rows.append(r) }
        rows += steps.map { fixed(ends[0], s.a, $0) }
        for i in path.indices {
            let t = (path[min(i + 1, path.count - 1)] - path[max(i - 1, 0)]).unit
            let face: V3, across: V3
            if s.style == .planar { face = V3.cross(t, V3.cross(s.out.unit + V3(0, -0.2, 0), t)).unit; across = V3.cross(t, face).unit } else { across = cross; face = V3.cross(cross, t).unit }
            let e = l[i] < long / 2 ? ends[0] : ends[1], d = min(l[i], long - l[i]), h = held(e, d, off)
            // which way the cloth strap counts its sides
            let sign: Double = V3.dot(across, h.right - h.left) < 0 ? -1 : 1, up: Double = V3.dot(face, e.out) < 0 ? -1 : 1
            let a = path[i] - across * (w / 2 * sign), b = path[i] + across * (w / 2 * sign), k = min(1, d / reach), q = k * k * (3 - 2 * k)
            var r = Row(left: V3.lerp(h.left, a, q), right: V3.lerp(h.right, b, q), face: V3.lerp(h.face, face * up, q).unit, bend: h.bend * (1 - q))
            // keep one side facing the same way along the whole strap
            if let last = rows.last, V3.dot(r.face, last.face) < 0 { r.face = r.face * -1 }
            if case .between = s.seat, d < 2.5 { r.thick = 0.36 + 0.64 * d / 2.5 }
            rows.append(r)
        }
        // the second end may count its sides the other way round
        for i in 1..<rows.count where V3.dot(rows[i].right - rows[i].left, rows[i - 1].right - rows[i - 1].left) < 0 { rows[i] = rows[i].turned }
        func match(_ r: Row) -> Row {
            var r = r
            let last = rows.last!
            if V3.dot(r.right - r.left, last.right - last.left) < 0 { r = r.turned }
            if V3.dot(r.face, last.face) < 0 { r.face = r.face * -1 }
            return r
        }
        for d in steps.reversed() { rows.append(match(fixed(ends[1], s.b, d))) }
        for c in cap.reversed() { var r = match(fixed(ends[1], s.b, under + (1 - c) * 1.2)); r.thick = c; rows.append(r) }
        var part = Self.band(rows, half: half, stitched: !s.webbing, from: -under)
        if case .between = s.seat {} else {
            // a square with a cross at both ends
            let last = part.uv.map(\.x).max() ?? 0, a = 3.2, b = w - 3.2
            for (x0, x1) in [(3 - under, -2.5), (last - under + 2.5, last - 3)] {
                let p = V2(x0, a), q = V2(x1, a), m = V2(x1, b), n = V2(x0, b)
                part.rows += [(p, q), (q, m), (m, n), (n, p), (p, m), (n, q)]
            }
        }
        return [part]
    }

    /// Tabs in the seam, a ring in each, and the long strap through the slider and around the rings.
    private func ringed(_ s: StrapSpec) -> [MeshPart] {
        let half: Double = s.webbing ? 1.0 : 1.5, w = s.width, z = V3(0, 0, 1), wire = 1.7
        var out: [MeshPart] = [], tops: [V3] = [], ups: [V3] = []
        for p in [s.a, s.b] {
            let e = bag.edge(p), up = (V3(0, 1, 0) + e.out * 0.12).unit, side = V3.cross(z, up).unit, base = e.at - e.out * 0.65
            // the tab: up, around the straight side of the ring and down again
            let tall = 17.0, round = wire + half
            var path: [V3] = [-7, -3, 0, 4, 9, 14].map { base + side * round + up * $0 }
            for k in 0...8 { let a = Double(k) / 8 * Double.pi; path.append(base + up * (tall + sin(a) * round) + side * (cos(a) * round)) }
            path += [14, 9, 4, 0, -3, -7].map { base - side * round + up * $0 }
            var rows = Self.rows(path, across: { _ in z }, width: w)
            for i in [0, 1, 2, path.count - 3, path.count - 2, path.count - 1] { rows[i].thick = 0.3 }
            for i in [0, 1, 2] { rows[i].left = rows[i].left - side * (round * 0.75); rows[i].right = rows[i].right - side * (round * 0.75) }
            for i in [path.count - 3, path.count - 2, path.count - 1] { rows[i].left = rows[i].left + side * (round * 0.75); rows[i].right = rows[i].right + side * (round * 0.75) }
            out.append(Self.band(rows, half: half, stitched: true, from: -7))
            // the ring: straight below, rounded above
            let foot = base + up * tall, wide = w / 2 + 4, high = 17.0
            var ring: [V3] = [-1, -0.5, 0, 0.5, 1].map { foot + z * (wide * 0.86 * $0) }
            for k in 0...28 {
                let a = Double(k) / 28 * Double.pi, c = cos(a), si = max(0, sin(a))
                let x = (c < 0 ? -1.0 : 1.0) * pow(abs(c), 0.62) * wide, y = pow(si, 0.62) * (high - 2) + 2
                ring.append(foot + z * x + up * (k == 0 || k == 28 ? 2.2 : y))
            }
            out.append(Self.wire(ring, wire, closed: true))
            tops.append(foot + up * high); ups.append(up)
        }
        // the long strap hangs in the tops of the rings
        let arch = Self.arch(s, tops[0], tops[1]), round = wire + half
        var l = [0.0]
        for i in 1..<arch.count { l.append(l[i - 1] + (arch[i] - arch[i - 1]).length) }
        let long = l.last!, slide = min(120, long * 0.24), back = 32.0
        func at(_ d: Double) -> (V3, V3) {
            var i = 1
            while i < arch.count - 1 && l[i] < d { i += 1 }
            let k = min(1, max(0, (d - l[i - 1]) / max(1e-6, l[i] - l[i - 1])))
            return (V3.lerp(arch[i - 1], arch[i], k), (arch[min(i + 1, arch.count - 1)] - arch[max(0, i - 2)]).unit)
        }
        /// Beside the arch: `o` above zero is the side away from the bag.
        func beside(_ d: Double, _ o: Double) -> V3 { let (p, t) = at(d); return p + V3.cross(t, z).unit * -o }
        var path: [V3] = []
        let near = round + 1.5
        for d in stride(from: slide - 4, to: near, by: -7) { path.append(beside(d, -half * 1.04 - (d < 14 ? (14 - d) / 14 * (round - half) : 0))) }
        func loop(_ c: V3, _ up: V3, _ from: V3, first: Bool) {
            // around the wire, from the inside to the outside or back
            for k in 0...8 { let a = Double(k) / 8 * Double.pi, x = -cos(a) * round * (first ? 1 : -1); path.append(c + from * x - up * (sin(a) * round)) }
        }
        let outA = V3.cross(ups[0], z).unit * -1, outB = V3.cross(ups[1], z).unit
        loop(tops[0], ups[0], outA, first: true)
        let start = path.count
        for d in arch.indices.map({ l[$0] }) where d > near && d < long - near {
            let e = min(d, long - d), o = e < 14 ? half * 1.04 + (14 - e) / 14 * (round - half) : half * 1.04
            // one layer lies in the middle, two lie on each other
            let both = d < slide - 6 || d > long - back
            path.append(beside(d, both ? o : o * max(0, 1 - min(abs(d - slide + 6), abs(long - back - d)) / 14)))
        }
        loop(tops[1], ups[1], outB, first: false)
        for d in stride(from: long - near, through: long - back, by: -5) { let e = long - d; path.append(beside(d, -half * 1.04 - (e < 14 ? (14 - e) / 14 * (round - half) : 0))) }
        _ = start
        var rows = Self.rows(path, across: { _ in z }, width: w)
        rows[0].thick = 0.05; rows[rows.count - 1].thick = 0.05
        out.append(Self.band(rows, half: half, stitched: true))
        // the slider: a frame around the strap, which runs over its middle bar
        let (c, t) = at(slide), face = V3.cross(t, z).unit * -1, tall = 11.0, wide = w / 2 + 3.4
        var frame: [V3] = []
        for (cx, cy, from) in [(1.0, 1.0, 0.0), (-1.0, 1.0, 90.0), (-1.0, -1.0, 180.0), (1.0, -1.0, 270.0)] {
            for k in 0...4 {
                let a = (from + Double(k) / 4 * 90) * Double.pi / 180, r = 3.0
                frame.append(c + face * (half * 2 + 0.7) + z * (cx * (wide - r) + cos(a) * r) + t * (cy * (tall - r) + sin(a) * r))
            }
        }
        out.append(Self.wire(frame, 1.5, closed: true))
        return out
    }

    // MARK: Wire and cord

    /// A round bar or cord along a line. Open ends are rounded off.
    static func wire(_ path: [V3], _ r: Double, closed: Bool = false, _ material: MeshPart.Material = .metal) -> MeshPart {
        var part = MeshPart(material: material)
        let sides = 10, n = path.count
        part.ring = sides + 1
        guard n > 2 else { return part }
        var line: [(at: V3, t: V3, r: Double)] = []
        for i in 0..<n {
            let t = closed ? (path[(i + 1) % n] - path[(i + n - 1) % n]).unit : (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).unit
            line.append((path[i], t, r))
        }
        if closed { line.append(line[0]) } else {
            let a = line[0], b = line[n - 1]
            line = [(a.at - a.t * r * 0.8, a.t, r * 0.02), (a.at - a.t * r * 0.55, a.t, r * 0.7)] + line + [(b.at + b.t * r * 0.55, b.t, r * 0.7), (b.at + b.t * r * 0.8, b.t, r * 0.02)]
        }
        // carried along, so it never twists; what is left at a closed end is spread over the whole ring
        var frames: [V3] = []
        for (i, q) in line.enumerated() {
            let u = i == 0 ? V3.cross(q.t, abs(q.t.y) < 0.9 ? V3(0, 1, 0) : V3(1, 0, 0)).unit : (frames[i - 1] - q.t * V3.dot(frames[i - 1], q.t)).unit
            frames.append(u)
        }
        var twist = 0.0
        if closed, let a = frames.first, let b = frames.last { let t = line[0].t; twist = atan2(V3.dot(V3.cross(b, a), t), V3.dot(a, b)) }
        var run = 0.0
        for (i, q) in line.enumerated() {
            if i > 0 { run += (q.at - line[i - 1].at).length }
            let v = V3.cross(q.t, frames[i]), more = twist * Double(i) / Double(line.count - 1)
            for j in 0...sides {
                let a = Double(j) / Double(sides) * 2 * Double.pi + more, d = frames[i] * cos(a) + v * sin(a)
                let end: V3 = closed || (i > 1 && i < line.count - 2) ? d : (d * (i == 0 || i == line.count - 1 ? 0.1 : 0.7) + q.t * (i < 2 ? -0.7 : 0.7)).unit
                part.positions.append(q.at + d * q.r); part.normals.append(end); part.uv.append(V2(run, Double(j) / Double(sides) * 12))
            }
        }
        let m = Int32(sides + 1)
        for i in 0..<Int32(line.count - 1) { for j in 0..<Int32(sides) {
            let a = i * m + j, b = a + 1, c = a + m, d = c + 1
            part.indices += [a, b, c, b, d, c]
        } }
        return part
    }

    /// Puts parts of one kind together.
    static func merge(_ all: [MeshPart]) -> MeshPart {
        var out = all[0]
        for p in all.dropFirst() {
            let base = Int32(out.positions.count)
            out.positions += p.positions; out.normals += p.normals; out.uv += p.uv; out.indices += p.indices.map { $0 + base }
        }
        return out
    }

    /// Runs smoothly through all points.
    static func smooth(_ p: [V3], _ each: Int = 6) -> [V3] {
        guard p.count > 2 else { return p }
        var out: [V3] = []
        for i in 0..<(p.count - 1) {
            let a = p[max(0, i - 1)], b = p[i], c = p[i + 1], d = p[min(p.count - 1, i + 2)]
            for k in 0..<each {
                let t = Double(k) / Double(each), t2 = t * t, t3 = t2 * t
                let one: V3 = b * 2 + (c - a) * t, two: V3 = (a * 2 - b * 5 + c * 4 - d) * t2, three: V3 = (b * 3 - a - c * 3 + d) * t3
                out.append((one + two + three) * 0.5)
            }
        }
        return out + [p[p.count - 1]]
    }

    /// An overhand knot in a cord that comes in from `way` and ends in two short tails.
    static func knot(_ at: V3, _ way: V3, _ r: Double) -> [MeshPart] {
        let d = way.unit, u = V3.cross(d, abs(d.z) < 0.9 ? V3(0, 0, 1) : V3(1, 0, 0)).unit, v = V3.cross(d, u), k = r * 0.86
        let loop: [V3] = (0..<44).map { (i: Int) -> V3 in
            let t = Double(i) / 44 * 2 * Double.pi, x = sin(t) + 2 * sin(2 * t), y = cos(t) - 2 * cos(2 * t), z = -sin(3 * t)
            return at + u * (x * k * 0.72) + d * (y * k * 0.72) + v * (z * k * 1.05)
        }
        return [wire(loop, r, closed: true, .cord)]
    }

    // MARK: Drawstrings

    func cords(_ s: BagSolid, _ k: Pinch) -> [MeshPart] {
        var out: [MeshPart] = []
        var open = self
        open.bag.pos = loose
        for side in [1.0, -1.0] {
            func place(_ y: Double, _ z: Double) -> V3 { ClothSim.gather(z == 0 ? open.bag.edge(V3(side * s.size.x / 2, y, 0)).at : open.on(V3(side * s.size.x / 2, y, z)).at, k, s.size) }
            func seam(_ y: Double, _ z: Double = 0) -> (at: V3, out: V3) {
                let p = place(y, z), up = place(y + 4, z) - place(y - 4, z), wide = place(y, z + 3) - place(y, z - 3), n = V3.cross(wide, up).unit
                return (p, n.x * side < 0 ? n * -1 : n)
            }
            let slit = seam(k.y), out0 = V3(side, 0, 0)
            if s.backpack {
                // down behind the bag as shoulder straps, through the tab at the bottom, and knotted under it
                let low = seam(30), eye = low.at + out0 * 11, r = 3.0
                let leg = V3(0, 1, 0)
                var path: [V3] = [low.at + V3(0, 0, 1.6) - out0 * 3, low.at + V3(0, 0, 1.6) + out0 * 1.5, low.at + V3(0, 0, 2.4) + out0 * 4.5]
                for q in 0...10 { let a = (130 - Double(q) * 26) * Double.pi / 180; path.append(eye + out0 * (cos(a) * 5.4) + V3(0, 0, sin(a) * 5.4)) }
                path += [low.at - V3(0, 0, 2.4) + out0 * 4.5, low.at - V3(0, 0, 1.6) + out0 * 1.5, low.at - V3(0, 0, 1.6) - out0 * 3]
                var rows = Self.rows(path, across: { _ in leg }, width: 20)
                for i in [0, 1, rows.count - 2, rows.count - 1] { rows[i].thick = 0.8 }
                out.append(Self.band(rows, half: 1.0, stitched: true))
                for (n, z) in [(0.0, -26.0), (1.0, -58.0)] {
                    let from = slit.at + V3(0, n * 3 - 1.5, 1.6 - n * 3.2), wide = s.size.x * (0.13 + 0.03 * n)
                    let line = [from - out0 * 6, from + out0 * 5, from + out0 * (wide * 0.6) + V3(0, -s.size.y * 0.07, z * 0.5),
                                V3(eye.x + side * wide * 0.55, eye.y + (slit.at.y - eye.y) * 0.52, z),
                                V3(eye.x + side * wide * 0.34, eye.y + (slit.at.y - eye.y) * 0.22, z * 0.62),
                                eye + V3(0, 13, 1.7 - n * 3.4 + z * 0.06), eye + V3(0, 0, 1.6 - n * 3.2), over(eye + V3(0, -14, 1.2 - n * 2.4), 7)]
                    out.append(Self.wire(Self.smooth(line, 7), r * 0.55 + 0.4, .cord))
                }
                // the knot and the ends may lie on the table, not in it
                func over(_ p: V3, _ least: Double) -> V3 { V3(p.x, max(p.y, least), p.z) }
                let knot = over(eye - V3(0, 15.5, 0), 6.5)
                out += Self.knot(knot, V3(0, -1, 0), 2.1)
                for n in [-1.0, 1.0] { out.append(Self.wire([knot + V3(n * 1, -2, 0), over(knot + V3(n * 3.5, -6, n), 2.4), over(knot + V3(n * 7, -10, n * 2), 2.2)], 2.0, .cord)) }
            } else {
                // out of the slit, over the shoulder of the bag and down its side
                let drop = min(s.size.y * 0.42, 120)
                for (n, z) in [(1.0, 1.0), (0.8, -1.0)] {
                    let r = 2.3, from = slit.at + V3(0, 0, z * 3)
                    var line = [from - out0 * 8, from - out0 * 1.5, from + out0 * 4.5 + V3(0, -0.8, z * 0.8)]
                    let steps = 7
                    for q in 1...steps {
                        // on the cloth, wherever its folds go
                        let f = Double(q) / Double(steps), p = seam(k.y - drop * n * f, z * min(s.size.z * 0.3, 4 + 8 * f))
                        line.append(p.at + p.out * (r + 1.2) + V3(side * 3 * (1 - f) * (1 - f), 0, 0))
                    }
                    out.append(Self.wire(Self.smooth(line, 8), r, .cord))
                    let end = line[line.count - 1], way = (end - line[line.count - 2]).unit, at = end + way * 4 + V3(side * 2.4, 0, 0)
                    out += Self.knot(at, way, r)
                    out.append(Self.wire([at + way * 2, at + way * 9 + V3(side * 0.6, 0, z * 0.6), at + way * 17 + V3(side * 0.4, 0, z * 1.8)], r, .cord))
                }
            }
        }
        // one mesh for all cords, one for both tabs
        let cord = out.filter { $0.material == .cord }, cloth = out.filter { $0.material != .cord }
        return [Self.merge(cord)] + (cloth.isEmpty ? [] : [Self.merge(cloth)])
    }

    // MARK: Zip slider

    /// Slider with its bridge and a pull that lies on the zip.
    static func slider(_ at: V3, along x: V3, up y: V3) -> MeshPart {
        let z = V3.cross(x, y).unit, o = at + y * 0.5
        func p(_ a: Double, _ b: Double, _ c: Double) -> V3 { o + x * a + y * b + z * c }
        /// A piece with rounded edges and a gently domed top, so that light runs over it. `shape` seen from above.
        func plate(_ shape: [V2], _ low: Double, _ high: Double, _ soft: Double, dome: Double) -> MeshPart {
            var m = MeshPart(material: .metal)
            let n = shape.count, mid = shape.reduce(V2(0, 0)) { $0 + $1 } * (1 / Double(n))
            let rings: [(Double, Double, Double, Double)] = [(1, low, 0, -1), (soft, low, 0, -1), (soft * 0.3, low + soft * 0.3, 0.7, -0.7), (0, low + soft, 1, 0), (0, high - soft, 1, 0), (soft * 0.3, high - soft * 0.3, 0.7, 0.7), (soft, high, 0.34, 1)]
            for (k, r) in rings.enumerated() { for i in 0...n {
                let q = shape[i % n], a = shape[(i + n - 1) % n], b = shape[(i + 1) % n], t = (b - a).unit, out2 = V2(t.y, -t.x), flat = k == 0
                let e = flat ? mid : q - out2 * r.0
                m.positions.append(p(e.x, r.1, e.y)); m.normals.append((x * (out2.x * r.2) + z * (out2.y * r.2) + y * r.3).unit); m.uv.append(V2(0, 0))
            } }
            // from the rim up to the middle
            let steps = 5
            for s in 1...steps { for i in 0...n {
                let q = shape[i % n], a = shape[(i + n - 1) % n], b = shape[(i + 1) % n], t = (b - a).unit, out2 = V2(t.y, -t.x)
                let f = 1 - Double(s) / Double(steps), rim = q - out2 * soft, e = mid + (rim - mid) * f, lean = 0.34 * f
                m.positions.append(p(e.x, high + dome * (1 - f * f), e.y)); m.normals.append((x * (out2.x * lean) + z * (out2.y * lean) + y).unit); m.uv.append(V2(0, 0))
            } }
            let w = Int32(n + 1)
            for k in 0..<Int32(rings.count - 1 + steps) { for i in 0..<Int32(n) { let a = k * w + i, b = a + 1, c = a + w, d = c + 1; m.indices += [a, c, b, b, c, d] } }
            for t in stride(from: 0, to: m.indices.count, by: 3) {
                let i = Int(m.indices[t]), j = Int(m.indices[t + 1]), k = Int(m.indices[t + 2])
                let g = V3.cross(m.positions[j] - m.positions[i], m.positions[k] - m.positions[i])
                if V3.dot(g, m.normals[i] + m.normals[j] + m.normals[k]) < 0 { m.indices.swapAt(t + 1, t + 2) }
            }
            return m
        }
        func round(_ cx: Double, _ a: Double, _ b: Double, _ e: Double) -> [V2] {
            (0..<28).map { (i: Int) -> V2 in
                let t = -Double(i) / 28 * 2 * Double.pi, c = cos(t), s = sin(t)
                return V2(cx + (c < 0 ? -1 : 1) * pow(abs(c), e) * a, (s < 0 ? -1 : 1) * pow(abs(s), e) * b)
            }
        }
        var body = round(0, 5.6, 4.6, 0.55)
        // narrower where the teeth come together
        body = body.map { V2($0.x, $0.y * (0.86 + 0.14 * min(1, max(0, 0.5 - $0.x / 8)))) }
        var parts = [plate(body, 0, 2.4, 0.8, dome: 0.45)]
        parts.append(wire(smooth([p(-3.6, 2.2, 0), p(-2.9, 4.2, 0), p(0, 5, 0), p(2.9, 4.2, 0), p(3.6, 2.2, 0)], 4), 0.95))
        // the pull: a ring around the bridge that widens into a flat tag
        let ring: [V3] = (0..<24).map { (i: Int) -> V3 in let t = Double(i) / 24 * 2 * Double.pi; return p(3.2 + cos(t) * 3.4, 3.5 - (cos(t) + 1) * 0.35, sin(t) * 2.5) }
        parts.append(wire(ring, 0.8, closed: true))
        parts.append(plate(round(14.2, 8, 2.9, 0.62), 1.9, 3.3, 0.6, dome: 0.4))
        return merge(parts)
    }
}
