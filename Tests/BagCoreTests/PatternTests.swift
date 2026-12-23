import XCTest
@testable import BagCore

/// The promise of the app: whatever size you set, the pieces fit together.
final class PatternTests: XCTestCase {
    /// The default, every preset, the smallest, the largest and random sizes of a pattern.
    func specs(_ info: PatternInfo, random: Int = 40) -> [BagSpec] {
        var out = [info.base]
        for p in info.presets { var s = info.base; s.w = p.w; s.h = p.h; s.d = p.d; if let e = p.extra { s.extra = e }; out.append(s) }
        for pick in [0.0, 1.0] { var s = info.base; for d in info.dims { s[d.field] = d.min + (d.max - d.min) * pick }; out.append(s) }
        var r = Seeded(UInt64(info.number) * 77)
        for _ in 0..<random {
            var s = info.base
            for d in info.dims { s[d.field] = r.range(d.min, d.max).rounded() }
            s.seam = [6, 7, 10, 12.7, 15][Int(r.range(0, 4.99))]
            if info.canUnline { s.lined = r.next() > 0.5 }
            if info.canPocket { s.pocket = r.next() > 0.5 }
            if info.canWebbing { s.webbing = r.next() > 0.5 }
            out.append(s)
        }
        // a bag whose side is shorter than half its base can't be drafted; the app keeps sizes out of there
        return out.map(Limits.valid)
    }

    func testEveryFoldAndSeamKeepsItsLength() {
        for info in Catalog.all { for s in specs(info) {
            let worst = Verifier.worst(Drafter.build(s).solid)
            XCTAssertLessThan(worst, 1.0, "\(s)")
        } }
    }

    func testFinishedSizeIsTheSizeAskedFor() {
        for info in Catalog.all where ![.pouch, .gym, .sleeve, .cosmetic].contains(info.id) { for s in specs(info) where s.d >= 1 || info.dims.allSatisfy({ $0.kind != .depth }) {
            let pts = Drafter.build(s).solid.patches.filter { !$0.draped }.flatMap { p in p.vs.flatMap { v in p.us.map { u in p.map(u, v).1 } } }
            let w = pts.map(\.x).max()! - pts.map(\.x).min()!, h = pts.map(\.y).max()! - pts.map(\.y).min()!, d = pts.map(\.z).max()! - pts.map(\.z).min()!
            let want: (Double, Double, Double)
            switch info.id { case .bucket: want = (s.w, s.h, s.w); case .barrel: want = (s.w, s.h, s.h); default: want = (s.w, s.h, s.d) }
            XCTAssertEqual(w, want.0, accuracy: 1.2, "\(s)"); XCTAssertEqual(h, want.1, accuracy: 1.2, "\(s)"); XCTAssertEqual(d, want.2, accuracy: 1.2, "\(s)")
        } }
    }

    func testPouchesEndUpAsTallAsAsked() {
        for s in specs(Catalog.info(.cosmetic)) { XCTAssertEqual(Drafter.build(s).solid.size.y, s.h, accuracy: 0.01) }
        for s in specs(Catalog.info(.pouch)) { XCTAssertEqual(Drafter.build(s).piece(.panel)!.stitch[2].y + Drafter.zipGap / 2, s.h, accuracy: 0.01) }
    }

    func testZipSeamsStayClearOfTheTeeth() {
        for info in Catalog.all { for s in specs(info) { for p in Drafter.build(s).pieces { for i in p.tags.indices where p.tags[i] == .zip { XCTAssertLessThanOrEqual(p.allow[i], 7) } } } }
    }

    func testStrapsKeepTheirLengthAboveTheBag() {
        var s = Catalog.info(.tote).base
        XCTAssertEqual(Drafter.build(s).piece(.strap)!.cutBox.w - 2 * s.seam, s.extra, accuracy: 1e-6)
        s.lined = false   // 3 cm hidden in the hem and 3 cm back up over it, at both ends
        XCTAssertEqual(Drafter.build(s).piece(.strap)!.cutBox.w - 4 * 30, s.extra, accuracy: 1e-6)
    }

    func testCornerSquaresAreHalfTheDepthFromTheRawEdge() {
        var s = Catalog.info(.tote).base
        s.d = 120; s.seam = 10
        let c = Drafter.build(s).piece(.panel)!.cut
        XCTAssertEqual(c[2].y, c[3].y, accuracy: 1e-9)
        XCTAssertEqual(c[2].x - c[3].x, 60, accuracy: 1e-6)
        XCTAssertEqual(c[4].y - c[3].y, 60, accuracy: 1e-6)
        // 36 wide + 12 deep + two seams; 38 high + half the depth + two seams
        let b = Drafter.build(s).piece(.panel)!.cutBox
        XCTAssertEqual(b.w, 360 + 120 + 20, accuracy: 1e-6)
        XCTAssertEqual(b.h, 380 + 60 + 20, accuracy: 1e-6)
    }

    func testRoundPiecesMatchTheirTubes() {
        for s in specs(Catalog.info(.bucket)) {
            let p = Drafter.build(s), side = p.piece(.side)!, tube = (side.stitch[1].x - side.stitch[0].x) * Double(side.quantity[.outer]!)
            XCTAssertEqual(Geo.perimeter(p.piece(.base)!.stitch), tube, accuracy: tube * 0.001)
        }
        for s in specs(Catalog.info(.barrel)) {
            let p = Drafter.build(s), body = p.piece(.body)!
            XCTAssertEqual(Geo.perimeter(p.piece(.end)!.stitch), body.stitch[2].y + Drafter.zipGap, accuracy: s.h * 0.004)
        }
    }

    func testSideStripMatchesThePanelItGoesAround() {
        for s in specs(Catalog.info(.crossbody)) {
            let p = Drafter.build(s), panel = p.piece(.panel)!
            XCTAssertEqual(Geo.perimeter(panel.stitch) - s.w, p.piece(.gusset)!.stitch[1].x, accuracy: 1.0)
        }
    }

    func testAllowancesGoOutwards() {
        for info in Catalog.all { for s in specs(info, random: 10) { for p in Drafter.build(s).pieces {
            XCTAssertGreaterThan(Geo.area(p.cut), Geo.area(p.stitch), "\(info.id) \(p.id)")
            XCTAssertEqual(p.allow.count, p.stitch.count); XCTAssertEqual(p.tags.count, p.stitch.count)
        } } }
    }

    func testPiecesNeverOverlapOnFabricOrPaper() {
        for info in Catalog.all { for s in specs(info, random: 8) {
            let bag = Drafter.build(s)
            for width in [1100.0, 1400, 1500] { for cloth in Cloth.allCases {
                guard let plan = bag.fabricPlan(cloth, width: width), !plan.slots.isEmpty else { continue }
                let b = plan.slots.map { Box2($0.slot.x, $0.slot.y, $0.slot.x + $0.slot.w, $0.slot.y + $0.slot.h) }
                XCTAssertEqual(b.count, bag.pieces.reduce(0) { $0 + ($1.quantity[cloth] ?? 0) })
                for i in b.indices { XCTAssertLessThanOrEqual(b[i].maxX, width); for j in b.indices where j > i { XCTAssertFalse(b[i].intersects(b[j]), "\(s)") } }
            } }
            for paper in Paper.allCases {
                let plan = bag.printPlan(paper, strips: true)
                XCTAssertEqual(plan.slots.filter { $0.piece != nil }.count, bag.pieces.count)
                let b = plan.slots.map { Box2($0.slot.x, $0.slot.y, $0.slot.x + $0.slot.w, $0.slot.y + $0.slot.h) }
                // a test square cut in two by a page edge can't be measured
                for (k, s) in plan.slots.enumerated() where s.piece == nil {
                    XCTAssertTrue(Nesting.inOneTile(b[k].minX, b[k].maxX, plan.tileW) && Nesting.inOneTile(b[k].minY, b[k].maxY, plan.tileH), "\(paper)")
                }
                for i in b.indices {
                    for j in b.indices where j > i { XCTAssertFalse(b[i].intersects(b[j])) }
                    // every corner of every piece lands on a printed page
                    for q in [V2(b[i].minX + 1, b[i].minY + 1), V2(b[i].maxX - 1, b[i].maxY - 1)] {
                        XCTAssertTrue(plan.pages.contains { q.x >= Double($0.col) * plan.tileW && q.x <= Double($0.col + 1) * plan.tileW && q.y >= Double($0.row) * plan.tileH && q.y <= Double($0.row + 1) * plan.tileH })
                    }
                }
            }
        } }
    }

    func testStepsPointAtRealPieces() {
        for info in Catalog.all { for s in specs(info, random: 12) {
            let bag = Drafter.build(s)
            XCTAssertEqual(Set(bag.steps.map(\.key)).count, bag.steps.count, "\(info.id)")
            for st in bag.steps where !st.show.isEmpty && st.key != "strapCross" && st.key != "strapOn" {
                let shown = st.show.compactMap { bag.piece($0) }
                XCTAssertFalse(shown.isEmpty, "\(info.id) \(st.key)")
                if !st.sew.isEmpty { XCTAssertTrue(shown.contains { p in p.tags.contains { st.sew.contains($0) } || st.sew.contains(.fold) }, "\(info.id) \(st.key)") }
            }
        } }
    }

    func testClothSettlesWithoutBlowingUp() {
        for info in Catalog.all { for s in specs(info, random: 3) {
            let m = ClothSim.settle(Drafter.build(s).solid), big = max(s.w, s.h, s.d, s.extra) * 2.6 + 120
            for p in m.parts {
                XCTAssertEqual(p.flat.count, p.positions.count)
                XCTAssertTrue(p.positions.allSatisfy { $0.x.isFinite && abs($0.x) < big && $0.y > -1 && $0.y < big && abs($0.z) < big }, "\(s) \(p.material)")
                // unfolded, the good side of every piece faces the viewer
                guard case .cloth(_, .outer) = p.material else { continue }
                var up = 0, down = 0
                for i in stride(from: 0, to: p.indices.count, by: 3) {
                    let a = p.flat[Int(p.indices[i])], b = p.flat[Int(p.indices[i + 1])], c = p.flat[Int(p.indices[i + 2])]
                    let z = V3.cross(b - a, c - a).z
                    if z > 1e-6 { up += 1 } else if z < -1e-6 { down += 1 }
                }
                XCTAssertEqual(down, 0, "\(info.id) \(p.material) \(up) up")
            }
        } }
    }

    func testMeasurementsReadWell() {
        XCTAssertEqual(Units.cm.text(425), "42.5 cm"); XCTAssertEqual(Units.cm.text(420), "42 cm"); XCTAssertEqual(Units.cm.text(425, comma: true), "42,5 cm")
        XCTAssertEqual(Units.cm.text(3), "3 mm"); XCTAssertEqual(Units.cm.text(10), "1 cm")
        XCTAssertEqual(Units.inch.text(25.4 * 16.75), "16 3/4″"); XCTAssertEqual(Units.inch.text(25.4 * 0.375), "3/8″"); XCTAssertEqual(Units.inch.text(25.4 * 2), "2″")
        XCTAssertEqual(Units.cm.fabric(612), "65 cm"); XCTAssertEqual(Units.cm.fabric(1210), "1.25 m"); XCTAssertEqual(Units.inch.fabric(914.4 * 0.6), "5/8 yd")
        XCTAssertEqual(fillIn("%2$@ of %1$@", ["a", "b"]), "b of a"); XCTAssertEqual(fillIn("%@ x %@", ["a", "b"]), "a x b")
    }

    func testEveryStepHasItsWords() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Bagsmith/Localizable.xcstrings")
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]), strings = try XCTUnwrap(root["strings"] as? [String: Any])
        func en(_ k: String) -> String? { (((strings[k] as? [String: Any])?["localizations"] as? [String: Any])?["en"] as? [String: Any]).flatMap { ($0["stringUnit"] as? [String: Any])?["value"] as? String } }
        for info in Catalog.all {
            XCTAssertNotNil(en("pattern." + info.id.rawValue))
            for p in info.presets { XCTAssertNotNil(en("preset." + p.key), p.key) }
            for d in info.dims { XCTAssertNotNil(en("dim." + d.kind.rawValue)) }
            for s in specs(info, random: 10) {
                let bag = Drafter.build(s)
                for st in bag.steps {
                    XCTAssertNotNil(en("step.\(st.key).t"), st.key)
                    let body = en("step.\(st.key).b") ?? ""
                    let wants = (1...4).last { body.contains("%\($0)$@") } ?? 0
                    XCTAssertLessThanOrEqual(wants, st.args.count, "\(info.id) \(st.key)")
                }
                for p in bag.pieces { XCTAssertNotNil(en("piece." + p.id.rawValue)) }
                for n in bag.notions { XCTAssertNotNil(en("notion." + n.kind.rawValue)) }
            }
        }
    }
}
