import Foundation

/// Looking closely. It knows the spot the view turns around and how near it is, zooms to the fingers instead of to the middle,
/// keeps what lies under them there, and never loses the bag or goes through its cloth.
struct Loupe {
    typealias F3 = SIMD3<Float>
    /// What the view turns around, in the bag's own directions, seen from its middle.
    var spot = F3(0, 0, 0)
    var zoom: Float = 1
    /// Where both are on their way to.
    var spotGoal: F3?, zoomGoal: Float?
    /// Cloth that lies between the spot and the viewer: the camera stays in front of it.
    private(set) var cover: Float = 0
    /// Half the size of everything that can be looked at.
    var half = F3(1, 1, 1)
    /// The distance that shows the whole bag, and the nearest one.
    var base: Float = 10, nearest: Float = 2
    /// How the camera stands: turned around the bag, tilted down, and lifted by this share of the distance.
    var yaw: Float = 0, tilt: Float = 0, rise: Float = 0

    var most: Float { max(2.4, base / nearest) }
    /// 0 for the whole bag, 1 once it is really close.
    private static func close(_ z: Float) -> Float { let t: Float = min(1, max(0, (z - 1) / 2)); return t * t * (3 - 2 * t) }
    private func far(_ z: Float, _ cover: Float) -> Float { base / z + Self.close(z) * cover }
    var distance: Float { far(zoom, cover) }

    // MARK: Directions

    private var up: F3 { F3(0, cos(tilt), -sin(tilt)) }
    private var ahead: F3 { F3(0, -sin(tilt), -cos(tilt)) }
    /// How deep the spot lies in the picture, and how high in it, as shares of the distance.
    private var deep: Float { 1 + rise * sin(tilt) }
    private var line: Float { -rise * cos(tilt) / deep }
    static func turn(_ p: F3, _ a: Float) -> F3 { F3(p.x * cos(a) + p.z * sin(a), p.y, p.z * cos(a) - p.x * sin(a)) }

    /// The camera, seen from the middle of the bag.
    var eye: F3 { Self.turn(spot, yaw) + F3(0, sin(tilt) + rise, cos(tilt)) * distance }
    /// Where a point of the bag shows up: right, up (as slopes from the middle of the picture) and how deep.
    func seen(_ p: F3) -> F3 {
        let v = Self.turn(p, yaw) - eye, d = (v * ahead).sum()
        return F3(v.x / d, (v * up).sum() / d, d)
    }

    // MARK: Hands

    /// From now on the view turns around what lies as deep as this point (in the bag's own directions), without moving the picture.
    mutating func hold(_ p: F3, among parts: [StageFrame.Part] = [], mid: Float = 0, scale: Float = 1) {
        spotGoal = nil; zoomGoal = nil
        let from = eye, d: Float = seen(p).z
        guard d > 0.01 else { return }
        spot = Self.turn(from + ahead * d + up * (line * d), -yaw)
        cover = Self.cloth(over: spot, towards: towards, parts, mid, scale)
        // the zoom that belongs to this distance
        let want: Float = d / deep
        var a: Float = 0.4, b: Float = most
        for _ in 0..<30 { let m: Float = (a + b) / 2; if far(m, cover) > want { a = m } else { b = m } }
        zoom = (a + b) / 2
    }

    /// Two fingers: apart by `s`, and from `a` to `b` (slopes from the middle of the picture, right and up).
    mutating func pinch(_ s: Float, _ a: SIMD2<Float>, _ b: SIMD2<Float>) {
        spotGoal = nil; zoomGoal = nil
        let old: Float = distance * deep
        zoom = min(most, max(0.75, zoom * s))
        let new: Float = distance * deep
        let x: Float = old * a.x - new * b.x, y: Float = old * (a.y - line) - new * (b.y - line)
        let p: F3 = spot + Self.turn(F3(x, 0, 0) + up * y, -yaw)
        spot = pointwiseMin(half, pointwiseMax(-half, p))
    }

    /// After the fingers have gone: a view of the whole bag stands straight again, and the edge of the bag stays in reach.
    mutating func settle(home: Bool = false) {
        if home || zoom < 1.06 { if zoom != 1 || spot != F3(0, 0, 0) { zoomGoal = 1; spotGoal = F3(0, 0, 0) }; return }
        let reach: F3 = half * min(1, (1 - 1 / zoom) * 1.4), p: F3 = pointwiseMin(reach, pointwiseMax(-reach, spot))
        if p != spot { spotGoal = p }
    }

    /// Goes to a point of the bag, or home from there.
    mutating func visit(_ p: F3, _ z: Float) { spotGoal = p; zoomGoal = min(most, z) }

    /// Moves on by one frame; true while there is still something to see. `free` turns off keeping clear of the cloth, as for glass.
    mutating func step(_ dt: Float, among parts: [StageFrame.Part], mid: Float, scale: Float, free: Bool = false) -> Bool {
        var moving = false
        let ease: Float = 1 - exp(-dt * 9)
        if let g = zoomGoal { let d: Float = g - zoom; zoom += d * ease; if abs(d) > 0.002 { moving = true } else { zoom = g; zoomGoal = nil } }
        if let g = spotGoal { let d: F3 = g - spot; spot += d * ease; if (d * d).sum() > 0.00002 { moving = true } else { spot = g; spotGoal = nil } }
        let want: Float = free || zoom <= 1 ? 0 : Self.cloth(over: spot, towards: towards, parts, mid, scale), gap: Float = want - cover
        if abs(gap) > 0.004 { cover += gap * (1 - exp(-dt * 8)); if zoom > 1 { moving = true } } else { cover = want }
        return moving
    }

    /// From the spot to the camera, in the bag's own directions.
    private var towards: F3 { let v: F3 = Self.turn(F3(0, sin(tilt) + rise, cos(tilt)), -yaw); return v / (v * v).sum().squareRoot() }

    // MARK: Things in the way

    /// How much of a strap or a cord is left when the camera comes close to it: it turns to glass before the camera could cut through it.
    func glass(_ p: StageFrame.Part, _ mid: Float, _ scale: Float) -> Float {
        guard zoom > 1 else { return 1 }
        let e: F3 = Self.turn(eye, -yaw)
        var near: Float = .infinity
        for i in stride(from: 0, to: p.pos.count, by: 7) { let q = p.pos[i], d = F3(q.x * scale - e.x, q.y * scale - mid - e.y, q.z * scale - e.z); near = min(near, (d * d).sum()) }
        // the nearest look at the strap itself is from further away than this
        let t: Float = min(1, max(0, (near.squareRoot() / nearest - 0.42) / 0.26))
        return t * t * (3 - 2 * t)
    }


    /// How far away the last cloth on the way from a spot towards the viewer is; 0 if nothing is in the way. `mid` is the height of the bag's middle, `scale` the length of a millimetre.
    static func cloth(over spot: F3, towards v: F3, _ parts: [StageFrame.Part], _ mid: Float, _ scale: Float) -> Float {
        var most: Float = 0
        for q in parts {
            guard case .cloth(_, .outer) = q.material else { continue }
            func at(_ i: Int32) -> F3 { let p = q.pos[Int(i)]; return F3(p.x * scale, p.y * scale - mid, p.z * scale) - spot }
            var k = 0
            while k + 2 < q.cloth {
                let a = at(q.index[k]), b = at(q.index[k + 1]), c = at(q.index[k + 2])
                k += 3
                // does the line go through the triangle
                let u = b - a, w = c - a
                let h = F3(v.y * w.z - v.z * w.y, v.z * w.x - v.x * w.z, v.x * w.y - v.y * w.x)
                let det: Float = (u * h).sum()
                if abs(det) < 1e-9 { continue }
                let s: Float = -(a * h).sum() / det
                if s < 0 || s > 1 { continue }
                let r = F3(-a.y * u.z + a.z * u.y, -a.z * u.x + a.x * u.z, -a.x * u.y + a.y * u.x)
                let t: Float = (v * r).sum() / det
                if t < 0 || s + t > 1 { continue }
                most = max(most, (w * r).sum() / det)
            }
        }
        return most > 4 * scale ? most : 0
    }
}
