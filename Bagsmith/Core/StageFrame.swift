import Foundation

/// Everything the scene needs for one version of the bag, computed off the main thread.
struct StageFrame {
    struct Part {
        var key: String
        var material: MeshPart.Material
        var pos: [SIMD3<Float>], nrm: [SIMD3<Float>], flat: [SIMD3<Float>]
        var uv: [SIMD2<Float>], shade: [SIMD4<Float>]
        /// The shade on the side that faces into the bag.
        var inner: [SIMD4<Float>] = []
        /// How far behind the outside the inside lies, less where the bag is thin.
        var depth: [Float] = []
        /// From the cloth itself to the inside; the strips have none.
        var back: [SIMD3<Float>] = []
        var index: [Int32]
        /// How many entries of `index` are the cloth itself; strips along its edges follow.
        var cloth: Int
        /// So many points keep their places while the bag changes its size; a few more follow.
        var whole = 0
        var stitches: [Stitch]
        /// The lining lies behind all of it, so its back is never seen.
        var backed: Bool { !depth.isEmpty && index.prefix(cloth).allSatisfy { depth[Int($0)] > Self.least } }
        /// Where the bag is as thin as its cloth nobody sees the inside, and there it could show through.
        static let least: Float = 0.25
    }
    /// One visible stitch: both ends as weights of the triangle it lies on, so it follows the cloth.
    struct Stitch { var tri: SIMD3<Int32>; var a: SIMD3<Float>; var b: SIMD3<Float> }
    var parts: [Part]
    var low: SIMD3<Float>, high: SIMD3<Float>
    var flatSize: SIMD2<Float>, flatCentre: Float
    var solid: SIMD3<Float>
    var spec: BagSpec
    var pocket: Pocket?
    /// How dark the table is around the bag.
    var ground: Relief.Ground

    /// The patch pocket on the lining. Every point hangs on a triangle of the bag's cloth, so it follows the bag.
    struct Pocket {
        var host: String
        var part: Part
        var across: Int
        var hang: [(tri: SIMD3<Int32>, w: SIMD3<Float>)]
        /// Which side of the bag it is on, as an angle around the vertical axis.
        var side: Float
    }

    static func f(_ v: V3) -> SIMD3<Float> { SIMD3(Float(v.x), Float(v.y), Float(v.z)) }

    static func make(_ spec: BagSpec, quick: Bool = false) -> StageFrame {
        let bag = Drafter.build(spec)
        var m = quick ? ClothSim.settle(bag.solid, steps: 26, iterations: 6) : ClothSim.settle(bag.solid)
        let light = Relief.finish(&m, bag, quick: quick)
        let parts = m.parts.enumerated().map { (number: Int, p: MeshPart) -> Part in
            var stitches: [Stitch] = []
            if case .cloth(let id, .outer) = p.material, let piece = bag.piece(id) {
                let room = light.room[number]
                // not where a flap lies on top
                stitches = sew(p, piece, count: light.cloth[number]).filter { (s: Stitch) -> Bool in min(room[Int(s.tri.x)].y, room[Int(s.tri.y)].y, room[Int(s.tri.z)].y) > 5 }
            }
            if case .cloth(let id, .outer) = p.material, let wide = bag.solid.straps.first?.width {
                for q in bag.solid.squares where q.piece == id {
                    let x: Double = wide / 2 - 3.2, a = q.at + V2(-x, 2.5), b = q.at + V2(x, 2.5), c = q.at + V2(x, 26), d = q.at + V2(-x, 26)
                    for l in [(a, b), (b, c), (c, d), (d, a), (a, c), (b, d)] { row(p, l.0, l.1, count: light.cloth[number], &stitches) }
                }
            }
            for r in p.rows { row(p, r.0, r.1, count: light.cloth[number], &stitches) }
            return Part(key: "\(p.material)#\(number)", material: p.material, pos: p.positions.map(f), nrm: p.normals.map(f), flat: p.flat.map(f),
                        uv: p.uv.map { SIMD2(Float($0.x), Float($0.y)) }, shade: light.out[number], inner: light.inside[number], depth: light.room[number].map { Relief.thick($0.x) }, back: light.back[number], index: p.indices, cloth: light.cloth[number], whole: light.whole[number], stitches: stitches)
        }
        let made: Pocket? = bag.piece(.pocket).flatMap { sewPocket($0, bag, m, parts) }
        return StageFrame(parts: parts, low: f(m.low), high: f(m.high), flatSize: SIMD2(Float(m.flatSize.x), Float(m.flatSize.y)), flatCentre: Float(m.flatCentre),
                          solid: f(bag.solid.size), spec: spec, pocket: made, ground: light.ground)
    }
}

extension StageFrame {
    /// Hangs the pocket below the top edge, centred on the back, just as the steps say.
    static func sewPocket(_ piece: CutPiece, _ bag: BagPattern, _ m: BagMesh, _ parts: [Part]) -> Pocket? {
        let id: PieceID = bag.piece(.side) == nil ? .panel : .side
        guard let host = m.parts.firstIndex(where: { $0.material == .cloth(id, .outer) }), let wall = bag.piece(id) else { return nil }
        let p = m.parts[host], size = Box2(piece.stitch), whole = Box2(wall.stitch), below = bag.pocketDrop
        let middle: Double
        if id == .panel { middle = (whole.minX + whole.maxX) / 2 } else {
            // a round bag has no back panel: take the spot furthest back, clear of the side seam
            let row = p.uv.indices.filter { abs(p.uv[$0].y - below - size.h / 2) < whole.h / 6 }
            guard let back = row.min(by: { p.positions[$0].z < p.positions[$1].z }) else { return nil }
            let edge: Double = size.w / 2 + 8
            middle = min(max(p.uv[back].x, whole.minX + edge), max(whole.minX + edge, whole.maxX - edge))
        }
        // two equal halves share their flat coordinates, so keep to the one at the back
        let two = id == .panel || wall.quantity[.outer] == 2
        let nu = 13, nv = 11
        var hang: [(tri: SIMD3<Int32>, w: SIMD3<Float>)] = [], uv: [V2] = [], at = V3(0, 0, 0)
        for j in 0..<nv { for i in 0..<nu {
            let local = V2(size.minX + size.w * Double(i) / Double(nu - 1), size.minY + size.h * Double(j) / Double(nv - 1))
            let q = V2(middle - size.w / 2 + local.x - size.minX, whole.minY + below + local.y - size.minY)
            var best = -Double.infinity, tri = SIMD3<Int32>(0, 0, 0), w = SIMD3<Float>(1, 0, 0)
            for t in stride(from: 0, to: parts[host].cloth, by: 3) {
                let ia = p.indices[t], ib = p.indices[t + 1], ic = p.indices[t + 2]
                if two && p.positions[Int(ia)].z + p.positions[Int(ib)].z + p.positions[Int(ic)].z > 0 { continue }
                let A = p.uv[Int(ia)], ab: V2 = p.uv[Int(ib)] - A, ac: V2 = p.uv[Int(ic)] - A, d: V2 = q - A
                let det: Double = ab.x * ac.y - ab.y * ac.x
                if abs(det) < 1e-6 { continue }
                let v: Double = (d.x * ac.y - d.y * ac.x) / det
                let u: Double = (ab.x * d.y - ab.y * d.x) / det
                let least: Double = min(v, u, 1 - v - u)
                if least > best { best = least; tri = SIMD3<Int32>(ia, ib, ic); w = SIMD3<Float>(Float(1 - v - u), Float(v), Float(u)) }
                if least >= 0 { break }
            }
            guard best > -0.5 else { return nil }
            hang.append((tri, w)); uv.append(local)
            at = at + p.positions[Int(tri.x)]
        } }
        var index: [Int32] = [], shade: [SIMD4<Float>] = []
        for j in 0..<nv { for i in 0..<nu {
            let rim = i == 0 || i == nu - 1 || j == nv - 1, v: Float = rim ? 0.74 : 1
            shade.append(SIMD4<Float>(v, v, v, 1))
            if i + 1 < nu, j + 1 < nv { let a = Int32(j * nu + i), n = Int32(nu); index += [a, a + 1, a + n, a + 1, a + n + 1, a + n] }
        } }
        // stitched down along the sides and the bottom, hemmed at the top
        var sewn = piece
        sewn.tags = piece.tags.map { $0 == .top ? .top : .zip }
        let flat = MeshPart(material: .cloth(.pocket, .lining), positions: [], normals: [], uv: uv, flat: [], indices: index)
        let part = Part(key: "pocket", material: .cloth(.pocket, .lining), pos: [], nrm: [], flat: [], uv: uv.map { SIMD2(Float($0.x), Float($0.y)) }, shade: shade, index: index, cloth: index.count, stitches: sew(flat, sewn, count: index.count))
        return Pocket(host: parts[host].key, part: part, across: nu, hang: hang, side: Float(atan2(at.x, at.z)))
    }

    /// Topstitching along the edges where the steps ask for it.
    static func sew(_ p: MeshPart, _ piece: CutPiece, count: Int) -> [Stitch] {
        let s = piece.stitch, n = s.count
        var out: [Stitch] = [], run = 0.0
        for j in 0..<n {
            guard let deep = topstitch(piece, j) else { continue }
            let e: V2 = s[(j + 1) % n] - s[j], len: Double = e.length, d: V2 = e.unit
            if len < 0.5 { continue }
            let a: V2 = s[j] + V2(-d.y, d.x) * deep
            // the last stitch ends inside the seam
            let first: Double = topstitch(piece, (j + n - 1) % n) == nil ? 1.6 : 0, last: Double = topstitch(piece, (j + 1) % n) == nil ? 1.6 : 0
            row(p, a, a + d * len, count: count, run: run, trim: (first, last), &out)
            run += len
        }
        return out
    }

    /// How far from this side of a piece the topstitching runs, if there is any.
    static func topstitch(_ piece: CutPiece, _ j: Int) -> Double? {
        let t = piece.tags[j]
        guard t == .top || t == .zip || (t == .curve && (piece.id == .flap || piece.id == .back)) else { return nil }
        return piece.allow[j] >= 30 ? piece.allow[j] - 10 : 3
    }

    /// One straight row of stitches from `a` to `b` on the flat piece.
    static func row(_ p: MeshPart, _ a: V2, _ b: V2, count: Int, run: Double = 0, trim: (Double, Double) = (0, 0), _ out: inout [Stitch]) {
        let pitch = 3.8, long = 2.5, len: Double = (b - a).length, d: V2 = (b - a).unit
            let low = Box2([a, b])
            for i in stride(from: 0, to: count, by: 3) {
                let ia = p.indices[i], ib = p.indices[i + 1], ic = p.indices[i + 2]
                let A = p.uv[Int(ia)], B = p.uv[Int(ib)], C = p.uv[Int(ic)]
                if max(A.x, B.x, C.x) < low.minX || min(A.x, B.x, C.x) > low.maxX || max(A.y, B.y, C.y) < low.minY || min(A.y, B.y, C.y) > low.maxY { continue }
                let ab: V2 = B - A, ac: V2 = C - A
                let det: Double = ab.x * ac.y - ab.y * ac.x
                if abs(det) < 1e-6 { continue }
                func weights(_ q: V2) -> SIMD3<Float> {
                    let w: V2 = q - A
                    let v: Double = (w.x * ac.y - w.y * ac.x) / det
                    let u: Double = (ab.x * w.y - ab.y * w.x) / det
                    return SIMD3<Float>(Float(1 - v - u), Float(v), Float(u))
                }
                let along = [A, B, C].map { (q: V2) -> Double in (q.x - a.x) * d.x + (q.y - a.y) * d.y }
                let from: Double = max(trim.0, along.min()!), to: Double = min(len - trim.1, along.max()!)
                if from > to { continue }
                var k: Double = ((from + run) / pitch).rounded(.up)
                while k * pitch - run <= to {
                    let mid: Double = k * pitch - run
                    let w = weights(a + d * mid)
                    if w.min() >= -1e-5 { out.append(Stitch(tri: SIMD3<Int32>(ia, ib, ic), a: weights(a + d * (mid - long / 2)), b: weights(a + d * (mid + long / 2)))) }
                    k += 1
                }
            }
    }
}
