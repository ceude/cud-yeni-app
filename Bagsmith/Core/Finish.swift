import Foundation

private typealias F3 = SIMD3<Float>

/// The edges of the cloth, close up. A seam is a dark line with the cloth puffed up on both sides of it, an open edge is folded round
/// with the topstitching pressed into it, and the cloth beside a zip is turned under. Narrow strips laid over the settled cloth.
enum Rim: Int { case seam, zip, stitched, plain }

extension Relief.Sheet {
    /// One point of a strip: `x` runs from the edge into the piece (below zero: over the edge), `y` is the height over the cloth, `s` the light.
    struct Bump { var x: Float, y: Float, s: Float }

    static func bumps(_ rim: Rim, sink: Float, deep: Float) -> [Bump] {
        func b(_ x: Float, _ y: Float, _ s: Float) -> Bump { Bump(x: x, y: y, s: s) }
        switch rim {
        case .seam:
            // what cannot sink in, where the bag is thin, puffs up instead
            let over: Float = 0.3 + max(0, 1.2 - sink) * 0.55, all: Float = sink + over, wide: Float = 2.3
            var out: [Bump] = [0, 0.25, 0.7, 1.4, 2.3].map { (x: Float) -> Bump in
                let k: Float = 1 - x / wide, r: Float = max(0, 1 - k * k).squareRoot()
                return b(x, -sink + all * r, 0.34 + 0.66 * min(1, r * 1.08))
            }
            out += [b(3.6, over * 0.8, 1), b(5.4, over * 0.38, 1), b(7.6, -0.02, 1), b(9.4, -0.16, 1)]
            return out
        case .stitched, .plain:
            let top: Float = 0.3, r: Float = (deep + top) / 2, mid: Float = top - r
            var out: [Bump] = (0..<6).map { (i: Int) -> Bump in
                let a: Float = Float.pi * (1 - Float(i) / 6)
                return b(-r * sin(a), mid + r * cos(a), i == 0 ? 0.8 : 0.92)
            }
            let after: [Bump] = [b(0, top, 1), b(1.1, 0.36, 1), b(2.2, 0.2, 0.96), b(3, 0.03, 0.8), b(3.8, 0.21, 0.96), b(5.2, 0.32, 1), b(7.2, 0.05, 1), b(9, -0.12, 1)]
            let calm: [Bump] = [b(0, top, 1), b(1.1, 0.36, 1), b(2.2, 0.36, 1), b(3, 0.34, 1), b(3.8, 0.3, 1), b(5.2, 0.2, 1), b(7.2, 0.02, 1), b(9, -0.12, 1)]
            out += rim == .stitched ? after : calm
            return out
        case .zip:
            return [b(-0.1, -0.5, 0.5), b(-0.42, -0.12, 0.72), b(-0.55, 0.28, 0.9), b(-0.4, 0.66, 1), b(0, 0.9, 1), b(0.7, 0.94, 1), b(1.7, 0.7, 1), b(2.4, 0.3, 0.92), b(3, 0.1, 0.8),
                    b(3.7, 0.28, 0.95), b(5, 0.36, 1), b(7.2, 0.06, 1), b(9, -0.12, 1)]
        }
    }

    /// Finds the open borders of the mesh. Every edge of a triangle that no other triangle shares is one.
    mutating func findRim() {
        var seen: [UInt64: Int] = [:]
        seen.reserveCapacity(index.count)
        for t in stride(from: 0, to: index.count, by: 3) { for k in 0..<3 {
            let key = Self.key(index[t + k], index[t + (k + 1) % 3])
            seen[key] = seen[key] == nil ? t + k : -1
        } }
        rim = seen.values.filter { $0 >= 0 }.sorted().map { (i: Int) -> Edge in Edge(a: index[i], b: index[i / 3 * 3 + (i % 3 + 1) % 3], kind: .plain) }
    }

    static func key(_ a: Int32, _ b: Int32) -> UInt64 { UInt64(UInt32(min(a, b))) << 32 | UInt64(UInt32(max(a, b))) }

    struct Edge { var a: Int32, b: Int32, kind: Rim }

    /// Lays the strips. Call it last: the points before stay as they are.
    mutating func trimEdges() {
        guard !rim.isEmpty else { return }
        // the cloth near the edges, to walk on
        var beside: [UInt64: SIMD2<Int32>] = [:], fan: [Int32: [Int32]] = [:]
        beside.reserveCapacity(index.count / 2)
        let ends = Set(rim.flatMap { [$0.a, $0.b] })
        for t in stride(from: 0, to: index.count, by: 3) {
            let tri = SIMD3<Int32>(index[t], index[t + 1], index[t + 2])
            if min(far[Int(tri.x)], far[Int(tri.y)], far[Int(tri.z)]) > 11 { continue }
            for k in 0..<3 {
                let e = Self.key(tri[k], tri[(k + 1) % 3])
                if let o = beside[e] { beside[e] = SIMD2(o.x, Int32(t)) } else { beside[e] = SIMD2(Int32(t), -1) }
                if ends.contains(tri[k]) { fan[tri[k], default: []].append(Int32(t)) }
            }
        }
        /// Shares of the three corners change this much per millimetre along `m`.
        func slope(_ t: Int, _ m: SIMD2<Float>) -> SIMD3<Float> {
            let A = uv[Int(index[t])], p: SIMD2<Float> = uv[Int(index[t + 1])] - A, q: SIMD2<Float> = uv[Int(index[t + 2])] - A, det: Float = p.x * q.y - p.y * q.x
            if abs(det) < 1e-7 { return SIMD3(0, 0, 0) }
            let v: Float = (m.x * q.y - m.y * q.x) / det, u: Float = (p.x * m.y - p.y * m.x) / det
            return SIMD3(-u - v, v, u)
        }
        func blend(_ a: [F3], _ t: Int, _ w: SIMD3<Float>) -> F3 {
            let x: F3 = a[Int(index[t])] * w.x, y: F3 = a[Int(index[t + 1])] * w.y, z: F3 = a[Int(index[t + 2])] * w.z
            return x + y + z
        }
        func blend(_ a: [Float], _ t: Int, _ w: SIMD3<Float>) -> Float { a[Int(index[t])] * w.x + a[Int(index[t + 1])] * w.y + a[Int(index[t + 2])] * w.z }

        struct Spot { var t: Int, w: SIMD3<Float>, d: SIMD3<Float> }
        /// Walks from a border point straight into the piece and stops at every distance asked for.
        func walk(_ v: Int32, _ m: SIMD2<Float>, _ stops: [Float]) -> [Spot]? {
            var at = -1, best: Float = -0.02, w = SIMD3<Float>(0, 0, 0), d = SIMD3<Float>(0, 0, 0)
            for f in fan[v] ?? [] {
                let t = Int(f), s = slope(t, m)
                let k = index[t] == v ? 0 : (index[t + 1] == v ? 1 : 2), least: Float = min(s[(k + 1) % 3], s[(k + 2) % 3])
                if s != SIMD3(0, 0, 0) && least > best { best = least; at = t; d = s; w = SIMD3(0, 0, 0); w[k] = 1 }
            }
            guard at >= 0 else { return nil }
            var out: [Spot] = [], gone: Float = 0
            for _ in 0..<60 {
                var left: Float = .infinity, over = 0
                for k in 0..<3 where d[k] < -1e-7 { let l: Float = max(0, -w[k] / d[k]); if l < left { left = l; over = k } }
                while out.count < stops.count && stops[out.count] <= gone + left { out.append(Spot(t: at, w: w + d * (stops[out.count] - gone), d: d)) }
                if out.count == stops.count { return out }
                w += d * left; gone += left
                let i = index[at + (over + 1) % 3], j = index[at + (over + 2) % 3], wi: Float = w[(over + 1) % 3], wj: Float = w[(over + 2) % 3]
                guard let two = beside[Self.key(i, j)], two.y >= 0 else { break }
                let next = Int(two.x) == at ? Int(two.y) : Int(two.x), s = slope(next, m)
                if s == SIMD3(0, 0, 0) { break }
                at = next; d = s
                for k in 0..<3 { let id = index[next + k]; w[k] = id == i ? wi : (id == j ? wj : 0) }
            }
            // the piece ends here
            let last = Spot(t: at, w: w, d: d)
            while out.count < stops.count { out.append(last) }
            return out
        }

        // at every point: the borders that meet there, with the way into the piece
        struct Side { var way: SIMD2<Float>, along: SIMD2<Float>, kind: Rim }
        func unit2(_ a: SIMD2<Float>) -> SIMD2<Float> { let l: Float = (a * a).sum().squareRoot(); return l > 1e-6 ? a / l : SIMD2(0, 0) }
        var sides: [Int32: [Side]] = [:]
        for e in rim {
            let along = unit2(uv[Int(e.b)] - uv[Int(e.a)])
            var way = SIMD2<Float>(-along.y, along.x)
            // towards the triangle it belongs to
            if let t = beside[Self.key(e.a, e.b)] {
                let c = (0..<3).map { index[Int(t.x) + $0] }.first { $0 != e.a && $0 != e.b } ?? e.a, g: SIMD2<Float> = uv[Int(c)] - uv[Int(e.a)]
                if (g * way).sum() < 0 { way = -way }
            }
            sides[e.a, default: []].append(Side(way: way, along: along, kind: e.kind))
            sides[e.b, default: []].append(Side(way: way, along: -along, kind: e.kind))
        }

        // where two strips meet at an outer corner each of them ends at the line between them
        var corners: [(at: SIMD2<Float>, kind: Rim, slope: Float)] = []
        for (v, all) in sides {
            guard all.count == 2, all[0].kind == all[1].kind else { continue }
            let c: Float = (all[0].way * all[1].way).sum(), outer: Float = (all[1].along * all[0].way).sum()
            if c < 0.75 && outer > 0 { corners.append((uv[Int(v)], all[0].kind, ((1 + c) / max(1e-3, 1 - c)).squareRoot())) }
        }
        func height(_ line: [Bump], _ x: Float) -> Float {
            for k in 1..<line.count where line[k].x >= x && line[k].x > 0 {
                let a = line[k - 1], b = line[k]
                return a.y + (b.y - a.y) * max(0, min(1, (x - a.x) / max(1e-4, b.x - a.x)))
            }
            return line.last?.y ?? 0
        }

        var made: [Int64: Int32] = [:]
        func section(_ v: Int32, _ kind: Rim) -> Int32? {
            let id = Int64(v) * 4 + Int64(kind.rawValue)
            if let m = made[id] { return m < 0 ? nil : m }
            let i = Int(v), all = sides[v] ?? [], own = all.filter { $0.kind == kind }
            guard let first = own.first else { return nil }
            var m = first.way
            if own.count > 1 {
                let sum: SIMD2<Float> = own[0].way + own[1].way, l: Float = (sum * sum).sum().squareRoot()
                // at a corner straight into it, and as far as both sides go
                if l > 0.3 { m = sum / l * min(1.45, 2 / l) }
            } else if let other = all.first(where: { $0.kind != kind }) {
                // two kinds of edge meet: this one runs on along the other
                if (other.along * first.way).sum() > 0.5 { m = unit2(other.along + other.way * 0.03) }
            }
            var line = Self.bumps(kind, sink: dip[i], deep: Relief.thick(room[i].x))
            if all.count == 2 && own.count == 2 {
                var most: Float = .infinity
                for c in corners where c.kind == kind {
                    let g: SIMD2<Float> = uv[i] - c.at, l: Float = (g * g).sum().squareRoot()
                    if l > 0.01 && l < 14 { most = min(most, l * c.slope) }
                }
                if most < 9.4 { let low: Float = height(line, most); for k in line.indices where line[k].x > most { line[k].x = most; line[k].y = low } }
            }
            guard let spots = walk(v, m, line.map { max(0, $0.x) }) else { made[id] = -1; return nil }
            let base = Int32(pos.count)
            for (k, b) in line.enumerated() {
                let s = spots[k], n0: F3 = unit(blend(nrm, s.t, s.w))
                var in3: F3 = pos[Int(index[s.t])] * s.d.x + pos[Int(index[s.t + 1])] * s.d.y + pos[Int(index[s.t + 2])] * s.d.z
                in3 = unit(in3 - n0 * dot(in3, n0))
                let before = line[max(0, k - 1)], after = line[min(line.count - 1, k + 1)]
                var nx: Float = before.y - after.y, ny: Float = after.x - before.x
                if k == line.count - 1 || nx * nx + ny * ny < 1e-6 { nx = 0; ny = 1 }
                let step: Float = min(0, b.x), lift: Float = b.y + blend(dip, s.t, s.w), light: Float = b.s
                let p: F3 = blend(pos, s.t, s.w), f: F3 = blend(flat, s.t, s.w)
                let in2: F3 = flat[Int(index[s.t])] * s.d.x + flat[Int(index[s.t + 1])] * s.d.y + flat[Int(index[s.t + 2])] * s.d.z
                let spotUV: SIMD2<Float> = uv[Int(index[s.t])] * s.w.x + uv[Int(index[s.t + 1])] * s.w.y + uv[Int(index[s.t + 2])] * s.w.z
                pos.append(p + in3 * step + n0 * lift)
                nrm.append(unit(in3 * nx + n0 * ny))
                uv.append(spotUV + m * step)
                flat.append(f + in2 * step + F3(0, 0, lift * 0.8 + 0.05))
                out.append(min(1, blend(out, s.t, s.w)) * light); inside.append(blend(inside, s.t, s.w))
                room.append(SIMD2(0, 60)); far.append(max(0, b.x)); dip.append(0)
            }
            for k in pos.indices.suffix(line.count) where pos[k].y < -1.2 { pos[k].y = -1.2 }
            made[id] = base
            return base
        }
        var strips: [Int32] = [], odd: [(a: Int32, b: Int32, c: Int32, host: Int)] = []
        for e in rim {
            guard let a = section(e.a, e.kind), let b = section(e.b, e.kind) else { continue }
            let count: Int32 = e.kind == .seam ? 9 : (e.kind == .zip ? 13 : 14)
            let host: Int = beside[Self.key(e.a, e.b)].map { Int($0.x) } ?? -1
            for k in 0..<(count - 1) {
                for t in [(a + k, b + k, a + k + 1), (b + k, b + k + 1, a + k + 1)] where !thread(t.0, t.1, t.2) {
                    if fits(t.0, t.1, t.2, host) { strips += [t.0, t.1, t.2] } else { odd.append((t.0, t.1, t.2, host)) }
                }
            }
        }
        // their points come last: how many there are changes with the size, the others stay in their places
        whole = pos.count
        for t in odd { lay(t.a, t.b, t.c, t.host, &strips) }
        index += strips
    }

    /// Where two strips meet at a corner some triangles are left without any width. Upright on the cloth they would show as a bright line.
    private func thread(_ a: Int32, _ b: Int32, _ c: Int32) -> Bool {
        guard min(far[Int(a)], far[Int(b)], far[Int(c)]) > 0 else { return false }
        let p: SIMD2<Float> = uv[Int(b)] - uv[Int(a)], q: SIMD2<Float> = uv[Int(c)] - uv[Int(a)], r: SIMD2<Float> = q - p
        let long: Float = max((p * p).sum(), (q * q).sum(), (r * r).sum()).squareRoot()
        return abs(turn(p, q)) < 0.1 * long
    }
    private func turn(_ p: SIMD2<Float>, _ q: SIMD2<Float>) -> Float { p.x * q.y - p.y * q.x }
    /// Whether the threads run through this triangle as they do in the cloth below it.
    private func fits(_ a: Int32, _ b: Int32, _ c: Int32, _ host: Int) -> Bool {
        guard host >= 0 else { return true }
        let i = Int(a), j = Int(b), k = Int(c), g: F3 = cross(pos[j] - pos[i], pos[k] - pos[i]), size: Float = dot(g, g).squareRoot()
        let o = uv[Int(index[host])], way: Float = turn(uv[Int(index[host + 1])] - o, uv[Int(index[host + 2])] - o)
        return size >= 1e-4 && turn(uv[j] - uv[i], uv[k] - uv[i]) * (way < 0 ? -1 : 1) > size * 0.06
    }

    /// Where strips meet in a corner a triangle can stand upright or fold back. On the flat cloth it is then a line, and without a direction of
    /// the threads the light on it, and on everything around it, turns black. Such a triangle gets its own points, measured in its own plane.
    private mutating func lay(_ a: Int32, _ b: Int32, _ c: Int32, _ host: Int, _ to: inout [Int32]) {
        let i = Int(a), j = Int(b), k = Int(c), e: F3 = pos[j] - pos[i], f: F3 = pos[k] - pos[i], g: F3 = cross(e, f), size: Float = dot(g, g).squareRoot()
        if size < 1e-4 { return }
        let x0 = Int(index[host]), x1 = Int(index[host + 1]), x2 = Int(index[host + 2])
        let p: SIMD2<Float> = uv[x1] - uv[x0], q: SIMD2<Float> = uv[x2] - uv[x0], det: Float = turn(p, q), way: Float = det < 0 ? -1 : 1
        if abs(det) < 1e-7 { to += [a, b, c]; return }
        // the threads of the cloth it lies on, turned into its plane
        let up: F3 = g / size, s: F3 = pos[x1] - pos[x0], t: F3 = pos[x2] - pos[x0]
        let across: F3 = unit((s * q.y - t * p.y) / det), along: F3 = unit((t * p.x - s * q.x) / det)
        var x: F3 = across - up * dot(across, up)
        if dot(x, x) < 0.1 { let y: F3 = along - up * dot(along, up); x = cross(y, up) * way }
        x = unit(x)
        let y: F3 = cross(up, x) * way, from: SIMD2<Float> = uv[i]
        for (v, d) in [(i, F3(0, 0, 0)), (j, e), (k, f)] {
            to.append(Int32(pos.count))
            pos.append(pos[v]); nrm.append(nrm[v]); uv.append(from + SIMD2(dot(d, x), dot(d, y))); flat.append(flat[v])
            out.append(out[v]); inside.append(inside[v]); room.append(room[v]); far.append(far[v]); dip.append(dip[v])
        }
    }
    private func cross(_ a: F3, _ b: F3) -> F3 { F3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }

    private func dot(_ a: F3, _ b: F3) -> Float { (a * b).sum() }
    private func unit(_ a: F3) -> F3 { let l: Float = dot(a, a).squareRoot(); return l > 1e-6 ? a / l : F3(0, 0, 1) }
}

extension Relief {
    /// How far the inside of the cloth lies behind its outside, with `room` behind it.
    static func thick(_ room: Float) -> Float { min(1.6, room * 0.4) }

    /// Tells seams from open edges: at a seam another border runs along the same line.
    static func sort(_ sheets: inout [Sheet], _ bag: BagPattern) {
        struct Line { var sheet: Int, at: Int, a: F3, d: F3, l: Float }
        var all: [Line] = []
        for i in sheets.indices { for (k, e) in sheets[i].rim.enumerated() {
            let a = sheets[i].pos[Int(e.a)], d: F3 = sheets[i].pos[Int(e.b)] - a
            all.append(Line(sheet: i, at: k, a: a, d: d, l: max(1e-6, (d * d).sum())))
        } }
        for i in sheets.indices {
            guard let c = sheets[i].cloth, let piece = bag.piece(c) else { sheets[i].rim = []; continue }
            let n = piece.stitch.count
            var kept: [Sheet.Edge] = []
            for (k, e) in sheets[i].rim.enumerated() {
                let q: SIMD2<Float> = (sheets[i].uv[Int(e.a)] + sheets[i].uv[Int(e.b)]) * 0.5
                // which side of the pattern piece
                var near: Float = 0.8, side = -1
                for j in 0..<n {
                    let s = piece.stitch[j], t = piece.stitch[(j + 1) % n], a = SIMD2(Float(s.x), Float(s.y)), d: SIMD2<Float> = SIMD2(Float(t.x), Float(t.y)) - a
                    let l: Float = max(1e-6, (d * d).sum()), f: Float = min(1, max(0, ((q - a) * d).sum() / l)), g: SIMD2<Float> = a + d * f - q, away: Float = (g * g).sum().squareRoot()
                    if away < near { near = away; side = j }
                }
                if side < 0 { continue }
                var kind: Rim = .plain
                if piece.tags[side] == .zip { kind = .zip } else {
                    let p: F3 = (sheets[i].pos[Int(e.a)] + sheets[i].pos[Int(e.b)]) * 0.5
                    for o in all where o.sheet != i || o.at != k {
                        let f: Float = min(1, max(0, ((p - o.a) * o.d).sum() / o.l)), g: F3 = o.a + o.d * f - p
                        if (g * g).sum() < 1.3 { kind = .seam; break }
                    }
                    if kind == .plain && StageFrame.topstitch(piece, side) == 3 { kind = .stitched }
                }
                kept.append(Sheet.Edge(a: e.a, b: e.b, kind: kind))
            }
            sheets[i].rim = kept
        }
    }
}
