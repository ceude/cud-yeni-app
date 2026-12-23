import Foundation

/// Triangles for the graphics chip, in millimetres.
struct FilmMesh: Equatable {
    var pos: [SIMD3<Float>] = [], nrm: [SIMD3<Float>] = [], uv: [SIMD2<Float>] = [], index: [Int32] = []

    static func f(_ v: V3) -> SIMD3<Float> { SIMD3<Float>(Float(v.x), Float(v.y), Float(v.z)) }
    static func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
        let x: Float = a.y * b.z - a.z * b.y, y: Float = a.z * b.x - a.x * b.z, z: Float = a.x * b.y - a.y * b.x
        return SIMD3<Float>(x, y, z)
    }
    static func unit(_ v: SIMD3<Float>) -> SIMD3<Float> {
        let l: Float = (v.x * v.x + v.y * v.y + v.z * v.z).squareRoot()
        return l > 1e-7 ? v / l : SIMD3<Float>(0, 1, 0)
    }
}

extension Film.Sheet {
    /// Where every point of the sheet is, and which way its right side faces there.
    func solve(_ t: Double) -> (pos: [SIMD3<Float>], nrm: [SIMD3<Float>]) {
        let p: [SIMD3<Float>] = flat.map { FilmMesh.f(pose($0, t)) }
        return (p, normals(p))
    }

    func normals(_ p: [SIMD3<Float>]) -> [SIMD3<Float>] {
        var n = [SIMD3<Float>](repeating: SIMD3<Float>(0, 0, 0), count: p.count)
        for i in stride(from: 0, to: index.count, by: 3) {
            let a = Int(index[i]), b = Int(index[i + 1]), c = Int(index[i + 2])
            let u: SIMD3<Float> = p[b] - p[a], v: SIMD3<Float> = p[c] - p[a]
            let face: SIMD3<Float> = FilmMesh.cross(v, u)
            n[a] += face; n[b] += face; n[c] += face
        }
        return n.map(FilmMesh.unit)
    }
}

extension Film.Thread {
    /// How far the seam has come, counted in stitches.
    func done(_ t: Double) -> Double { Double(dashes.count) * act.steady(t) }

    /// The seam so far: every stitch a small rounded bar whose ends dip into the cloth.
    func mesh(_ s: Film.Sheet, _ t: Double) -> FilmMesh {
        let show = done(t), whole = min(dashes.count, Int(show + 0.001)), part = show - Double(whole)
        var m = FilmMesh()
        let sides = 6, rings: [(at: Double, r: Double, dip: Double)] = [(0, 0.35, 0.9), (0.16, 1, 0), (0.84, 1, 0), (1, 0.35, 0.9)]
        let n = whole + (part > 0.05 && whole < dashes.count ? 1 : 0)
        m.pos.reserveCapacity(n * sides * rings.count); m.nrm.reserveCapacity(n * sides * rings.count); m.index.reserveCapacity(n * sides * (rings.count - 1) * 6)
        let wide: Double = width * 0.75, tall: Double = width * 0.55
        for i in 0..<n {
            let d = dashes[i], end: V2 = i < whole ? d.1 : V2.lerp(d.0, d.1, part)
            let ua: V3 = s.up(d.0, t) * side, ub: V3 = s.up(end, t) * side
            let a: V3 = s.pose(d.0, t) + ua * lift, b: V3 = s.pose(end, t) + ub * lift, along: V3 = b - a
            if along.length < 0.05 { continue }
            let up: V3 = (ua + ub).unit, across: V3 = V3.cross(up, along).unit, rise: V3 = V3.cross(along, across).unit
            let base = Int32(m.pos.count)
            for r in rings {
                let mid: V3 = a + along * r.at - rise * (r.dip * lift)
                for k in 0..<sides {
                    let ang: Double = Double(k) / Double(sides) * 2 * Double.pi, c = cos(ang), h = sin(ang)
                    let out: V3 = across * (c * wide * r.r) + rise * (h * tall * r.r)
                    m.pos.append(FilmMesh.f(mid + out))
                    m.nrm.append(FilmMesh.f((across * (c / wide) + rise * (h / tall)).unit))
                }
            }
            for j in 0..<(rings.count - 1) { for k in 0..<sides {
                let p = base + Int32(j * sides + k), q = base + Int32(j * sides + (k + 1) % sides), w = Int32(sides)
                m.index += [p, q, p + w, q, q + w, p + w]
            } }
        }
        return m
    }

    /// Where the tool is, which way is up there, and which way the seam runs.
    func head(_ s: Film.Sheet, _ t: Double) -> (at: V3, up: V3, along: V3)? {
        guard !dashes.isEmpty else { return nil }
        let x = done(t), last = Double(dashes.count) - 0.001
        func flat(_ k: Double) -> V2 {
            let c = min(last, max(0, k)), i = Int(c)
            return V2.lerp(dashes[i].0, i + 1 < dashes.count && (dashes[i + 1].0 - dashes[i].1).length < (dashes[i].1 - dashes[i].0).length ? dashes[i + 1].0 : dashes[i].1, c - Double(i))
        }
        let q = V2.lerp(flat(x - 0.5), flat(x + 0.5), 0.5)
        let ahead: V3 = s.pose(flat(x + 2), t), behind: V3 = s.pose(flat(x - 2), t)
        let way: V3 = (ahead - behind).unit
        guard way.length > 0.5 else { return nil }
        return (s.pose(q, t), s.up(q, t) * side, way)
    }

    /// 0...1: the tool comes down where the seam starts and lifts off where it ends.
    func present(_ t: Double) -> Double {
        if tool == .none || t <= act.from || t >= act.to { return 0 }
        let soft = min(0.28, (act.to - act.from) / 3)
        return Ease.smooth((t - act.from) / soft) * Ease.smooth((act.to - t) / soft)
    }
}

extension Film.Rope {
    /// A round cord along its path; the frame is carried along, so the twist of the cord stays put.
    func mesh(_ t: Double, sides: Int = 10) -> FilmMesh {
        let c = path(t)
        guard c.count > 1 else { return FilmMesh() }
        // rounded between the given points
        var p: [V3] = []
        for i in 0..<(c.count - 1) {
            let a = c[max(i - 1, 0)], b = c[i], d = c[i + 1], e = c[min(i + 2, c.count - 1)], n = max(1, min(4, Int((d - b).length / (radius * 1.6))))
            for k in 0..<n {
                let u = Double(k) / Double(n), u2 = u * u, u3 = u2 * u
                let w0: Double = -0.5 * u3 + u2 - 0.5 * u, w1: Double = 1.5 * u3 - 2.5 * u2 + 1, w2: Double = -1.5 * u3 + 2 * u2 + 0.5 * u, w3: Double = 0.5 * u3 - 0.5 * u2
                p.append(a * w0 + b * w1 + d * w2 + e * w3)
            }
        }
        p.append(c[c.count - 1])
        p = p.enumerated().filter { $0.offset == 0 || ($0.element - p[$0.offset - 1]).length > 0.01 }.map(\.element)
        guard p.count > 1 else { return FilmMesh() }
        var m = FilmMesh(), run = 0.0
        var side = V3.cross((p[1] - p[0]).unit, V3(0, 1, 0))
        if side.length < 0.1 { side = V3(1, 0, 0) }
        for i in p.indices {
            let d: V3 = (p[min(i + 1, p.count - 1)] - p[max(i - 1, 0)]).unit
            side = (side - d * V3.dot(side, d)).unit
            let up: V3 = V3.cross(d, side)
            if i > 0 { run += (p[i] - p[i - 1]).length }
            for k in 0...sides {
                let a: Double = Double(k) / Double(sides) * 2 * Double.pi, out: V3 = side * cos(a) + up * sin(a)
                m.pos.append(FilmMesh.f(p[i] + out * radius)); m.nrm.append(FilmMesh.f(out))
                m.uv.append(SIMD2<Float>(Float(run), Float(Double(k) / Double(sides) * 12)))
            }
            if i > 0 {
                let w = Int32(sides + 1), b = Int32(m.pos.count) - 2 * w
                for k in 0..<Int32(sides) { m.index += [b + k, b + k + w, b + k + 1, b + k + 1, b + k + w, b + k + w + 1] }
            }
        }
        return m
    }
}
