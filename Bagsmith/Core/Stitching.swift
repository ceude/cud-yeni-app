import Foundation

/// The topstitching as thread: every stitch is a round, twisted piece that comes out of the cloth and goes back into it.
struct Stitching {
    private typealias F3 = SIMD3<Float>
    var pos: [SIMD3<Float>] = [], nrm: [SIMD3<Float>] = [], uv: [SIMD2<Float>] = [], tone: [SIMD4<Float>] = [], index: [Int32] = []

    /// One place along a stitch: `s` from hole to hole, how high the middle of the thread is, how thick it is and how light.
    private static let line: [(s: Float, high: Float, thick: Float, light: Float)] = [(0, -0.44, 0.34, 0.5), (0.15, 0.04, 0.46, 0.92), (0.5, 0.13, 0.5, 1), (0.85, 0.04, 0.46, 0.92), (1, -0.44, 0.34, 0.5)]
    /// Around the thread, from one side over the top to the other.
    private static let round: [(side: Float, up: Float, light: Float)] = [-1.75, -0.62, 0.62, 1.75].map { (a: Double) -> (side: Float, up: Float, light: Float) in
        (Float(sin(a)), Float(cos(a)), abs(a) > 1 ? 0.6 : 1)
    }
    /// The twist repeats after this many millimetres.
    static let twist: Float = 2.1

    /// While the bag moves a stitch is a narrow strip.
    private static let quick: [(s: Float, high: Float, thick: Float, light: Float)] = [(0.06, 0.5, 0.5, 0.86), (0.94, 0.5, 0.5, 0.86)]

    /// `v` and `n` are the points of the cloth the stitches hang on, in millimetres.
    init(_ list: [StageFrame.Stitch], _ v: [SIMD3<Float>], _ n: [SIMD3<Float>], moving: Bool = false) {
        let line = moving ? Self.quick : Self.line, round = moving ? [(side: Float(-1), up: Float(0), light: Float(1)), (side: Float(1), up: Float(0), light: Float(1))] : Self.round
        let rows = line.count, cols = round.count, each = rows * cols
        pos.reserveCapacity(list.count * each); nrm.reserveCapacity(list.count * each); uv.reserveCapacity(list.count * each); tone.reserveCapacity(list.count * each)
        index.reserveCapacity(list.count * (rows - 1) * (cols - 1) * 6)
        for s in list {
            let i = Int(s.tri.x), j = Int(s.tri.y), l = Int(s.tri.z)
            func at(_ w: F3) -> F3 { let a: F3 = v[i] * w.x, b: F3 = v[j] * w.y, c: F3 = v[l] * w.z; return a + b + c }
            let a0: F3 = at(s.a), b0: F3 = at(s.b), way: F3 = Self.unit(b0 - a0)
            var up: F3 = n[i] + n[j] + n[l]
            up = Self.unit(up - way * (up * way).sum())
            let side = F3(up.y * way.z - up.z * way.y, up.z * way.x - up.x * way.z, up.x * way.y - up.y * way.x)
            // from hole to hole, with hardly any cloth between two stitches
            let apart: F3 = b0 - a0, long: Float = min(3.8, (apart * apart).sum().squareRoot() + 0.9), run: F3 = way * long
            let from: F3 = (a0 + b0) * 0.5 - run * 0.5, base = Int32(pos.count)
            for p in line {
                let mid: F3 = from + run * p.s + up * p.high, lean: Float = p.s < 0.1 ? -0.7 : (p.s > 0.9 ? 0.7 : 0)
                for (k, r) in round.enumerated() {
                    let out: F3 = side * r.side + up * r.up
                    pos.append(mid + out * p.thick)
                    nrm.append(moving ? up : Self.unit(out + way * lean))
                    uv.append(SIMD2(p.s * long / Self.twist, Float(k) / Float(cols - 1)))
                    let t: Float = p.light * r.light
                    tone.append(SIMD4(t, t, t, 1))
                }
            }
            for y in 0..<Int32(rows - 1) { for x in 0..<Int32(cols - 1) {
                let a: Int32 = base + y * Int32(cols) + x, b: Int32 = a + Int32(cols)
                index += [a, b, a + 1, b, b + 1, a + 1]
            } }
        }
    }

    private static func unit(_ a: F3) -> F3 { let l: Float = (a * a).sum().squareRoot(); return l > 1e-6 ? a / l : F3(0, 1, 0) }
}
