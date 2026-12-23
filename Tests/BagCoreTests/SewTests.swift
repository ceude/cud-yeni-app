import XCTest
@testable import BagCore

/// Sews the real pattern pieces together on paper: every seam has to find its partner, at the same length, at every size.
final class SewTests: XCTestCase {
    private func specs(_ info: PatternInfo, random: Int = 12) -> [BagSpec] {
        var out = [info.base]
        for p in info.presets { var s = info.base; s.w = p.w; s.h = p.h; s.d = p.d; if let e = p.extra { s.extra = e }; out.append(s) }
        // every corner of what can be set: each size at its smallest and largest
        for bits in 0..<(1 << info.dims.count) { var s = info.base; for (i, d) in info.dims.enumerated() { s[d.field] = bits >> i & 1 == 1 ? d.max : d.min }; out.append(s) }
        var r = Seeded(UInt64(info.number) * 131)
        for _ in 0..<random { var s = info.base; for d in info.dims { s[d.field] = r.range(d.min, d.max).rounded() }; out.append(s) }
        var all: [BagSpec] = []
        for (i, s) in out.enumerated() {
            var a = s; a.seam = [10, 7, 15][i % 3]; if info.canPocket { a.pocket = true }; all.append(a)
            if info.canUnline { var b = a; b.lined = false; all.append(b) }
        }
        return all.map(Limits.valid)
    }

    func testEverySeamFindsItsPartner() {
        for info in Catalog.all where info.id != .barrel { for s in specs(info) {
            let bag = Drafter.build(s)
            var body = BagBody(bag); body.apart = 0
            var runs: [(pts: [V3], free: Bool, name: String)] = []
            for part in body.parts {
                let p = bag.piece(part.id)!, n = p.stitch.count
                for i in 0..<n {
                    let a = p.stitch[i], b = p.stitch[(i + 1) % n], long = (b - a).length, k = max(2, Int(long / 2))
                    guard long > 0.5 else { continue }
                    let pts = (0...k).map { body.at(part.id, part.copy, V2.lerp(a, b, Double($0) / Double(k)), 1) }
                    let made = zip(pts, pts.dropFirst()).reduce(0) { $0 + ($1.1 - $1.0).length }, name = "\(s.pattern) \(Int(s.w))x\(Int(s.h))x\(Int(s.d)) \(part.id)\(part.copy) edge \(i)"
                    let t = p.tags[i], free = t == .top || t == .zip || (part.id == .back && t == .curve)
                    // the open mouth of a flat bag bulges; everything else keeps its length but for the thickness of the cloth
                    if !free { XCTAssertEqual(made, long, accuracy: 1.5 + long * 0.006, name + " changes its length") }
                    runs.append((pts, free, name))
                }
            }
            for (i, r) in runs.enumerated() where !r.free {
                var worst = 0.0
                for f in [0, 0.1, 0.3, 0.5, 0.7, 0.9, 1] {
                    let q = r.pts[Int(Double(r.pts.count - 1) * f)]
                    var near = Double.infinity
                    for (j, o) in runs.enumerated() where !o.free {
                        if j == i {
                            // an edge folded onto itself: its other half
                            if r.pts.count > 6 { for (k, v) in o.pts.enumerated() where abs(Double(k) / Double(o.pts.count - 1) - f) > 0.15 { near = min(near, (v - q).length) } }
                            continue
                        }
                        for v in o.pts { near = min(near, (v - q).length) }
                    }
                    worst = max(worst, near)
                }
                XCTAssertLessThan(worst, 2.2, r.name + " has no partner")
            }
        } }
    }

    func testOpeningsAreShorterThanTheirSeams() {
        for info in Catalog.all { for s in specs(info) {
            let bag = Drafter.build(s)
            for st in bag.steps where st.gap {
                guard case .len(let gap)? = st.args.last ?? nil else { XCTFail("no length: \(st.key)"); continue }
                let p = bag.piece(st.show[0])!
                var seam = 0.0
                for (i, t) in p.tags.enumerated() where t == .bottom { seam = max(seam, (p.stitch[(i + 1) % p.stitch.count] - p.stitch[i]).length) }
                if info.id == .bucket { seam = s.h }
                if info.id == .crossbody { seam = s.w + 2 * s.h }
                XCTAssertGreaterThanOrEqual(seam - gap, 30, "\(s.pattern) \(st.key) \(Int(s.w))x\(Int(s.h))x\(Int(s.d)): opening \(gap) in a seam of \(seam)")
                XCTAssertGreaterThanOrEqual(gap, 40, "\(s.pattern) \(st.key) \(Int(s.w))x\(Int(s.h))x\(Int(s.d)): opening too small to turn")
            }
        } }
    }

    func testMarksAndPocketsLieOnTheCloth() {
        for info in Catalog.all { for s in specs(info) {
            let bag = Drafter.build(s), name = "\(s.pattern) \(Int(s.w))x\(Int(s.h))x\(Int(s.d)) \(s.lined ? "" : "unlined")"
            for p in bag.pieces {
                let box = p.cutBox
                for m in p.marks {
                    XCTAssertTrue(m.a.x > box.minX - 0.1 && m.a.x < box.maxX + 0.1 && m.a.y > box.minY - 0.1 && m.a.y < box.maxY + 0.1, "\(name) \(p.id): mark \(m.kind) outside")
                    if m.kind == .cross { XCTAssertTrue(Geo.contains(p.stitch, m.a), "\(name) \(p.id): cross outside the seam line") }
                }
            }
            if let pocket = bag.piece(.pocket), let main = bag.piece(.panel) ?? bag.piece(.side) {
                let b = Box2(pocket.stitch), wide = Box2(main.stitch).w
                guard case .len(let below)? = bag.steps.first(where: { $0.key == "pocket" })?.args.last else { XCTFail("pocket without a place"); continue }
                XCTAssertLessThanOrEqual(b.w, wide - 20, "\(name): pocket wider than the bag"); XCTAssertLessThanOrEqual(below + b.h, s.h - 10, "\(name): pocket reaches the bottom")
            }
        } }
    }

    func testStrapsHaveRoom() {
        for info in Catalog.all where [.tote, .bucket, .barrel].contains(info.id) { for s in specs(info) {
            let bag = Drafter.build(s), strap = bag.piece(.strap)!, name = "\(s.pattern) \(Int(s.w))x\(Int(s.h))x\(Int(s.d)) strap \(Int(s.extra))"
            if let p = bag.piece(.panel) {
                let xs = p.marks.filter { $0.kind == .line }.map(\.a.x).sorted()
                XCTAssertEqual(xs.count, 4, name); XCTAssertEqual(xs[1] - xs[0], strap.stitch[2].y / 4, accuracy: 0.01, name)
                XCTAssertGreaterThanOrEqual(xs[0], s.d / 2 + 5, name + " sits on the side"); XCTAssertGreaterThan(xs[2] - xs[1], 8, name + " ends touch")
                XCTAssertGreaterThan(s.extra, xs[3] - xs[0], name + " too short to reach")
            }
        } }
    }
}
