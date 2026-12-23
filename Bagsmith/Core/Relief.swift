import Dispatch
import Foundation

/// What cloth does close up: it puckers along its seams, keeps a few soft creases, and gathers shade where it folds, inside the bag and on
/// the table under it. Works on the settled mesh and moves a seam by little more than a millimetre, so sizes stay true.
enum Relief {
    typealias F3 = SIMD3<Float>

    struct Light {
        var out: [[SIMD4<Float>]], inside: [[SIMD4<Float>]]
        /// How far it is to the next layer of cloth, behind and in front of every point.
        var room: [[SIMD2<Float>]]
        var ground: Ground
    }
    /// The shade a bag leaves on the table in soft light from everywhere, seen from above: 0 none, 255 black. Row 0 is the back.
    struct Ground {
        static let side = 112
        var dark: [UInt8]
        /// Half the width and depth of the square it covers, in mm, and where its middle is.
        var reach: Float
        var middle: SIMD2<Float>
    }

    static func finish(_ m: inout BagMesh, _ bag: BagPattern, quick: Bool = false) -> Light {
        var sheets: [Sheet] = m.parts.map { Sheet($0) }
        let thin = bag.solid.size.z < 0.3 * min(bag.solid.size.x, bag.solid.size.y)
        join(&sheets)
        // a strap is sewn in between the layers, so it takes no room from the lining
        let rays = Rays(sheets), walls = Rays(sheets.filter { $0.fabric }), size: Float = Float(max(bag.solid.size.x, bag.solid.size.y, bag.solid.size.z))
        for i in sheets.indices {
            let q = sheets[i], cloth = q.cloth != nil, count = q.pos.count, slice = 64
            var seen = [Seen](repeating: Seen(), count: count)
            seen.withUnsafeMutableBufferPointer { (out: inout UnsafeMutableBufferPointer<Seen>) in
                let o = out
                DispatchQueue.concurrentPerform(iterations: (count + slice - 1) / slice) { (part: Int) in
                    for k in part * slice..<min(count, (part + 1) * slice) {
                        let p = q.pos[k], n = q.nrm[k]
                        var s = Seen()
                        s.out = rays.open(p, n, reach: size * 0.4)
                        if cloth { s.inside = rays.open(p, -n, reach: size * 0.9); s.room = SIMD2(walls.free(p, -n), rays.free(p, n)) }
                        o[k] = s
                    }
                }
            }
            sheets[i].out = seen.map(\.out); sheets[i].inside = seen.map(\.inside)
            // the narrowest spot around each point counts
            var room = seen.map(\.room)
            for t in stride(from: 0, to: q.index.count, by: 3) {
                let a = Int(q.index[t]), b = Int(q.index[t + 1]), c = Int(q.index[t + 2])
                let least: SIMD2<Float> = pointwiseMin(seen[a].room, pointwiseMin(seen[b].room, seen[c].room))
                for k in [a, b, c] { room[k] = pointwiseMin(room[k], least) }
            }
            sheets[i].room = room
        }
        for i in sheets.indices where sheets[i].fabric {
            sheets[i].split()
            if !quick { sheets[i].split() }
            if let c = sheets[i].cloth, let piece = bag.piece(c) { sheets[i].crease(Seams(piece), min(1, max(0.45, size / 380)), thin: thin) }
        }
        join(&sheets, own: 0.18)
        for i in sheets.indices where sheets[i].fabric {
            m.parts[i].positions = sheets[i].pos.map { V3(Double($0.x), Double($0.y), Double($0.z)) }
            m.parts[i].normals = sheets[i].nrm.map { V3(Double($0.x), Double($0.y), Double($0.z)) }
            m.parts[i].uv = sheets[i].uv.map { V2(Double($0.x), Double($0.y)) }
            m.parts[i].flat = sheets[i].flat.map { V3(Double($0.x), Double($0.y), Double($0.z)) }
            m.parts[i].indices = sheets[i].index
        }
        func grey(_ a: [Float], _ low: Float) -> [SIMD4<Float>] { a.map { (o: Float) -> SIMD4<Float> in let v: Float = low + (1 - low) * o; return SIMD4<Float>(v, v, v, 1) } }
        return Light(out: sheets.map { grey($0.out, 0.12) }, inside: sheets.map { grey($0.inside, 0.3) }, room: sheets.map(\.room), ground: ground(sheets))
    }

    // MARK: Cloth

    private struct Seen { var out: Float = 1, inside: Float = 1, room = SIMD2<Float>(60, 60) }

    private struct Sheet {
        var pos: [F3], nrm: [F3], uv: [SIMD2<Float>], flat: [F3], index: [Int32]
        var out: [Float], inside: [Float]
        /// How far it is to the next layer of cloth behind and in front.
        var room: [SIMD2<Float>]
        var cloth: PieceID?, fabric: Bool

        init(_ p: MeshPart) {
            func f(_ v: V3) -> F3 { F3(Float(v.x), Float(v.y), Float(v.z)) }
            pos = p.positions.map(f); nrm = p.normals.map(f); flat = p.flat.map(f); uv = p.uv.map { SIMD2(Float($0.x), Float($0.y)) }; index = p.indices
            out = Array(repeating: 1, count: pos.count); inside = out; room = Array(repeating: SIMD2(60, 60), count: pos.count)
            if case .cloth(let id, _) = p.material { cloth = id; fabric = true } else { cloth = nil; fabric = p.material == .zip }
            if fabric { weld() }
        }

        /// The middle of a round piece is one point, though the mesh counts it once for every slice. Left apart, the lining tears open there.
        private mutating func weld() {
            struct Spot: Hashable { var p: SIMD3<Int32>, u: SIMD2<Int32> }
            var first: [Spot: Int32] = [:], same: [Int32] = [], twins = false
            first.reserveCapacity(pos.count); same.reserveCapacity(pos.count)
            for i in pos.indices {
                let p: F3 = pos[i] * 64, u: SIMD2<Float> = uv[i] * 64
                let spot = Spot(p: SIMD3(Int32(p.x.rounded()), Int32(p.y.rounded()), Int32(p.z.rounded())), u: SIMD2(Int32(u.x.rounded()), Int32(u.y.rounded())))
                if let k = first[spot] { same.append(k); twins = true } else { first[spot] = Int32(i); same.append(Int32(i)) }
            }
            guard twins else { return }
            var kept: [Int32] = []
            kept.reserveCapacity(index.count)
            for t in stride(from: 0, to: index.count, by: 3) {
                let a = same[Int(index[t])], b = same[Int(index[t + 1])], c = same[Int(index[t + 2])]
                if a != b && b != c && c != a { kept += [a, b, c] }
            }
            index = kept
        }

        /// Every triangle becomes four; the new points lie on the curve the normals describe.
        mutating func split() {
            var made: [UInt64: Int32] = [:], next: [Int32] = []
            made.reserveCapacity(index.count); next.reserveCapacity(index.count * 4)
            func middle(_ a: Int32, _ b: Int32) -> Int32 {
                let key: UInt64 = UInt64(UInt32(min(a, b))) << 32 | UInt64(UInt32(max(a, b)))
                if let k = made[key] { return k }
                let i = Int(a), j = Int(b), k = Int32(pos.count), way: F3 = pos[j] - pos[i]
                let bend: F3 = nrm[i] * dot(way, nrm[i]) - nrm[j] * dot(way, nrm[j])
                pos.append((pos[i] + pos[j]) * 0.5 - bend * 0.125)
                nrm.append(unit(nrm[i] + nrm[j])); uv.append((uv[i] + uv[j]) * 0.5); flat.append((flat[i] + flat[j]) * 0.5)
                out.append((out[i] + out[j]) * 0.5); inside.append((inside[i] + inside[j]) * 0.5); room.append(SIMD2(min(room[i].x, room[j].x), min(room[i].y, room[j].y)))
                made[key] = k
                return k
            }
            for t in stride(from: 0, to: index.count, by: 3) {
                let a = index[t], b = index[t + 1], c = index[t + 2], ab = middle(a, b), bc = middle(b, c), ca = middle(c, a)
                next += [a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca]
            }
            index = next
        }

        mutating func crease(_ seams: Seams, _ size: Float, thin: Bool) {
            for i in pos.indices {
                // the two layers lie on each other in the corners of a flat bag
                if thin && seams.corner(uv[i]) < 15 { room[i].x = 0 }
                let (far, along, hem) = seams.near(uv[i]), p = pos[i]
                // a seam pulls the cloth in and leaves short folds that run away from it
                let valley: Float = exp(-(far * far) / 14)
                let rise: Float = min(1, far / 7)
                let fold: Float = wave(along / 13) * 0.8 + wave(along / 6 + 31) * 0.2
                let pucker: Float = fold * rise * rise * exp(-far / (17 * size)) * (hem ? 1.0 : 5.0)
                // soft dents everywhere, and long faint folds where the cloth hangs
                let dent: Float = noise(p / (105 * size)) * 4.2
                let line: Float = 1 - abs(noise(F3(p.x + p.y * 0.3, p.y * 0.17, p.z - p.y * 0.2) / (44 * size) + F3(7, 3, 11)) * 2)
                let sharp: Float = max(0, line - 0.45) / 0.55
                let place: Float = max(0, noise(p / (130 * size) + F3(19, 5, 2)) + 0.2)
                let calm: Float = min(1, far / 26)
                let wish: Float = (pucker + (dent - sharp * sharp * place * 4.5) * calm) * size - valley * (hem ? 0 : 1.2)
                // never into the next layer
                let move: Float = max(-room[i].x * 0.3, min(room[i].y * 0.3, wish))
                pos[i] += nrm[i] * move
                if pos[i].y < 0 { pos[i].y = 0 }
                let dark: Float = 1 - (hem ? 0.12 : 0.42) * exp(-far / 2.4) - max(0, -pucker) * 0.05 - sharp * sharp * place * calm * 0.2
                out[i] *= dark; inside[i] *= 1 - 0.3 * exp(-far / 2.4)
            }
        }
    }

    /// The sewn outline of a flat piece.
    private struct Seams {
        var a: [SIMD2<Float>] = [], way: [SIMD2<Float>] = [], long: [Float] = [], start: [Float] = [], hem: [Bool] = [], corners: [SIMD2<Float>] = []
        init(_ p: CutPiece) {
            var run: Float = 0
            let n = p.stitch.count
            for i in 0..<n {
                let a = p.stitch[(i + n - 1) % n], b = p.stitch[i], c = p.stitch[(i + 1) % n], from = (b - a).unit, to = (c - b).unit
                if from.x * to.x + from.y * to.y < 0.5 { corners.append(SIMD2(Float(b.x), Float(b.y))) }
            }
            for i in p.stitch.indices {
                let s = p.stitch[i], e = p.stitch[(i + 1) % p.stitch.count]
                let from = SIMD2(Float(s.x), Float(s.y)), d: SIMD2<Float> = SIMD2(Float(e.x), Float(e.y)) - from, l: Float = (d * d).sum().squareRoot()
                if l < 0.01 { continue }
                if p.tags[i] != .fold { a.append(from); way.append(d / l); long.append(l); start.append(run); hem.append(p.tags[i] == .top) }
                run += l
            }
        }
        func corner(_ q: SIMD2<Float>) -> Float {
            var best: Float = .infinity
            for c in corners { let g: SIMD2<Float> = q - c; best = min(best, (g * g).sum()) }
            return best.squareRoot()
        }
        func near(_ q: SIMD2<Float>) -> (Float, Float, Bool) {
            var best: Float = .infinity, at: Float = 0, edge = false
            for i in a.indices {
                let w: SIMD2<Float> = q - a[i], t: Float = min(long[i], max(0, (w * way[i]).sum())), g: SIMD2<Float> = w - way[i] * t, d: Float = (g * g).sum()
                if d < best { best = d; at = start[i] + t; edge = hem[i] }
            }
            return (best.squareRoot(), at, edge)
        }
    }

    /// Points that meet share a normal, so seams read as bent cloth. `own` keeps that much of each side's own direction.
    private static func join(_ s: inout [Sheet], own: Float = 0) {
        var sum: [SIMD3<Int32>: F3] = [:]
        func key(_ p: F3) -> SIMD3<Int32> { SIMD3(Int32((p.x * 8).rounded()), Int32((p.y * 8).rounded()), Int32((p.z * 8).rounded())) }
        var mine: [[F3]] = []
        for i in s.indices {
            var n = [F3](repeating: F3(0, 0, 0), count: s[i].pos.count)
            if s[i].fabric {
                for t in stride(from: 0, to: s[i].index.count, by: 3) {
                    let a = Int(s[i].index[t]), b = Int(s[i].index[t + 1]), c = Int(s[i].index[t + 2])
                    let f: F3 = cross(s[i].pos[b] - s[i].pos[a], s[i].pos[c] - s[i].pos[a])
                    n[a] += f; n[b] += f; n[c] += f
                }
                for k in n.indices { sum[key(s[i].pos[k]), default: F3(0, 0, 0)] += n[k] }
            }
            mine.append(n)
        }
        for i in s.indices where s[i].fabric { for k in s[i].pos.indices {
            let all: F3 = unit(sum[key(s[i].pos[k])] ?? mine[i][k])
            let n: F3 = unit(all * (1 - own) + unit(mine[i][k]) * own)
            if dot(n, n) > 0.5 { s[i].nrm[k] = n }
        } }
    }

    // MARK: Shade

    /// Looks around from a point and sees how much of the room is hidden by the bag itself.
    private struct Rays {
        private var a: [F3] = [], ab: [F3] = [], ac: [F3] = []
        private var cells: [[Int32]], low: F3, cell: Float, n: SIMD3<Int>
        private static let around: [F3] = {
            let count = 22, turn: Float = .pi * (3 - Float(5).squareRoot())
            return (0..<count).map { (i: Int) -> F3 in
                let u: Float = (Float(i) + 0.5) / Float(count), r: Float = u.squareRoot(), t: Float = Float(i) * turn
                return F3(r * cos(t), r * sin(t), (1 - u).squareRoot())
            }
        }()

        init(_ sheets: [Sheet]) {
            var lo = F3(repeating: .infinity), hi = F3(repeating: -.infinity)
            for s in sheets { for p in s.pos { lo = pointwiseMin(lo, p); hi = pointwiseMax(hi, p) } }
            low = lo - 1
            let room: F3 = hi - lo + 2
            cell = max(room.max() / 26, 1)
            n = SIMD3(Int(room.x / cell) + 1, Int(room.y / cell) + 1, Int(room.z / cell) + 1)
            cells = Array(repeating: [], count: n.x * n.y * n.z)
            for s in sheets { for t in stride(from: 0, to: s.index.count, by: 3) {
                let p = s.pos[Int(s.index[t])], q = s.pos[Int(s.index[t + 1])], r = s.pos[Int(s.index[t + 2])], k = Int32(a.count)
                a.append(p); ab.append(q - p); ac.append(r - p)
                let f = spot(pointwiseMin(p, pointwiseMin(q, r))), e = spot(pointwiseMax(p, pointwiseMax(q, r)))
                for z in f.z...e.z { for y in f.y...e.y { for x in f.x...e.x { cells[(z * n.y + y) * n.x + x].append(k) } } }
            } }
        }
        private func spot(_ p: F3) -> SIMD3<Int> {
            let q: F3 = (p - low) / cell
            return SIMD3(min(n.x - 1, max(0, Int(q.x))), min(n.y - 1, max(0, Int(q.y))), min(n.z - 1, max(0, Int(q.z))))
        }

        func open(_ p: F3, _ normal: F3, reach: Float) -> Float {
            let side: F3 = unit(cross(normal, abs(normal.y) < 0.9 ? F3(0, 1, 0) : F3(1, 0, 0))), up: F3 = cross(side, normal)
            let from: F3 = p + normal * 1.5
            var hidden: Float = 0
            for r in Self.around {
                let d: F3 = side * r.x + up * r.y + normal * r.z
                var t = first(from, d, reach), much: Float = 1
                if d.y < -0.01 { let table: Float = max(0, from.y / -d.y); if table < t { t = table; much = 0.5 } }
                if t < reach { let k: Float = 1 - t / reach; hidden += k * (2 - k) * much }
            }
            return 1 - hidden / Float(Self.around.count)
        }

        func free(_ p: F3, _ d: F3) -> Float { first(p + d * 0.4, d, 60) + 0.4 }

        private func first(_ o: F3, _ d: F3, _ reach: Float) -> Float {
            var at = spot(o), best = reach
            let q: F3 = (o - low) / cell
            var next = F3(repeating: .infinity), step = SIMD3<Int>(0, 0, 0), jump = F3(repeating: .infinity)
            for k in 0..<3 where abs(d[k]) > 1e-6 {
                step[k] = d[k] > 0 ? 1 : -1; jump[k] = cell / abs(d[k])
                let edge: Float = d[k] > 0 ? Float(at[k] + 1) - q[k] : q[k] - Float(at[k])
                next[k] = max(0, edge) * jump[k]
            }
            while true {
                for i in cells[(at.z * n.y + at.y) * n.x + at.x] {
                    let k = Int(i), h: F3 = cross(d, ac[k]), det: Float = dot(ab[k], h)
                    if abs(det) < 1e-7 { continue }
                    let s: F3 = o - a[k], u: Float = dot(s, h) / det
                    if u < 0 || u > 1 { continue }
                    let w: F3 = cross(s, ab[k]), v: Float = dot(d, w) / det
                    if v < 0 || u + v > 1 { continue }
                    let t: Float = dot(ac[k], w) / det
                    if t > 0.01 && t < best { best = t }
                }
                let k = next.x < next.y ? (next.x < next.z ? 0 : 2) : (next.y < next.z ? 1 : 2)
                if next[k] >= best { return best }
                at[k] += step[k]; next[k] += jump[k]
                if at[k] < 0 || at[k] >= n[k] { return best }
            }
        }
    }

    /// Slices the bag by height: what hovers low leaves a small dark edge, what is high up only a faint wide one.
    private static func ground(_ sheets: [Sheet]) -> Ground {
        let side = Ground.side
        var lo = SIMD2<Float>(repeating: .infinity), hi = SIMD2<Float>(repeating: -.infinity), tall: Float = 0
        for s in sheets { for p in s.pos { let q = SIMD2(p.x, p.z); lo = pointwiseMin(lo, q); hi = pointwiseMax(hi, q); tall = max(tall, p.y) } }
        let wide: SIMD2<Float> = hi - lo, reach: Float = wide.max() * 0.5 + max(40, wide.max() * 0.34), middle: SIMD2<Float> = (lo + hi) * 0.5
        let k: Float = Float(side) / (2 * reach)
        var lowest = [Float](repeating: .infinity, count: side * side)
        for s in sheets { for t in stride(from: 0, to: s.index.count, by: 3) {
            let a = s.pos[Int(s.index[t])], b = s.pos[Int(s.index[t + 1])], c = s.pos[Int(s.index[t + 2])]
            func at(_ p: F3) -> SIMD2<Float> { (SIMD2(p.x, p.z) - middle + reach) * k - 0.5 }
            let A = at(a), B = at(b), C = at(c), e: SIMD2<Float> = B - A, f: SIMD2<Float> = C - A, det: Float = e.x * f.y - e.y * f.x
            let l = pointwiseMin(A, pointwiseMin(B, C)), h = pointwiseMax(A, pointwiseMax(B, C))
            let x0 = max(0, Int(l.x)), x1 = min(side - 1, Int(h.x) + 1), y0 = max(0, Int(l.y)), y1 = min(side - 1, Int(h.y) + 1)
            if x0 > x1 || y0 > y1 { continue }
            for y in y0...y1 { for x in x0...x1 {
                let q: SIMD2<Float> = SIMD2(Float(x), Float(y)) - A
                var u: Float = 0, v: Float = 0
                if abs(det) > 1e-5 { u = (q.x * f.y - q.y * f.x) / det; v = (e.x * q.y - e.y * q.x) / det }
                if u < -0.15 || v < -0.15 || u + v > 1.15 { continue }
                let height: Float = max(0, a.y + (b.y - a.y) * u + (c.y - a.y) * v), i = y * side + x
                if height < lowest[i] { lowest[i] = height }
            } }
        } }
        // height of the slice, how far its shade spreads, how strong it is
        let slices: [(Float, Float, Float)] = [(2.5, 3, 0.5), (12, 9, 0.34), (40, 26, 0.3), (tall * 0.6, max(30, tall * 0.16), 0.2)]
        var light = [Float](repeating: 1, count: side * side)
        for (height, soft, much) in slices {
            var m = lowest.map { (h: Float) -> Float in h <= height ? 1 : 0 }
            blur(&m, side, max(1, Int((soft * k).rounded())))
            for i in light.indices { light[i] *= 1 - m[i] * much }
        }
        // nothing may be left at the border
        var dark = [UInt8](repeating: 0, count: side * side)
        for y in 0..<side { for x in 0..<side {
            let dx: Float = (Float(x) + 0.5) / Float(side) * 2 - 1, dy: Float = (Float(y) + 0.5) / Float(side) * 2 - 1
            let fade: Float = min(1, max(0, (1 - max(abs(dx), abs(dy))) * 5))
            dark[y * side + x] = UInt8(min(255, max(0, (1 - light[y * side + x]) * fade * fade * (3 - 2 * fade) * 255)))
        } }
        return Ground(dark: dark, reach: reach, middle: middle)
    }

    /// Three passes of a box are as good as a bell.
    private static func blur(_ m: inout [Float], _ side: Int, _ r: Int) {
        var o = m
        for _ in 0..<3 {
            for turn in [false, true] {
                for y in 0..<side {
                    func at(_ x: Int) -> Int { turn ? x * side + y : y * side + x }
                    var sum: Float = 0
                    for x in 0...min(r, side - 1) { sum += m[at(x)] }
                    for x in 0..<side {
                        o[at(x)] = sum / Float(2 * r + 1)
                        if x + r + 1 < side { sum += m[at(x + r + 1)] }
                        if x - r >= 0 { sum -= m[at(x - r)] }
                    }
                }
                swap(&m, &o)
            }
        }
    }

    // MARK: Small maths

    private static func dot(_ a: F3, _ b: F3) -> Float { (a * b).sum() }
    private static func cross(_ a: F3, _ b: F3) -> F3 { F3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }
    private static func unit(_ a: F3) -> F3 { let l: Float = dot(a, a).squareRoot(); return l > 1e-6 ? a / l : F3(0, 0, 0) }

    private static func roll(_ x: Int32, _ y: Int32, _ z: Int32) -> Float {
        var h: UInt32 = UInt32(bitPattern: x) &* 374_761_393
        h = h &+ UInt32(bitPattern: y) &* 668_265_263
        h = h &+ UInt32(bitPattern: z) &* 2_147_483_647
        h = (h ^ (h >> 13)) &* 1_274_126_177
        h ^= h >> 16
        return Float(h & 0xFFFF) / 65535 * 2 - 1
    }
    /// Smooth and random, about -0.6...0.6.
    private static func noise(_ p: F3) -> Float {
        let f = F3(p.x.rounded(.down), p.y.rounded(.down), p.z.rounded(.down)), q: F3 = p - f, s: F3 = q * q * (3 - 2 * q)
        let x = Int32(f.x), y = Int32(f.y), z = Int32(f.z)
        func row(_ j: Int32, _ k: Int32) -> Float { let a: Float = roll(x, y &+ j, z &+ k), b: Float = roll(x &+ 1, y &+ j, z &+ k); return a + (b - a) * s.x }
        let a: Float = row(0, 0), b: Float = row(1, 0), c: Float = row(0, 1), d: Float = row(1, 1)
        let lower: Float = a + (b - a) * s.y, upper: Float = c + (d - c) * s.y
        return lower + (upper - lower) * s.z
    }
    private static func wave(_ x: Float) -> Float { noise(F3(x, 0.5, 0.5)) * 1.5 }
}

private func pointwiseMin(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { SIMD3(min(a.x, b.x), min(a.y, b.y), min(a.z, b.z)) }
private func pointwiseMax(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { SIMD3(max(a.x, b.x), max(a.y, b.y), max(a.z, b.z)) }
private func pointwiseMin(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> SIMD2<Float> { SIMD2(min(a.x, b.x), min(a.y, b.y)) }
private func pointwiseMax(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> SIMD2<Float> { SIMD2(max(a.x, b.x), max(a.y, b.y)) }
