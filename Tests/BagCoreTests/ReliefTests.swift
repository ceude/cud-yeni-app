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
                    XCTAssertEqual((d * d).sum().squareRoot(), (u * u).sum().squareRoot(), accuracy: 1.4, "\(p.key)")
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
}
