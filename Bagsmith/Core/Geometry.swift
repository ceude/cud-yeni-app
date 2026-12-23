import Foundation

/// All lengths in the core are millimetres. Flat pieces use y pointing down (like paper), 3D uses y pointing up.
struct V2: Hashable, Codable {
    var x: Double, y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    static func + (a: V2, b: V2) -> V2 { V2(a.x + b.x, a.y + b.y) }
    static func - (a: V2, b: V2) -> V2 { V2(a.x - b.x, a.y - b.y) }
    static func * (a: V2, k: Double) -> V2 { V2(a.x * k, a.y * k) }
    var length: Double { (x * x + y * y).squareRoot() }
    var unit: V2 { let l = length; return l > 1e-9 ? V2(x / l, y / l) : V2(0, 0) }
    static func lerp(_ a: V2, _ b: V2, _ t: Double) -> V2 { V2(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t) }
}

struct V3: Hashable {
    var x: Double, y: Double, z: Double
    init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }
    static func + (a: V3, b: V3) -> V3 { V3(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: V3, b: V3) -> V3 { V3(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: V3, k: Double) -> V3 { V3(a.x * k, a.y * k, a.z * k) }
    static func dot(_ a: V3, _ b: V3) -> Double { a.x * b.x + a.y * b.y + a.z * b.z }
    static func cross(_ a: V3, _ b: V3) -> V3 { V3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }
    var length: Double { (x * x + y * y + z * z).squareRoot() }
    var unit: V3 { let l = length; return l > 1e-9 ? V3(x / l, y / l, z / l) : V3(0, 0, 0) }
    static func lerp(_ a: V3, _ b: V3, _ t: Double) -> V3 { a + (b - a) * t }
}

struct Box2: Equatable {
    var minX: Double, minY: Double, maxX: Double, maxY: Double
    var w: Double { maxX - minX }
    var h: Double { maxY - minY }
    init(_ minX: Double, _ minY: Double, _ maxX: Double, _ maxY: Double) {
        self.minX = minX; self.minY = minY; self.maxX = maxX; self.maxY = maxY
    }
    init(_ pts: [V2]) {
        minX = pts.map(\.x).min() ?? 0; maxX = pts.map(\.x).max() ?? 0
        minY = pts.map(\.y).min() ?? 0; maxY = pts.map(\.y).max() ?? 0
    }
    func intersects(_ o: Box2) -> Bool { minX < o.maxX && o.minX < maxX && minY < o.maxY && o.minY < maxY }
}

enum Geo {
    /// Moves every edge of a closed outline outwards by its own allowance and joins neighbours where they meet.
    /// Edge `i` runs from point `i` to point `i + 1`. Outlines run clockwise as seen on paper.
    static func offset(_ p: [V2], _ allow: [Double]) -> [V2] {
        let n = p.count
        var out: [V2] = []
        out.reserveCapacity(n)
        for i in 0..<n {
            let prev = (i + n - 1) % n, next = (i + 1) % n
            let d1 = (p[i] - p[prev]).unit, d2 = (p[next] - p[i]).unit
            let a = p[i] + V2(d1.y, -d1.x) * allow[prev]
            let b = p[i] + V2(d2.y, -d2.x) * allow[i]
            let cross = d1.x * d2.y - d1.y * d2.x
            if abs(cross) < 1e-6 {
                out.append(abs(allow[prev] - allow[i]) < 1e-6 ? a : V2.lerp(a, b, 0.5))
                continue
            }
            let t = ((b.x - a.x) * d2.y - (b.y - a.y) * d2.x) / cross
            out.append(a + d1 * t)
        }
        return out
    }

    static func contains(_ p: [V2], _ q: V2) -> Bool {
        var inside = false
        for i in p.indices {
            let a = p[i], b = p[(i + 1) % p.count]
            if (a.y > q.y) != (b.y > q.y), q.x < a.x + (b.x - a.x) * (q.y - a.y) / (b.y - a.y) { inside.toggle() }
        }
        return inside
    }

    static func area(_ p: [V2]) -> Double {
        var s = 0.0
        for i in p.indices { let q = p[(i + 1) % p.count]; s += p[i].x * q.y - q.x * p[i].y }
        return abs(s) / 2
    }

    static func perimeter(_ p: [V2]) -> Double {
        p.indices.reduce(0) { $0 + (p[($1 + 1) % p.count] - p[$1]).length }
    }

    /// Points of an arc, both ends included. Angles in degrees, 0 = right, 90 = down (paper).
    static func arc(_ c: V2, _ r: Double, from a: Double, to b: Double, steps: Int) -> [V2] {
        (0...steps).map { (i: Int) -> V2 in
            let part = Double(i) / Double(steps)
            let t: Double = (a + (b - a) * part) * Double.pi / 180
            return V2(c.x + cos(t) * r, c.y + sin(t) * r)
        }
    }

    static func circle(_ r: Double, steps: Int = 96) -> [V2] {
        Array(arc(V2(0, 0), r, from: -90, to: 270, steps: steps).dropLast())
    }
}

/// Deterministic noise, so the same bag always looks the same.
struct Seeded {
    private var s: UInt64
    init(_ seed: UInt64) { s = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> Double {
        s = s &+ 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z = z ^ (z >> 31)
        return Double(z >> 11) / Double(1 << 53)
    }
    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * next() }
}
