import XCTest
@testable import BagCore

/// Looking closely at a bag.
final class LoupeTests: XCTestCase {
    private typealias F3 = SIMD3<Float>
    private static let k: Float = 0.01

    private func loupe(_ f: StageFrame, _ yaw: Float, _ tilt: Float) -> (Loupe, Float) {
        var l = Loupe()
        let size = (f.high - f.low) * Self.k
        l.half = size / 2; l.base = max(size.x, size.y) / 0.36; l.nearest = 2.35; l.yaw = yaw; l.tilt = tilt; l.rise = -0.0085
        return (l, (f.high.y + f.low.y) / 2 * Self.k)
    }
    private func corners(_ f: StageFrame, _ mid: Float, _ count: Int = 40) -> [F3] {
        // points of the cloth all over the bag
        f.parts.flatMap { (p: StageFrame.Part) -> [F3] in
            guard case .cloth(_, .outer) = p.material else { return [] }
            return stride(from: 0, to: p.pos.count, by: max(1, p.pos.count / count)).map { let q = p.pos[$0] * Self.k; return F3(q.x, q.y - mid, q.z) }
        }
    }

    /// Two fingers on a spot: taking hold leaves the picture alone, and what they hold stays under them.
    func testTheSpotStaysUnderTheFingers() {
        var held = 0, tried = 0
        for id in [PatternID.tote, .pouch, .barrel, .crossbody] {
            let f = StageFrame.make(Catalog.info(id).base)
            for (yaw, tilt) in [(Float(-0.5), Float(0.16)), (1.1, 0.6), (3.0, 1.1), (-2.2, -0.1)] {
                let (start, mid) = loupe(f, yaw, tilt), all = corners(f, mid)
                for p in all {
                    var l = start
                    let before = all.map(l.seen), at = l.seen(p)
                    l.hold(p, among: f.parts, mid: mid, scale: Self.k)
                    if l.zoom < l.most * 0.98 {
                        for (a, b) in zip(before, all.map(l.seen)) { XCTAssertEqual(a.x, b.x, accuracy: 0.002, "\(id)"); XCTAssertEqual(a.y, b.y, accuracy: 0.002, "\(id)") }
                    }
                    // slowly nearer, then to the side
                    var finger = SIMD2<Float>(at.x, at.y)
                    // the spot may not leave the bag: at its limit the picture gives way instead
                    var inside = true
                    func pinch(_ s: Float, _ a: SIMD2<Float>, _ b: SIMD2<Float>) {
                        l.pinch(s, a, b)
                        if abs(l.spot.x) > l.half.x * 0.999 || abs(l.spot.y) > l.half.y * 0.999 || abs(l.spot.z) > l.half.z * 0.999 { inside = false }
                    }
                    for _ in 0..<8 { pinch(1.12, finger, finger) }
                    let to = finger * 0.5
                    pinch(1, finger, to); finger = to
                    let now = l.seen(p)
                    held += inside ? 1 : 0; tried += 1
                    if inside { XCTAssertEqual(now.x, finger.x, accuracy: 0.003, "\(id)"); XCTAssertEqual(now.y, finger.y, accuracy: 0.003, "\(id)") }
                    XCTAssertGreaterThan(l.zoom, 1.5)
                }
            }
        }
        print("held \(held) of \(tried)")
        XCTAssertGreaterThan(held * 2, tried)
    }

    /// Two taps bring every corner to the middle, near enough to count stitches, and turning around it never goes through the cloth.
    func testEveryCornerComesNear() {
        for info in Catalog.all {
            let f = StageFrame.make(info.base)
            let (start, mid) = loupe(f, 0.4, 0.3)
            for p in corners(f, mid, 5) {
                var l = start
                l.hold(p, among: f.parts, mid: mid, scale: Self.k)
                l.visit(p, l.most)
                var turns = 0
                while l.step(1 / 15, among: f.parts, mid: mid, scale: Self.k) { turns += 1; if turns > 100 { break } }
                XCTAssertLessThan(turns, 100, "\(info.id) never comes to rest")
                let at = l.seen(p)
                XCTAssertLessThan(abs(at.x), 0.02, "\(info.id)"); XCTAssertLessThan(abs(at.y), 0.04, "\(info.id)")
                for a in 0..<6 {
                    l.yaw = Float(a) * .pi / 3
                    for _ in 0..<90 { if !l.step(1 / 15, among: f.parts, mid: mid, scale: Self.k) { break } }
                    let out = Loupe.turn(l.eye, -l.yaw), way = out - l.spot, v = way / (way * way).sum().squareRoot()
                    XCTAssertEqual(Loupe.cloth(over: out, towards: v, f.parts, mid, Self.k), 0, "\(info.id): the camera is inside the bag")
                    XCTAssertGreaterThan((way * way).sum().squareRoot() - l.cover, 1.2, "\(info.id): too near")
                }
            }
        }
    }

    /// The bag cannot be pushed away, and a view of all of it stands in the middle again.
    func testTheBagIsNeverLost() {
        let f = StageFrame.make(Catalog.info(.tote).base)
        var (l, mid) = loupe(f, -0.5, 0.2)
        func rest() { for _ in 0..<600 { if !l.step(1 / 60, among: f.parts, mid: mid, scale: Self.k) { return } }; XCTFail("never comes to rest") }
        for i in 0..<60 { l.pinch(i % 3 == 0 ? 1.4 : 0.9, SIMD2(0.2, 0.1), SIMD2(-0.2, 0.3)) }
        XCTAssertLessThanOrEqual(abs(l.spot.x), l.half.x); XCTAssertLessThanOrEqual(abs(l.spot.y), l.half.y)
        l.settle(); rest()
        XCTAssertGreaterThan(l.zoom, 1)
        for _ in 0..<40 { l.pinch(0.8, SIMD2(0.1, 0.1), SIMD2(0.1, 0.1)) }
        XCTAssertEqual(l.zoom, 0.75)
        l.settle(); rest()
        XCTAssertEqual(l.zoom, 1); XCTAssertEqual(l.spot, SIMD3(0, 0, 0)); XCTAssertEqual(l.distance, l.base)
        mid = 0
    }

    /// Looking through the cloth happens on every frame of a turn.
    func testLookingIsQuick() {
        let f = StageFrame.make(Catalog.info(.crossbody).base), v = SIMD3<Float>(0.3, 0.4, 0.866)
        let t = Date()
        for i in 0..<100 { _ = Loupe.cloth(over: SIMD3(Float(i) * 0.01, 0, 0), towards: v, f.parts, 1, Self.k) }
        print("one look \(Date().timeIntervalSince(t) * 10) ms")
    }

    /// Close to a rim the handle in front of it gives way; a look at the handle itself shows it.
    func testHandlesGiveWay() {
        let f = StageFrame.make(Catalog.info(.tote).base), straps = f.parts.filter { $0.material == .strap }
        var (l, mid) = loupe(f, 0, 0.9)
        XCTAssertTrue(straps.allSatisfy { l.glass($0, mid, Self.k) == 1 })
        for p in straps {
            // the highest point of each handle, from where one looks at it
            let top = p.pos.max { $0.y < $1.y }! * Self.k, at = SIMD3<Float>(top.x, top.y - mid, top.z)
            l.hold(at, among: f.parts, mid: mid, scale: Self.k); l.visit(at, l.most)
            for _ in 0..<200 { if !l.step(1 / 30, among: f.parts, mid: mid, scale: Self.k) { break } }
            XCTAssertGreaterThan(l.glass(p, mid, Self.k), 0.95)
        }
        // whatever the camera comes nearer to than 8 cm is gone, all around
        for a in 0..<24 { for t in 0..<5 {
            l.yaw = Float(a) * .pi / 12; l.tilt = Float(t) * 0.28
            l.spot = SIMD3(0, f.solid.y * Self.k - mid, f.solid.z * Self.k / 2); l.zoom = l.most
            for p in straps {
                let e = Loupe.turn(l.eye, -l.yaw), near = p.pos.map { q -> Float in let d = SIMD3<Float>(q.x * Self.k, q.y * Self.k - mid, q.z * Self.k) - e; return (d * d).sum() }.min()!.squareRoot()
                if near < 0.8 { XCTAssertEqual(l.glass(p, mid, Self.k), 0) }
            }
        } }
        mid = 0
    }
}
