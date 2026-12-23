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
                XCTAssertTrue(p.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite && $0.y >= -1e-3 || p.material == .cord }, name)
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
            for i in Set(p.index.map { Int($0) }) {
                let a = p.pos[i] * 50, u = p.uv[i] * 50
                XCTAssertTrue(seen.insert([a.x, a.y, a.z, u.x, u.y].map { Int($0.rounded()) }).inserted, "\(p.key) has two points in one place")
                XCTAssertGreaterThan(p.depth[i], 0.9, "\(p.key) loses its lining")
            }
        }
    }
}
