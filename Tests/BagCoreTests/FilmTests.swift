import XCTest
@testable import BagCore

/// Every step of every bag has a film, and in none of them does the cloth stretch, vanish or jump.
final class FilmTests: XCTestCase {
    private func specs(_ info: PatternInfo) -> [BagSpec] {
        var out = [info.base]
        for lined in [true, false] {
            var s = info.base
            if info.canUnline { s.lined = lined } else if !lined { continue }
            if info.canPocket { s.pocket = lined }
            if info.canWebbing { s.webbing = !lined }
            out.append(s)
        }
        // the smallest and the largest bag that can be set
        for pick in [0.0, 1.0] { var s = info.base; for d in info.dims { s[d.field] = d.min + (d.max - d.min) * pick }; out.append(Limits.valid(s)) }
        return out
    }

    private func check(_ ids: [PatternID], file: StaticString = #filePath, line: UInt = #line) {
        for id in ids { for spec in specs(Catalog.info(id)) {
            let bag = Drafter.build(spec)
            for step in bag.steps {
                let name = "\(id.rawValue) \(step.key) \(Int(spec.w))x\(Int(spec.h))x\(Int(spec.d))\(spec.lined ? "" : " unlined")"
                guard let f = FilmMaker.film(step, bag) else { XCTFail("no film: " + name, file: file, line: line); continue }
                XCTAssertGreaterThan(f.length, 3, name); XCTAssertLessThan(f.length, 22, name)
                XCTAssertFalse(f.sheets.isEmpty && f.ropes.isEmpty, name)
                for k in 0...6 {
                    let t = f.length * Double(k) / 6
                    var seen = false
                    for (i, s) in f.sheets.enumerated() where s.alpha(t) > 0.02 {
                        seen = true
                        let m = s.solve(t)
                        XCTAssertTrue(m.pos.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }, "\(name): sheet \(i) at \(t)")
                        XCTAssertTrue(m.nrm.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }, "\(name): normals \(i) at \(t)")
                    }
                    XCTAssertTrue(seen || !f.ropes.isEmpty || !f.props.isEmpty, "\(name): nothing to see at \(t)")
                    for h in f.threads {
                        let m = h.mesh(f.sheets[h.host], t)
                        XCTAssertTrue(m.pos.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }, "\(name): thread at \(t)")
                        XCTAssertTrue(m.index.allSatisfy { Int($0) < m.pos.count }, name)
                    }
                    for r in f.ropes where r.alpha(t) > 0.02 { XCTAssertTrue(r.mesh(t).pos.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }, "\(name): cord at \(t)") }
                    let c = f.frame(t)
                    XCTAssertTrue(c.half.x > 5 && c.half.x < 3000 && c.half.y > 5 && c.half.y < 3000 && c.yaw.isFinite && c.pitch.isFinite, "\(name): camera at \(t)")
                }
                // nothing jumps: between two pictures no point moves further than a hand could take it
                let dt = 1.0 / 60
                for t in stride(from: dt, to: f.length, by: f.length / 23) {
                    for (i, s) in f.sheets.enumerated() where s.alpha(t) > 0.3 && s.alpha(t - dt) > 0.3 {
                        var far = 0.0
                        for j in stride(from: 0, to: s.flat.count, by: 7) { far = max(far, (s.pose(s.flat[j], t) - s.pose(s.flat[j], t - dt)).length) }
                        XCTAssertLessThan(far, 60, "\(name): sheet \(i) jumps at \(t)")
                    }
                }
            }
        } }
    }

    func testFilmsOfFlatBags() { check([.tote, .pouch, .cosmetic]) }
    func testFilmsOfBoxes() { check([.boxy, .basket]) }
    func testFilmsOfCordedBags() { check([.drawstring, .gym]) }
    func testFilmsOfFlapBags() { check([.sleeve, .crossbody]) }
    func testFilmsOfRoundBags() { check([.bucket, .barrel]) }
}

final class HullTests: XCTestCase {
    func testTheIronIsASolidWithItsSkinOutside() {
        let m = FilmMesh.hull(FilmMesh.iron(60, 116), [(inset: 0.8, y: 0), (inset: 0, y: 1), (inset: 0, y: 4), (inset: 2, y: 6)])
        XCTAssertTrue(m.pos.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }); XCTAssertTrue(m.nrm.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        XCTAssertEqual(m.pos.map(\.z).max()!, 58, accuracy: 0.5); XCTAssertEqual(m.pos.map(\.x).max()!, 30, accuracy: 0.6)
        // the volume inside is positive only if every triangle faces outwards
        var v: Float = 0
        for i in stride(from: 0, to: m.index.count, by: 3) {
            let a = m.pos[Int(m.index[i])], b = m.pos[Int(m.index[i + 1])], c = m.pos[Int(m.index[i + 2])], x = FilmMesh.cross(b, c)
            v += (a.x * x.x + a.y * x.y + a.z * x.z) / 6
        }
        XCTAssertGreaterThan(v, 20000); XCTAssertLessThan(v, 60 * 116 * 6)
    }
}
