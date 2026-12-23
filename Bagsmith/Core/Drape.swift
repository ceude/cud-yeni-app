import Foundation

/// Lays flaps and cuffs over the settled bag. Every line of cloth keeps its true length: it starts on the edge it is sewn or folded at,
/// crosses the opening and follows whatever is below it.
struct Drape {
    var pos: [V3], start: [V3], skin: [V3]
    /// Borders of the body's patches, as pairs of points.
    var edges: [(Int, Int)] = []
    /// Triangles that face the front.
    private var front: [(V3, V3, V3)] = []

    init(pos: [V3], start: [V3], tris: [(Int, Int, Int)], edges: [(Int, Int)]) {
        self.pos = pos; self.start = start; self.edges = edges
        var n = [V3](repeating: V3(0, 0, 0), count: pos.count)
        for (a, b, c) in tris {
            let m = V3.cross(pos[b] - pos[a], pos[c] - pos[a])
            n[a] = n[a] + m; n[b] = n[b] + m; n[c] = n[c] + m
            if m.z > 0.15 * m.length { front.append((pos[a], pos[b], pos[c])) }
        }
        skin = n.map(\.unit)
    }

    /// Where a point that was drawn on an edge of the bag is once the cloth has settled, and which way is out there.
    func edge(_ p: V3) -> (at: V3, out: V3) {
        var near = Double.infinity, at = p, out = V3(0, 0, 1)
        for (a, b) in edges {
            let d = start[b] - start[a], l = V3.dot(d, d)
            let t: Double = l < 1e-9 ? 0 : min(1, max(0, V3.dot(p - start[a], d) / l))
            let g = start[a] + d * t - p, far = V3.dot(g, g)
            if far < near - 1e-9 { near = far; at = t <= 1e-9 ? pos[a] : (t >= 1 - 1e-9 ? pos[b] : V3.lerp(pos[a], pos[b], t)); out = V3.lerp(skin[a], skin[b], t).unit }
        }
        return (at, out)
    }

    /// The front of the bag at `x`, `y`: how far forward it is.
    private func depth(_ x: Double, _ y: Double) -> Double? {
        var best: Double?
        for (a, b, c) in front {
            if x < min(a.x, b.x, c.x) || x > max(a.x, b.x, c.x) || y < min(a.y, b.y, c.y) || y > max(a.y, b.y, c.y) { continue }
            let e = b - a, f = c - a, det = e.x * f.y - e.y * f.x
            if abs(det) < 1e-9 { continue }
            let u = ((x - a.x) * f.y - (y - a.y) * f.x) / det, v = (e.x * (y - a.y) - e.y * (x - a.x)) / det
            if u < -1e-6 || v < -1e-6 || u + v > 1.000001 { continue }
            let z = a.z + e.z * u + f.z * v
            if z > best ?? -.infinity { best = z }
        }
        return best
    }

    private static func measure(_ p: [V3]) -> [Double] { var l = [0.0]; for i in 1..<p.count { l.append(l[i - 1] + (p[i] - p[i - 1]).length) }; return l }
    private struct Line {
        var p: [V3], l: [Double]
        init(_ p: [V3]) { self.p = p; l = Drape.measure(p) }
        func at(_ s: Double) -> V3 {
            var lo = 0, hi = p.count - 1
            while hi - lo > 1 { let m = (lo + hi) / 2; if l[m] <= s { lo = m } else { hi = m } }
            let d = l[hi] - l[lo]
            return V3.lerp(p[lo], p[hi], d < 1e-9 ? 0 : (s - l[lo]) / d)
        }
    }

    /// A flap: from the back edge over the opening and down the front.
    func flap(flat: [V2], space: [V3], nu: Int, off o: Double = 3.4) -> [V3] {
        let row = Array(flat[0..<nu]), long = flat.map { abs($0.y - row[0].y) }.max()!
        let from = (0..<nu).map { edge(space[$0]).at }
        // the front edge of the opening, seen from above
        let rim: [V3] = from.map { (b: V3) -> V3 in
            var best: V3?
            for (i, j) in edges where start[i].z > 0.3 || start[j].z > 0.3 {
                let p = pos[i], q = pos[j], d = q.x - p.x
                if abs(d) < 1e-6 { continue }
                let t = (b.x - p.x) / d
                if t < -0.02 || t > 1.02 { continue }
                let c = V3.lerp(p, q, t)
                if c.y > (best?.y ?? (b.y - 40)) + 6 || (abs(c.y - (best?.y ?? c.y)) <= 6 && c.z > (best?.z ?? -.infinity)) { best = c }
            }
            return V3(b.x, (best?.y ?? b.y) + 0.8, max(b.z, best?.z ?? b.z) + o)
        }
        let straight = zip(from, rim).map { ($1 - $0).length }, mean = straight.reduce(0, +) / Double(nu)
        let lines = (0..<nu).map { (i: Int) -> Line in
            let a = from[i], b = rim[i], want = max(straight[i], (straight[i] + mean) / 2)
            func over(_ k: Double) -> [V3] {
                let p = a + (b - a) * 0.12 + V3(0, k, 0), q = b + V3(0, k, 0), n = max(8, Int(straight[i] / 3))
                return (0...n).map { (j: Int) -> V3 in
                    let t = Double(j) / Double(n), m = 1 - t
                    return a * (m * m * m) + p * (3 * m * m * t) + q * (3 * m * t * t) + b * (t * t * t)
                }
            }
            var lo = 4.0, hi = 60.0
            if Self.measure(over(lo)).last! < want { for _ in 0..<18 { let m = (lo + hi) / 2; if Self.measure(over(m)).last! < want { lo = m } else { hi = m } } }
            var p = over(lo), done = Self.measure(p).last!, z = b.z
            let step = 2.5
            while done < long + 12 {
                let y = p.last!.y - step
                // lies on the front, and is too stiff to fall into every dent
                let next = max((depth(b.x, y) ?? -.infinity) + o, z - step * 0.3)
                done += V2(step, next - z).length; z = next
                p.append(V3(b.x, y, z))
            }
            return Line(p)
        }
        let x0 = row[0].x, wide = row[nu - 1].x - x0
        return flat.indices.map { (k: Int) -> V3 in
            let c = min(Double(nu - 1), max(0, (flat[k].x - x0) / wide * Double(nu - 1))), i = min(nu - 2, Int(c)), s = abs(flat[k].y - row[0].y)
            if s < 1e-9 && abs(c - c.rounded()) < 1e-6 { return from[Int(c.rounded())] }
            return V3.lerp(lines[i].at(s), lines[i + 1].at(s), c - Double(i))
        }
    }

    /// A cuff: from inside the top edge around it and down the outside of its wall.
    func cuff(flat: [V2], nu: Int, wall: [Int], off o: Double = 2.8) -> [V3] {
        let rows = wall.count / nu, inside = 1.75
        var out = [V3](repeating: V3(0, 0, 0), count: flat.count)
        for i in 0..<nu {
            func way(_ k: Int) -> V3 { let n = skin[wall[k * nu + i]]; return V3(n.x, 0, n.z).unit }
            let top = pos[wall[i]], n = way(0), r = (o + inside) / 2
            // it is one cloth with the lining: its beginning hides behind it, so no edge shows inside
            var p = [top - n * 0.3 - V3(0, 1.8, 0)]
            for q in 0...8 { let a = Double(q) / 8 * Double.pi; p.append(top + n * ((o - inside) / 2 - cos(a) * r) + V3(0, sin(a) * r, 0)) }
            for k in 1..<rows { p.append(pos[wall[k * nu + i]] + way(k) * o) }
            let line = Line(p)
            for j in 0..<(flat.count / nu) { out[j * nu + i] = line.at(abs(flat[j * nu + i].y - flat[i].y)) }
        }
        return out
    }
}
