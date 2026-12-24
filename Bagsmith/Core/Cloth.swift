import Foundation

/// One drawable part of the finished bag. `uv` is the position on the flat piece in millimetres, so a print on the
/// fabric shows up at its true size and place.
struct MeshPart {
    enum Material: Hashable { case cloth(PieceID, Cloth), zip, strap, cord, metal }
    var material: Material
    var positions: [V3] = []
    var normals: [V3] = []
    var uv: [V2] = []
    /// The same points when the bag is unfolded into its pieces, laid out side by side facing the viewer.
    var flat: [V3] = []
    var indices: [Int32] = []
    /// The same points before a cord pulls the bag together; empty without one.
    var loose: [V3] = []
    /// Rows of stitches on a strap, from and to on the flat piece.
    var rows: [(V2, V2)] = []
    /// Straps and cords are made of rings with this many points.
    var ring = 0
}

struct BagMesh {
    var parts: [MeshPart]
    var low: V3, high: V3
    /// Size of the unfolded layout, centred on (0, flatCentre).
    var flatSize = V2(0, 0)
    var flatCentre = 0.0
    /// Largest stretch between the flat fabric and the settled bag, 0.02 = 2 %.
    var strain: Double
}

/// Sews the patches together where they meet and lets them settle like filled fabric: position-based dynamics with
/// stretch limits from the real flat sizes, a little pressure from inside, gravity and a table underneath.
enum ClothSim {
    static func settle(_ solid: BagSolid, steps: Int = 48, iterations: Int = 7) -> BagMesh {
        var pos: [V3] = []
        var index: [SIMD3<Int64>: Int] = [:]
        struct Grid { var ids: [Int]; var flat: [V2]; var nu: Int; var nv: Int; var flip: Bool }
        var grids: [Grid] = []
        var free: [Bool] = []       // draped points follow later
        let centre = V3(0, solid.size.y / 2, 0)

        for p in solid.patches {
            let nu = p.us.count, nv = p.vs.count
            var ids: [Int] = [], flat: [V2] = [], space: [V3] = []
            ids.reserveCapacity(nu * nv)
            for v in p.vs { for u in p.us {
                let (f, s) = p.map(u, v)
                flat.append(f); space.append(s)
                if p.draped {
                    ids.append(pos.count); pos.append(s); free.append(false)
                } else {
                    let key = SIMD3<Int64>(Int64(((s.x + 0.0713) * 5).rounded()), Int64(((s.y + 0.0713) * 5).rounded()), Int64(((s.z + 0.0713) * 5).rounded()))
                    if let i = index[key] { ids.append(i) } else { index[key] = pos.count; ids.append(pos.count); pos.append(s); free.append(true) }
                }
            } }
            // which way is out
            let mu = min(nu / 2, nu - 2), mv = min(nv / 2, nv - 2)
            let a = space[mv * nu + mu], b = space[mv * nu + mu + 1], c = space[(mv + 1) * nu + mu]
            let n = V3.cross(b - a, c - a)
            let ref = p.draped ? V3(a.x * 0.2, (a.y - centre.y) * 0.4, a.z) : a - centre
            var flip = V3.dot(n, ref) < 0
            if p.draped, case .flap = p.hang {
                // seen from the front it lies as on paper, or turned half around
                let e: V2 = flat[mv * nu + mu + 1] - flat[mv * nu + mu], f: V2 = flat[(mv + 1) * nu + mu] - flat[mv * nu + mu]
                flip = e.x * f.y - e.y * f.x > 0
            }
            grids.append(Grid(ids: ids, flat: flat, nu: nu, nv: nv, flip: flip))
        }

        // springs
        var ca: [Int32] = [], cb: [Int32] = [], rest: [Double] = [], stiff: [Double] = []
        for (g, p) in zip(grids, solid.patches) where !p.draped {
            func add(_ i: Int, _ j: Int, _ k: Double, flat: Bool) {
                let a = g.ids[i], b = g.ids[j]
                guard a != b else { return }
                let r = flat ? (g.flat[i] - g.flat[j]).length : (pos[a] - pos[b]).length
                ca.append(Int32(a)); cb.append(Int32(b)); rest.append(r); stiff.append(k)
            }
            for v in 0..<g.nv { for u in 0..<g.nu {
                let i = v * g.nu + u
                if u + 1 < g.nu { add(i, i + 1, 1, flat: true) }
                if v + 1 < g.nv { add(i, i + g.nu, 1, flat: true) }
                if u + 1 < g.nu, v + 1 < g.nv { add(i, i + g.nu + 1, 0.5, flat: true); add(i + 1, i + g.nu, 0.5, flat: true) }
                if u + 2 < g.nu { add(i, i + 2, 0.12, flat: false) }
                if v + 2 < g.nv { add(i, i + 2 * g.nu, 0.12, flat: false) }
            } }
        }

        let n = pos.count, start = pos
        var last = pos
        let unit = max(solid.size.x, solid.size.y, solid.size.z) / 300
        var tris: [(Int, Int, Int)] = []
        for (g, p) in zip(grids, solid.patches) where !p.draped { eachTriangle(g.nu, g.nv, g.flip) { a, b, c in tris.append((g.ids[a], g.ids[b], g.ids[c])) } }

        // front and back of a thin bag must not pass through each other
        let thin = solid.size.z < 0.3 * min(solid.size.x, solid.size.y)
        // its seams, with all that is folded inside them, are stiff: they stay between front and back instead of buckling to one side
        let seam: [Bool] = start.map { (q: V3) -> Bool in thin && abs(q.z) <= 0.3 }
        let side: [Double] = start.map { (q: V3) -> Double in thin && abs(q.z) > 0.3 ? (q.z > 0 ? min(1.4, q.z) : max(-1.4, q.z)) : 0 }

        var force = [V3](repeating: V3(0, 0, 0), count: n)
        for step in 0..<steps {
            for i in 0..<n { force[i] = V3(0, 0, 0) }
            for (a, b, c) in tris {
                let m = V3.cross(pos[b] - pos[a], pos[c] - pos[a])
                force[a] = force[a] + m; force[b] = force[b] + m; force[c] = force[c] + m
            }
            let push = 0.42 * solid.pressure * unit * min(1, Double(step + 1) / 8)
            for i in 0..<n where free[i] {
                let v = (pos[i] - last[i]) * 0.86
                last[i] = pos[i]
                var q = pos[i] + v + force[i].unit * push
                q.y -= 0.16 * unit
                pos[i] = V3.lerp(q, start[i], solid.hold)
                if seam[i] { pos[i].z += (start[i].z - pos[i].z) * 0.3 }
            }
            pos.withUnsafeMutableBufferPointer { p in
                for _ in 0..<iterations {
                    for k in 0..<ca.count {
                        let a = Int(ca[k]), b = Int(cb[k])
                        let dx = p[b].x - p[a].x, dy = p[b].y - p[a].y, dz = p[b].z - p[a].z
                        let l = (dx * dx + dy * dy + dz * dz).squareRoot()
                        if l < 1e-6 { continue }
                        let f = (l - rest[k]) / l * 0.5 * stiff[k]
                        p[a].x += dx * f; p[a].y += dy * f; p[a].z += dz * f
                        p[b].x -= dx * f; p[b].y -= dy * f; p[b].z -= dz * f
                    }
                    for i in 0..<n {
                        if p[i].y < 0 { p[i].y = 0 }
                        let z = side[i]
                        if z > 0, p[i].z < z { p[i].z = z } else if z < 0, p[i].z > z { p[i].z = z }
                    }
                }
            }
        }

        var worst = 0.0
        for k in 0..<ca.count where stiff[k] == 1 && rest[k] > 2 {
            worst = max(worst, abs((pos[Int(cb[k])] - pos[Int(ca[k])]).length - rest[k]) / rest[k])
        }

        // things on top follow the cloth below them
        var borders: [(Int, Int)] = []
        for (g, p) in zip(grids, solid.patches) where !p.draped {
            for u in 0..<(g.nu - 1) { for v in [0, g.nv - 1] { borders.append((g.ids[v * g.nu + u], g.ids[v * g.nu + u + 1])) } }
            for v in 0..<(g.nv - 1) { for u in [0, g.nu - 1] { borders.append((g.ids[v * g.nu + u], g.ids[(v + 1) * g.nu + u])) } }
        }
        let drape = Drape(pos: pos, start: start, tris: tris, edges: borders)
        for (i, p) in solid.patches.enumerated() where p.draped {
            let g = grids[i], laid: [V3]
            switch p.hang {
            case .flap: laid = drape.flap(flat: g.flat, space: g.ids.map { start[$0] }, nu: g.nu)
            case .cuff(let back): laid = drape.cuff(flat: g.flat, nu: g.nu, wall: grids[i - back].ids)
            }
            for (k, id) in g.ids.enumerated() { pos[id] = laid[k] }
        }

        let loose = pos
        if let pinch = solid.pinch { for i in 0..<n { pos[i] = gather(pos[i], pinch, solid.size) } }

        // shared normals so seams read as bent cloth, with a hint of the crease
        var shared = [V3](repeating: V3(0, 0, 0), count: n)
        for g in grids { eachTriangle(g.nu, g.nv, g.flip) { a, b, c in
            let m = V3.cross(pos[g.ids[b]] - pos[g.ids[a]], pos[g.ids[c]] - pos[g.ids[a]])
            for i in [a, b, c] { shared[g.ids[i]] = shared[g.ids[i]] + m }
        } }

        var parts: [MeshPart.Material: MeshPart] = [:]
        var order: [MeshPart.Material] = []
        let table = Table(solid, grids.map(\.flat))
        for (g, p) in zip(grids, solid.patches) {
            let mat: MeshPart.Material
            switch p.surface { case .cloth(let id, let c): mat = .cloth(id, c); case .zip: mat = .zip }
            var part = parts[mat] ?? MeshPart(material: mat)
            if parts[mat] == nil { order.append(mat) }
            let base = Int32(part.positions.count)
            var own = [V3](repeating: V3(0, 0, 0), count: g.ids.count)
            eachTriangle(g.nu, g.nv, g.flip) { a, b, c in
                let m = V3.cross(pos[g.ids[b]] - pos[g.ids[a]], pos[g.ids[c]] - pos[g.ids[a]])
                own[a] = own[a] + m; own[b] = own[b] + m; own[c] = own[c] + m
                part.indices += [base + Int32(a), base + Int32(b), base + Int32(c)]
            }
            for i in g.ids.indices {
                part.positions.append(pos[g.ids[i]])
                if solid.pinch != nil { part.loose.append(loose[g.ids[i]]) }
                part.normals.append((shared[g.ids[i]].unit * 0.7 + own[i].unit * 0.3).unit)
                part.uv.append(g.flat[i])
                part.flat.append(table.place(p, g.flat[i]))
            }
            parts[mat] = part
        }

        var out = BagMesh(parts: order.map { parts[$0]! }, low: V3(0, 0, 0), high: V3(0, 0, 0), strain: worst)
        let trims = Trims(bag: Drape(pos: pos, start: start, tris: tris, edges: borders), tris: tris, loose: loose)
        var brass: [MeshPart] = []
        for s in solid.straps { for p in trims.strap(s) { if p.material == .metal { brass.append(p) } else { out.parts.append(p) } } }
        if let pinch = solid.pinch { out.parts += trims.cords(solid, pinch) }
        if let gz = zip(grids, solid.patches).filter({ $0.1.surface == .zip }).max(by: { $0.0.nu < $1.0.nu })?.0 {
            // near one end, the pull towards the middle
            let j = 1 * gz.nu + max(1, gz.nu / 7), at = pos[gz.ids[j]], up = shared[gz.ids[j]].unit, way = pos[gz.ids[j + 1]] - pos[gz.ids[j - 1]]
            brass.append(Trims.slider(at, along: (way - up * V3.dot(way, up)).unit, up: up))
        }
        if !brass.isEmpty { out.parts.append(Trims.merge(brass)) }
        table.layStrips(&out)
        let all = out.parts.flatMap(\.positions)
        out.low = V3(all.map(\.x).min()!, all.map(\.y).min()!, all.map(\.z).min()!)
        out.high = V3(all.map(\.x).max()!, all.map(\.y).max()!, all.map(\.z).max()!)
        return out
    }

    private static func eachTriangle(_ nu: Int, _ nv: Int, _ flip: Bool, _ f: (Int, Int, Int) -> Void) {
        for v in 0..<(nv - 1) { for u in 0..<(nu - 1) {
            let a = v * nu + u, b = a + 1, c = a + nu, d = c + 1
            if flip { f(a, c, b); f(b, c, d) } else { f(a, b, c); f(b, d, c) }
        } }
    }

    /// How wide the opening stays, from the middle.
    static func neck(_ size: V3) -> Double { min(size.x, max(size.z, size.x * 0.25)) * 0.32 }

    /// Pulls the top of the bag together at the cord, with folds running down from it.
    static func gather(_ p: V3, _ k: Pinch, _ size: V3) -> V3 {
        let from = size.y * 0.5
        guard p.y > from else { return p }
        let top = size.y
        let t: Double
        if p.y <= k.y { let q = (p.y - from) / (k.y - from); t = q * q * (3 - 2 * q) } else { t = 1 - 0.32 * min(1, (p.y - k.y) / max(1, top - k.y)) }
        let scale = 1 - k.amount * t
        // folds are equally wide all the way round: counted along the edge, from one side seam to the other
        let w = size.x, d = max(size.z, 1), around: Double
        let far = max(abs(p.x) / w, abs(p.z) / d, 1e-6) * 2, x0 = p.x / far, z0 = p.z / far
        if abs(p.x) / w > abs(p.z) / d { around = p.x > 0 ? z0 : d + w - z0 } else { around = p.z > 0 ? (d + w) / 2 - x0 : 1.5 * (d + w) + x0 }
        let ang = around / (w + d) * .pi
        let neck = Self.neck(size)
        let ripple = 1 + 0.15 * t * sin(ang * 13) + 0.05 * t * sin(ang * 6 + 1)
        // the opening becomes round as it closes
        let tx = cos(atan2(p.z, p.x)) * neck, tz = sin(atan2(p.z, p.x)) * neck
        let x = p.x * scale + (tx - p.x * scale) * t * 0.55, z = p.z * scale + (tz - p.z * scale) * t * 0.55
        return V3(x * ripple, p.y - t * size.y * 0.035, z * ripple)
    }
}

/// Lays the unfolded pieces out like on a cutting table.
private struct Table {
    struct Key: Hashable { var piece: PieceID; var copy: Int }
    var origin: [Key: V2] = [:]
    var size = V2(0, 0)
    var centre = 0.0

    init(_ solid: BagSolid, _ flats: [[V2]]) {
        var boxes: [Key: Box2] = [:], order: [Key] = []
        for (p, f) in zip(solid.patches, flats) {
            guard case .cloth(let id, _) = p.surface else { continue }
            let k = Key(piece: id, copy: p.copy), b = Box2(f)
            if let o = boxes[k] { boxes[k] = Box2(min(o.minX, b.minX), min(o.minY, b.minY), max(o.maxX, b.maxX), max(o.maxY, b.maxY)) } else { boxes[k] = b; order.append(k) }
        }
        let list = order.map { boxes[$0]! }, area = list.reduce(0) { $0 + $1.w * $1.h }, gap = area.squareRoot() * 0.04
        let widest = list.map(\.w).max() ?? 1
        // the width that gives the most square layout
        var best: (slots: [Nesting.Slot], height: Double, width: Double)?
        for f in [1.0, 1.3, 1.6, 2.05, 2.4, 3.1] {
            let w = widest * f + gap
            guard let r = Nesting.pack(list.map { ($0.w, $0.h, false) }, width: w, gap: gap) else { continue }
            let used = r.slots.map { $0.x + $0.w }.max() ?? w
            if best == nil || max(used, r.height * 1.1) < max(best!.width, best!.height * 1.1) { best = (r.slots, r.height, used) }
        }
        guard let b = best else { return }
        size = V2(b.width, b.height); centre = b.height / 2
        for s in b.slots { origin[order[s.index]] = V2(s.x - list[s.index].minX, s.y - list[s.index].minY) }
    }

    func place(_ p: Patch, _ f: V2) -> V3 {
        if case .cloth(let id, let c) = p.surface, let o = origin[Key(piece: id, copy: p.copy)] {
            return V3(f.x + o.x - size.x / 2, size.y - (f.y + o.y), c == .outer ? 0 : 0.5)
        }
        return V3(0, 0, 0)
    }

    /// Zip, straps and cords go in rows underneath.
    func layStrips(_ m: inout BagMesh) {
        var y = -size.y * 0.05, total = size
        for i in m.parts.indices {
            switch m.parts[i].material {
            case .cloth: continue
            case .metal: m.parts[i].flat = m.parts[i].positions
            case .zip, .strap, .cord:
                let b = Box2(m.parts[i].uv), k = min(1, size.x / max(b.w, 1))
                m.parts[i].flat = m.parts[i].uv.map { V3(($0.x - b.minX - b.w / 2) * k, y - ($0.y - b.minY), 1) }
                y -= b.h + size.y * 0.03
            }
        }
        total.y = size.y - y
        m.flatSize = total
        m.flatCentre = (size.y + y) / 2
    }
}

/// Folds the exact patches and measures how far any edge on the bag is from the same edge on the flat piece.
enum Verifier {
    /// Largest mismatch in millimetres along any seam or fold.
    static func worst(_ solid: BagSolid) -> Double {
        var out = 0.0
        for p in solid.patches where !p.draped && !p.guessed {
            guard case .cloth = p.surface else { continue }
            for u in [p.us.first!, p.us.last!] {
                var f = 0.0, s = 0.0, last: (V2, V3)?
                for v in p.vs { let q = p.map(u, v); if let l = last { f += (q.0 - l.0).length; s += (q.1 - l.1).length }; last = q }
                out = max(out, abs(f - s))
            }
            for v in [p.vs.first!, p.vs.last!] {
                var f = 0.0, s = 0.0, last: (V2, V3)?
                for u in p.us { let q = p.map(u, v); if let l = last { f += (q.0 - l.0).length; s += (q.1 - l.1).length }; last = q }
                out = max(out, abs(f - s))
            }
        }
        return out
    }
}
