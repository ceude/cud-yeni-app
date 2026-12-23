import XCTest
@testable import BagCore

/// The finer cloth may only add detail: nothing may tear, sizes stay as they were and every number is usable.
final class ReliefTests: XCTestCase {
    func testDetailKeepsTheBag() {
        for info in Catalog.all { for quick in [true, false] {
            let bag = Drafter.build(info.base)
            var m = ClothSim.settle(bag.solid)
            let before = m, light = Relief.finish(&m, bag, quick: quick), name = "\(info.id) quick \(quick)"
            XCTAssertEqual(m.parts.count, before.parts.count, name)
            for (i, p) in m.parts.enumerated() {
                let n = p.positions.count, old = before.parts[i]
                XCTAssertGreaterThanOrEqual(n, old.positions.count, name)
                XCTAssertEqual(p.normals.count, n, name); XCTAssertEqual(p.uv.count, n, name); XCTAssertEqual(p.flat.count, n, name)
                XCTAssertEqual(light.out[i].count, n, name); XCTAssertEqual(light.inside[i].count, n, name); XCTAssertEqual(light.room[i].count, n, name)
                XCTAssertTrue(p.indices.allSatisfy { $0 >= 0 && Int($0) < n }, name)
                XCTAssertTrue(p.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite && $0.y >= -1.3 || p.material == .cord }, name)
                XCTAssertTrue(p.normals.allSatisfy { abs($0.length - 1) < 0.02 }, name)
                XCTAssertTrue(light.out[i].allSatisfy { $0.x >= 0 && $0.x <= 1 }, name); XCTAssertTrue(light.inside[i].allSatisfy { $0.x >= 0 && $0.x <= 1 }, name)
                // the first points are the old ones: none may have wandered off
                for k in old.positions.indices { XCTAssertLessThan((p.positions[k] - old.positions[k]).length, 9, name) }
            }
        } }
    }

    func testSeamsStayClosed() {
        // points that lay on each other before still do
        for info in Catalog.all {
            let bag = Drafter.build(info.base)
            var m = ClothSim.settle(bag.solid)
            let before = m
            _ = Relief.finish(&m, bag)
            var at: [V3: [V3]] = [:]
            for (i, p) in before.parts.enumerated() { guard case .cloth = p.material else { continue }; for k in p.positions.indices { at[p.positions[k], default: []].append(m.parts[i].positions[k]) } }
            let gap = at.values.map { (q: [V3]) -> Double in q.map { ($0 - q[0]).length }.max() ?? 0 }.max() ?? 0
            XCTAssertLessThan(gap, 1.5, "\(info.id)")
        }
    }

    func testShadeOnTheTable() {
        for info in Catalog.all {
            let g = StageFrame.make(info.base, quick: true).ground, n = Relief.Ground.side
            XCTAssertEqual(g.dark.count, n * n)
            XCTAssertGreaterThan(g.dark.max() ?? 0, 90, "\(info.id)")
            for i in 0..<n { XCTAssertEqual(max(g.dark[i], g.dark[(n - 1) * n + i], g.dark[i * n], g.dark[i * n + n - 1]), 0, "\(info.id)") }
        }
    }

    /// The lining of a round bag is whole: no slit in the middle of the base, no hole where the strap is sewn in.
    func testRoundLiningIsWhole() {
        let f = StageFrame.make(Catalog.info(.bucket).base, quick: true)
        for p in f.parts {
            guard case .cloth(_, .outer) = p.material else { continue }
            var seen: Set<[Int]> = []
            // the strips along the edges lie over it
            for i in Set(p.index.prefix(p.cloth).map { Int($0) }) {
                let a = p.pos[i] * 50, u = p.uv[i] * 50
                XCTAssertTrue(seen.insert([a.x, a.y, a.z, u.x, u.y].map { Int($0.rounded()) }).inserted, "\(p.key) has two points in one place")
                XCTAssertGreaterThan(p.depth[i], 0.9, "\(p.key) loses its lining")
            }
        }
    }

    /// Unfolded, no thread of cloth runs from one piece to the next, and the strips along the edges stay on their piece.
    func testPiecesComeApart() {
        for info in Catalog.all {
            let f = StageFrame.make(info.base)
            for p in f.parts {
                guard case .cloth = p.material else { continue }
                XCTAssertGreaterThan(p.index.count, p.cloth, "\(p.key) has plain edges")
                for t in stride(from: 0, to: p.index.count, by: 3) { for k in 0..<3 {
                    let a = Int(p.index[t + k]), b = Int(p.index[t + (k + 1) % 3]), d = p.flat[a] - p.flat[b], u = p.uv[a] - p.uv[b]
                    let lies: Float = (d * d).sum().squareRoot(), long: Float = (u * u).sum().squareRoot()
                    // a few triangles in the corners of the edges are measured where they stand; none is longer than one cell of the cloth, so none reaches another piece
                    if t < p.cloth { XCTAssertEqual(lies, long, accuracy: 1.4, "\(p.key)") } else { XCTAssertLessThan(lies, max(long + 1.4, 14), "\(p.key)") }
                } }
            }
        }
    }

    /// Every seam and every open edge has its strip, close to the cloth, and straps end where they are sewn on.
    func testEdgesAndStraps() {
        for info in Catalog.all { for lined in [true, false] {
            var s = info.base
            s.lined = lined
            let f = StageFrame.make(s), cloth = f.parts.filter { if case .cloth = $0.material { return true } else { return false } }
            let all = cloth.flatMap(\.pos)
            for p in f.parts where p.material == .strap || p.material == .cord {
                // both ends touch the bag
                var near: Float = .infinity
                for q in p.pos { for i in stride(from: 0, to: all.count, by: 3) { let d = all[i] - q; near = min(near, (d * d).sum()) }; if near < 9 { break } }
                // the long strap of the crossbody hangs in its rings
                XCTAssertLessThan(near.squareRoot(), info.id == .crossbody ? 25 : 6, "\(info.id) \(p.key)")
                XCTAssertTrue(p.material == .cord || !p.stitches.isEmpty, "\(info.id) \(p.key)")
            }
            let brass = f.parts.contains { $0.material == .metal }
            XCTAssertEqual(brass, [PatternID.pouch, .cosmetic, .boxy, .crossbody, .barrel].contains(info.id), "\(info.id)")
        } }
    }

    /// Woven cloth does not give: away from the seams a stripe stays as wide as it is.
    func testStripesKeepTheirWidth() {
        for info in Catalog.all {
            let bag = Drafter.build(info.base)
            guard bag.solid.pinch == nil else { continue }
            for p in StageFrame.make(info.base).parts {
                guard case .cloth(let id, .outer) = p.material, let line = bag.piece(id)?.stitch else { continue }
                func far(_ q: SIMD2<Float>) -> Double {
                    let at = V2(Double(q.x), Double(q.y))
                    return line.indices.reduce(Double.infinity) { (least: Double, i: Int) -> Double in
                        let a = line[i], d = line[(i + 1) % line.count] - a, l = max(1e-9, d.x * d.x + d.y * d.y), w = at - a
                        return min(least, (w - d * min(1, max(0, (w.x * d.x + w.y * d.y) / l))).length)
                    }
                }
                var wide: [Float] = []
                for t in stride(from: 0, to: p.cloth, by: 3) {
                    let i = Int(p.index[t]), j = Int(p.index[t + 1]), k = Int(p.index[t + 2])
                    let a = p.uv[j] - p.uv[i], b = p.uv[k] - p.uv[i], det = a.x * b.y - a.y * b.x
                    if abs(det) < 0.5 || far(p.uv[i]) < 30 { continue }
                    let du = ((p.pos[j] - p.pos[i]) * b.y - (p.pos[k] - p.pos[i]) * a.y) / det
                    wide.append((du * du).sum().squareRoot())
                }
                if wide.count < 50 { continue }
                wide.sort()
                XCTAssertGreaterThan(wide[wide.count / 200], 0.9, "\(info.id) \(id)")
                XCTAssertLessThan(wide[wide.count - 1 - wide.count / 200], 1.1, "\(info.id) \(id)")
                XCTAssertLessThan(wide[wide.count - 1], 1.2, "\(info.id) \(id)")
            }
        }
    }

    /// The light on the weave needs to know which way the threads run, at every point and on every triangle.
    func testEveryThreadHasADirection() {
        for info in Catalog.all { for lined in [true, false] {
            var s = info.base
            s.lined = lined
            for p in StageFrame.make(s).parts {
                guard case .cloth = p.material else { continue }
                var sum = [SIMD3<Float>](repeating: SIMD3(0, 0, 0), count: p.pos.count), hand = [Float](repeating: 0, count: p.pos.count), flat = 0, twisted = 0
                for t in stride(from: 0, to: p.index.count, by: 3) {
                    let i = Int(p.index[t]), j = Int(p.index[t + 1]), k = Int(p.index[t + 2])
                    let a = p.uv[j] - p.uv[i], b = p.uv[k] - p.uv[i], det = a.x * b.y - a.y * b.x
                    if abs(det) < 1e-7 { flat += 1; continue }
                    let du = ((p.pos[j] - p.pos[i]) * b.y - (p.pos[k] - p.pos[i]) * a.y) / det, l = (du * du).sum().squareRoot()
                    if l < 1e-6 { flat += 1; continue }
                    for v in [i, j, k] {
                        sum[v] += du / l
                        if hand[v] * det < 0 { twisted += 1 } else { hand[v] = det < 0 ? -1 : 1 }
                    }
                }
                let lost = p.index.filter { let d = sum[Int($0)]; return (d * d).sum() < 0.01 }.count
                XCTAssertEqual(flat, 0, "\(info.id) \(p.key) lined \(lined)")
                XCTAssertEqual(twisted, 0, "\(info.id) \(p.key) lined \(lined)")
                XCTAssertEqual(lost, 0, "\(info.id) \(p.key) lined \(lined)")
            }
        } }
    }

    /// The points that keep their places are the same ones from one size to the next, or the cloth would jump instead of gliding.
    func testClothGlides() {
        for info in Catalog.all {
            var one = info.base, two = info.base
            one[.w] = info.base.w - 1; two[.w] = info.base.w + 1
            let a = StageFrame.make(Limits.valid(one), quick: true), b = StageFrame.make(Limits.valid(two), quick: true)
            for (p, q) in zip(a.parts, b.parts) where p.whole == q.whole && p.key == q.key {
                XCTAssertGreaterThan(p.whole, 0, "\(info.id) \(p.key)"); XCTAssertLessThanOrEqual(p.whole, p.pos.count)
                XCTAssertLessThan(p.pos.count - p.whole, p.whole, "\(info.id) \(p.key)")
                for i in stride(from: 0, to: p.whole, by: 7) { let d = p.pos[i] - q.pos[i]; XCTAssertLessThan((d * d).sum().squareRoot(), 16, "\(info.id) \(p.key)") }
            }
        }
    }

    /// Every stitch is a whole piece of thread that rises out of the cloth and ends in it.
    func testStitchesAreThread() {
        for info in Catalog.all {
            for p in StageFrame.make(info.base).parts where !p.stitches.isEmpty {
                let t = Stitching(p.stitches, p.pos, p.nrm), each = t.pos.count / p.stitches.count
                XCTAssertEqual(t.nrm.count, t.pos.count); XCTAssertEqual(t.uv.count, t.pos.count); XCTAssertEqual(t.tone.count, t.pos.count)
                XCTAssertTrue(t.index.allSatisfy { $0 >= 0 && Int($0) < t.pos.count })
                XCTAssertTrue(t.pos.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
                for (k, s) in p.stitches.enumerated() {
                    let own = t.pos[(k * each)..<((k + 1) * each)], i = Int(s.tri.x), up = p.nrm[i], high = own.map { (($0 - p.pos[i]) * up).sum() }
                    XCTAssertLessThan((own.first! - own.last!).x.magnitude, 5, "\(info.id) \(p.key)")
                    XCTAssertGreaterThan(high.max()! - high.min()!, 0.4, "\(info.id) \(p.key)")
                }
            }
        }
    }
}
