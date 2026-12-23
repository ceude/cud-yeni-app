import SceneKit
import SwiftUI
import UIKit

/// Everything the scene needs for one version of the bag, computed off the main thread.
struct StageFrame {
    struct Part {
        var key: String
        var material: MeshPart.Material
        var pos: [SIMD3<Float>], nrm: [SIMD3<Float>], flat: [SIMD3<Float>]
        var uv: [SIMD2<Float>], shade: [SIMD4<Float>]
        var index: [Int32]
        var stitches: [Stitch]
    }
    /// One visible stitch: both ends as weights of the triangle it lies on, so it follows the cloth.
    struct Stitch { var tri: SIMD3<Int32>; var a: SIMD3<Float>; var b: SIMD3<Float> }
    var parts: [Part]
    var low: SIMD3<Float>, high: SIMD3<Float>
    var flatSize: SIMD2<Float>, flatCentre: Float
    var pull: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)?
    var button: (SIMD3<Float>, SIMD3<Float>)?
    var knots: [SIMD3<Float>]
    var solid: SIMD3<Float>
    var spec: BagSpec
    var pocket: Pocket?

    /// The patch pocket on the lining. Every point hangs on a triangle of the bag's cloth, so it follows the bag.
    struct Pocket {
        var host: String
        var part: Part
        var across: Int
        var hang: [(tri: SIMD3<Int32>, w: SIMD3<Float>)]
        /// Which side of the bag it is on, as an angle around the vertical axis.
        var side: Float
    }

    static func f(_ v: V3) -> SIMD3<Float> { SIMD3(Float(v.x), Float(v.y), Float(v.z)) }

    static func make(_ spec: BagSpec, quick: Bool = false) -> StageFrame {
        let bag = Drafter.build(spec)
        let m = quick ? ClothSim.settle(bag.solid, steps: 26, iterations: 6) : ClothSim.settle(bag.solid)
        let parts = m.parts.enumerated().map { (number: Int, p: MeshPart) -> Part in
            var shade = [SIMD4<Float>](repeating: SIMD4(1, 1, 1, 1), count: p.uv.count)
            var stitches: [Stitch] = []
            if case .cloth(let id, _) = p.material, let piece = bag.piece(id) {
                let s = piece.stitch, n = s.count
                // cloth is a little darker where it dips into a seam
                for i in p.uv.indices {
                    let q = p.uv[i]
                    var near = 100.0
                    for j in 0..<n {
                        let a = s[j], e = s[(j + 1) % n] - a, l2 = e.x * e.x + e.y * e.y
                        if l2 < 1e-9 { continue }
                        let t = min(1, max(0, ((q.x - a.x) * e.x + (q.y - a.y) * e.y) / l2))
                        let dx = q.x - a.x - e.x * t, dy = q.y - a.y - e.y * t
                        near = min(near, dx * dx + dy * dy)
                    }
                    let d = min(1, near.squareRoot() / 7), v = Float(0.66 + 0.34 * d * (2 - d))
                    shade[i] = SIMD4(v, v, v, 1)
                }
                if case .cloth(_, .outer) = p.material { stitches = sew(p, piece) }
            }
            return Part(key: "\(p.material)#\(number)", material: p.material, pos: p.positions.map(f), nrm: p.normals.map(f), flat: p.flat.map(f),
                        uv: p.uv.map { SIMD2(Float($0.x), Float($0.y)) }, shade: shade, index: p.indices, stitches: stitches)
        }
        let made: Pocket? = bag.piece(.pocket).flatMap { sewPocket($0, bag, m, parts) }
        return StageFrame(parts: parts, low: f(m.low), high: f(m.high), flatSize: SIMD2(Float(m.flatSize.x), Float(m.flatSize.y)), flatCentre: Float(m.flatCentre),
                          pull: m.pull.map { (f($0.at), f($0.along), f($0.up)) }, button: m.button.map { (f($0.at), f($0.up)) }, knots: m.knots.map(f),
                          solid: f(bag.solid.size), spec: spec, pocket: made)
    }
}

extension StageFrame {
    /// Hangs the pocket 6 cm below the top edge, centred on the back, just as the steps say.
    static func sewPocket(_ piece: CutPiece, _ bag: BagPattern, _ m: BagMesh, _ parts: [Part]) -> Pocket? {
        let id: PieceID = bag.piece(.side) == nil ? .panel : .side
        guard let host = m.parts.firstIndex(where: { $0.material == .cloth(id, .outer) }), let wall = bag.piece(id) else { return nil }
        let p = m.parts[host], size = Box2(piece.stitch), whole = Box2(wall.stitch), below = 60.0
        let middle: Double
        if id == .panel { middle = (whole.minX + whole.maxX) / 2 } else {
            // a round bag has no back panel: take the spot furthest back, clear of the side seam
            let row = p.uv.indices.filter { abs(p.uv[$0].y - below - size.h / 2) < whole.h / 6 }
            guard let back = row.min(by: { p.positions[$0].z < p.positions[$1].z }) else { return nil }
            let edge: Double = size.w / 2 + 8
            middle = min(max(p.uv[back].x, whole.minX + edge), max(whole.minX + edge, whole.maxX - edge))
        }
        // two equal halves share their flat coordinates, so keep to the one at the back
        let two = id == .panel || wall.quantity[.outer] == 2
        let nu = 13, nv = 11
        var hang: [(tri: SIMD3<Int32>, w: SIMD3<Float>)] = [], uv: [V2] = [], at = V3(0, 0, 0)
        for j in 0..<nv { for i in 0..<nu {
            let local = V2(size.minX + size.w * Double(i) / Double(nu - 1), size.minY + size.h * Double(j) / Double(nv - 1))
            let q = V2(middle - size.w / 2 + local.x - size.minX, whole.minY + below + local.y - size.minY)
            var best = -Double.infinity, tri = SIMD3<Int32>(0, 0, 0), w = SIMD3<Float>(1, 0, 0)
            for t in stride(from: 0, to: p.indices.count, by: 3) {
                let ia = p.indices[t], ib = p.indices[t + 1], ic = p.indices[t + 2]
                if two && p.positions[Int(ia)].z + p.positions[Int(ib)].z + p.positions[Int(ic)].z > 0 { continue }
                let A = p.uv[Int(ia)], ab: V2 = p.uv[Int(ib)] - A, ac: V2 = p.uv[Int(ic)] - A, d: V2 = q - A
                let det: Double = ab.x * ac.y - ab.y * ac.x
                if abs(det) < 1e-6 { continue }
                let v: Double = (d.x * ac.y - d.y * ac.x) / det
                let u: Double = (ab.x * d.y - ab.y * d.x) / det
                let least: Double = min(v, u, 1 - v - u)
                if least > best { best = least; tri = SIMD3<Int32>(ia, ib, ic); w = SIMD3<Float>(Float(1 - v - u), Float(v), Float(u)) }
                if least >= 0 { break }
            }
            guard best > -0.5 else { return nil }
            hang.append((tri, w)); uv.append(local)
            at = at + p.positions[Int(tri.x)]
        } }
        var index: [Int32] = [], shade: [SIMD4<Float>] = []
        for j in 0..<nv { for i in 0..<nu {
            let rim = i == 0 || i == nu - 1 || j == nv - 1, v: Float = rim ? 0.74 : 1
            shade.append(SIMD4<Float>(v, v, v, 1))
            if i + 1 < nu, j + 1 < nv { let a = Int32(j * nu + i), n = Int32(nu); index += [a, a + 1, a + n, a + 1, a + n + 1, a + n] }
        } }
        // stitched down along the sides and the bottom, hemmed at the top
        var sewn = piece
        sewn.tags = piece.tags.map { $0 == .top ? .top : .zip }
        let flat = MeshPart(material: .cloth(.pocket, .lining), positions: [], normals: [], uv: uv, flat: [], indices: index)
        let part = Part(key: "pocket", material: .cloth(.pocket, .lining), pos: [], nrm: [], flat: [], uv: uv.map { SIMD2(Float($0.x), Float($0.y)) }, shade: shade, index: index, stitches: sew(flat, sewn))
        return Pocket(host: parts[host].key, part: part, across: nu, hang: hang, side: Float(atan2(at.x, at.z)))
    }

    /// Topstitching along the edges where the steps ask for it.
    static func sew(_ p: MeshPart, _ piece: CutPiece) -> [Stitch] {
        let s = piece.stitch, n = s.count, pitch = 3.8, long = 2.5
        var out: [Stitch] = [], run = 0.0
        for j in 0..<n {
            let t = piece.tags[j]
            guard t == .top || t == .zip || (t == .curve && (piece.id == .flap || piece.id == .back)) else { continue }
            let deep: Double = piece.allow[j] >= 30 ? piece.allow[j] - 10 : 3
            let e: V2 = s[(j + 1) % n] - s[j], len: Double = e.length, d: V2 = e.unit
            if len < 0.5 { continue }
            let a: V2 = s[j] + V2(-d.y, d.x) * deep
            let low = Box2([a, a + d * len])
            for i in stride(from: 0, to: p.indices.count, by: 3) {
                let ia = p.indices[i], ib = p.indices[i + 1], ic = p.indices[i + 2]
                let A = p.uv[Int(ia)], B = p.uv[Int(ib)], C = p.uv[Int(ic)]
                if max(A.x, B.x, C.x) < low.minX || min(A.x, B.x, C.x) > low.maxX || max(A.y, B.y, C.y) < low.minY || min(A.y, B.y, C.y) > low.maxY { continue }
                let ab: V2 = B - A, ac: V2 = C - A
                let det: Double = ab.x * ac.y - ab.y * ac.x
                if abs(det) < 1e-6 { continue }
                func weights(_ q: V2) -> SIMD3<Float> {
                    let w: V2 = q - A
                    let v: Double = (w.x * ac.y - w.y * ac.x) / det
                    let u: Double = (ab.x * w.y - ab.y * w.x) / det
                    return SIMD3<Float>(Float(1 - v - u), Float(v), Float(u))
                }
                let along = [A, B, C].map { (q: V2) -> Double in (q.x - a.x) * d.x + (q.y - a.y) * d.y }
                let from: Double = max(0, along.min()!), to: Double = min(len, along.max()!)
                if from > to { continue }
                var k: Double = ((from + run) / pitch).rounded(.up)
                while k * pitch - run <= to {
                    let mid: Double = k * pitch - run
                    let w = weights(a + d * mid)
                    if w.min() >= -1e-5 { out.append(Stitch(tri: SIMD3<Int32>(ia, ib, ic), a: weights(a + d * (mid - long / 2)), b: weights(a + d * (mid + long / 2)))) }
                    k += 1
                }
            }
            run += len
        }
        return out
    }
}

/// Sews on its own queue and always skips to the newest request.
final class Sewer {
    private let queue = DispatchQueue(label: "sewer", qos: .userInteractive)
    private let lock = NSLock()
    private var waiting: (BagSpec, Bool, (StageFrame) -> Void)?
    private var busy = false

    func sew(_ s: BagSpec, quick: Bool, _ done: @escaping (StageFrame) -> Void) {
        lock.lock(); defer { lock.unlock() }
        waiting = (s, quick, done)
        if !busy { busy = true; queue.async { self.run() } }
    }
    private func run() {
        while true {
            lock.lock()
            guard let (s, q, d) = waiting else { busy = false; lock.unlock(); return }
            waiting = nil
            lock.unlock()
            d(StageFrame.make(s, quick: q))
        }
    }
}

/// The photo studio: bag, light, camera, measuring tapes. Units are millimetres / 100.
final class BagStage: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let camera = SCNNode()
    weak var view: SCNView?

    private let lock = NSLock()
    private let sewer = Sewer()
    private let turn = SCNNode(), bag = SCNNode(), trims = SCNNode(), ground = SCNNode(), tapes = SCNNode()
    private var nodes: [String: SCNNode] = [:], materials: [String: SCNMaterial] = [:]
    private var target: StageFrame?
    private var pos: [String: [SIMD3<Float>]] = [:], nrm: [String: [SIMD3<Float>]] = [:]
    private var dirty = true, last: TimeInterval = 0, quietSince: TimeInterval = 0

    private var outer = FabricChoice(.plain, 0), lining = FabricChoice(.plain, 0), lined = true, webbing = false
    private var open: Float = 0, openSpeed: Float = 0, openGoal: Float = 0
    private var yaw: Float = -1.5, pitch: Float = 0.16, yawSpeed: Float = 0, pitchSpeed: Float = 0
    private var yawGoal: Float? = -0.5, holding = false
    private var zoom: Float = 1
    private var insideGoal: Float = 0, inside: Float = 0, pocketShown: Float = 0, pitchGoal: Float?
    private var frameSize = SIMD3<Float>(3, 4, 1), frameMid: Float = 2, framed = false
    private var measured: DimField?, tapeAlpha: [DimField: Float] = [:]
    private var inch = false
    var margin: Float = 1.2
    /// Moves the bag down, away from the title.
    var drop: Float = 0.02
    /// Extra room above and below, for the title and the volume.
    var air: Float = 1.25
    private static let k: Float = 0.01

    override init() {
        super.init()
        scene.rootNode.addChildNode(turn)
        turn.addChildNode(bag); turn.addChildNode(trims); turn.addChildNode(tapes); scene.rootNode.addChildNode(ground)
        let c = SCNCamera()
        c.fieldOfView = 24; c.projectionDirection = .vertical; c.zNear = 0.5; c.zFar = 200
        camera.camera = c
        scene.rootNode.addChildNode(camera)
        light()
    }

    private func light() {
        scene.lightingEnvironment.contents = Looks.studio
        scene.lightingEnvironment.intensity = 1.2
        let key = SCNNode(), l = SCNLight()
        l.type = .directional; l.intensity = 570; l.castsShadow = true; l.shadowMode = .forward
        l.shadowSampleCount = 16; l.shadowRadius = 9; l.shadowMapSize = CGSize(width: 2048, height: 2048)
        l.shadowColor = UIColor(white: 0, alpha: 0.42); l.shadowBias = 4
        l.automaticallyAdjustsShadowProjection = true
        key.light = l
        key.eulerAngles = SCNVector3(-0.95, -0.55, 0)
        key.position = SCNVector3(-6, 12, 9)
        scene.rootNode.addChildNode(key)

        let p = SCNPlane(width: 1, height: 1), m = SCNMaterial()
        m.lightingModel = .constant; m.diffuse.contents = Looks.blob; m.writesToDepthBuffer = false; m.isDoubleSided = true
        p.materials = [m]
        ground.geometry = p
        ground.eulerAngles.x = -.pi / 2
        ground.castsShadow = false
        ground.renderingOrder = -10
    }

    // MARK: What to show

    func show(_ d: Design, quick: Bool = false, inch: Bool = false) {
        lock.lock()
        let restyle = d.outer != outer || d.lining != lining || d.spec.lined != lined || d.spec.webbing != webbing || materials.isEmpty
        outer = d.outer; lining = d.lining; lined = d.spec.lined; webbing = d.spec.webbing; self.inch = inch
        if restyle { style() }
        lock.unlock()
        sewer.sew(d.spec, quick: quick) { [weak self] f in self?.take(f) }
        wake()
    }

    /// Builds everything at once, for pictures.
    func showNow(_ d: Design) {
        outer = d.outer; lining = d.lining; lined = d.spec.lined; webbing = d.spec.webbing
        take(StageFrame.make(d.spec))
        style()
    }

    func measure(_ f: DimField?) { lock.lock(); measured = f; lock.unlock(); wake() }
    func unfold(_ on: Bool) { lock.lock(); openGoal = on ? 1 : 0; lock.unlock(); wake() }
    /// The side towards the viewer turns to glass, and the camera looks down into the bag.
    func lookInside(_ on: Bool) {
        lock.lock()
        insideGoal = on ? 1 : 0
        let round: Float = 2 * .pi
        let home: Float = on ? Float.pi - (target?.pocket?.side ?? Float.pi) - 0.3 : -0.5
        yawGoal = home + ((yaw - home) / round).rounded() * round
        yawSpeed = 0; pitchSpeed = 0
        pitchGoal = on ? 0.5 : 0.16
        lock.unlock(); wake()
    }
    func look(yaw y: Float, pitch p: Float, at once: Bool) {
        lock.lock(); yawGoal = y; pitch = p; if once { yaw = y; yawGoal = nil }
        lock.unlock(); wake()
    }

    private func take(_ f: StageFrame) {
        lock.lock()
        target = f
        // same mesh layout: glide to it. A new layout is so close to the old one that it can simply replace it.
        for p in f.parts where pos[p.key]?.count != p.pos.count { pos[p.key] = p.pos; nrm[p.key] = p.nrm }
        if !framed { (frameSize, frameMid) = extent(f); framed = true }
        let keep = Set(f.parts.map(\.key) + (f.pocket == nil ? [] : ["pocket"]))
        if f.pocket == nil { pocketShown = 0 }
        for (k, n) in nodes where !keep.contains(Self.part(k)) { n.removeFromParentNode(); nodes[k] = nil }
        dirty = true
        lock.unlock()
        wake()
    }

    private static func part(_ key: String) -> String { key.components(separatedBy: "/")[0] }

    private func extent(_ f: StageFrame) -> (SIMD3<Float>, Float) {
        let s = (f.high - f.low) * Self.k
        return (s, (f.high.y + f.low.y) / 2 * Self.k)
    }

    // MARK: Touch

    func grab() { lock.lock(); holding = true; yawGoal = nil; pitchGoal = nil; yawSpeed = 0; pitchSpeed = 0; lock.unlock(); wake() }
    func drag(_ dx: Float, _ dy: Float) {
        lock.lock()
        yaw += dx * 0.0085
        let p = pitch + dy * 0.006
        pitch = p > 1.2 ? 1.2 + (p - 1.2) * 0.3 : (p < -0.12 ? -0.12 + (p + 0.12) * 0.3 : p)
        lock.unlock(); wake()
    }
    func release(_ vx: Float, _ vy: Float) { lock.lock(); holding = false; yawSpeed = vx * 0.0085; pitchSpeed = vy * 0.003; lock.unlock(); wake() }
    func pinch(_ s: Float) { lock.lock(); zoom = min(2.4, max(0.75, zoom * s)); lock.unlock(); wake() }
    func reset() { lock.lock(); zoom = 1; yawGoal = (yaw / (2 * .pi)).rounded() * 2 * .pi - 0.5; pitchSpeed = 0; pitchGoal = insideGoal > 0 ? 0.5 : 0.16; lock.unlock(); wake() }

    func wake() {
        lock.lock(); quietSince = 0; lock.unlock()
        DispatchQueue.main.async { if let v = self.view, !v.rendersContinuously { v.rendersContinuously = true; v.setNeedsDisplay() } }
    }

    // MARK: Every frame

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt = Float(last == 0 ? 1.0 / 60 : min(time - last, 1.0 / 20))
        last = time
        let vp = renderer.currentViewport
        let moving = step(dt, aspect: vp.height > 0 ? Float(vp.width / vp.height) : 1)
        lock.lock()
        if moving { quietSince = 0 } else if quietSince == 0 { quietSince = time }
        let rest = quietSince > 0 && time - quietSince > 0.8
        lock.unlock()
        if rest { DispatchQueue.main.async { self.view?.rendersContinuously = false } }
    }

    /// Moves everything one frame on; false once it has come to rest.
    @discardableResult
    func step(_ dt: Float, aspect: Float) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let f = target else { return true }
        var moving = holding
        // unfolding: a critically damped spring
        let w: Float = 7.5, acc: Float = (openGoal - open) * w * w - 2 * w * openSpeed
        openSpeed += acc * dt; open += openSpeed * dt
        if abs(openGoal - open) > 0.0005 || abs(openSpeed) > 0.001 { moving = true; dirty = true } else if open != openGoal { open = openGoal; openSpeed = 0; dirty = true }

        // cloth glides to its newest shape
        let ease = 1 - exp(-dt * 20)
        var far: Float = 0
        for p in f.parts {
            guard var a = pos[p.key], var b = nrm[p.key], a.count == p.pos.count else { continue }
            for i in a.indices {
                let d = p.pos[i] - a[i]
                far = max(far, abs(d.x) + abs(d.y) + abs(d.z))
                a[i] += d * ease; b[i] += (p.nrm[i] - b[i]) * ease
            }
            pos[p.key] = a; nrm[p.key] = b
        }
        if far > 0.05 { moving = true; dirty = true }
        if dirty { rebuild(f); dirty = false }

        // turning
        if !holding {
            if let g = yawGoal { let d = g - yaw; yaw += d * (1 - exp(-dt * 3.6)); if abs(d) > 0.002 { moving = true } else { yawGoal = nil } }
            if abs(yawSpeed) > 0.01 || abs(pitchSpeed) > 0.01 { yaw += yawSpeed * dt; pitch += pitchSpeed * dt; yawSpeed *= exp(-dt * 2.6); pitchSpeed *= exp(-dt * 5); moving = true }
            if let g = pitchGoal { let d: Float = g - pitch; pitch += d * (1 - exp(-dt * 4.2)); if abs(d) > 0.002 { moving = true } else { pitchGoal = nil } }
            let lim = min(1.2, max(-0.12, pitch))
            if abs(lim - pitch) > 0.0005 { pitch += (lim - pitch) * (1 - exp(-dt * 12)); moving = true }
        }
        let flat = smooth(open)
        let front = (yaw / (2 * .pi)).rounded() * 2 * .pi
        turn.eulerAngles.y = yaw + (front - yaw) * flat
        let tilt = pitch * (1 - flat)

        // camera distance follows the bag
        let (s, mid) = extent(f)
        let slow = 1 - exp(-dt * 6)
        let gapX: Float = abs(s.x - frameSize.x), gapY: Float = abs(s.y - frameSize.y), gapM: Float = abs(mid - frameMid)
        if max(gapX, gapY, gapM) > 0.002 { moving = true }
        frameSize += (s - frameSize) * slow; frameMid += (mid - frameMid) * slow
        let fov = Float(24) * .pi / 180 / 2
        let half: Float = 2 * tan(fov), shape: Float = max(aspect, 0.2)
        func distance(_ w: Float, _ h: Float) -> Float { let tall: Float = h / half * air, wide: Float = w / half / shape; return max(tall, wide) * margin }
        let seenW: Float = frameSize.x * 0.94 + frameSize.z * 0.5, seenH: Float = frameSize.y + frameSize.z * 0.25
        let round: Float = distance(seenW, seenH) + frameSize.z / 2
        let table = distance(f.flatSize.x * Self.k, f.flatSize.y * Self.k)
        let far2: Float = (round + (table - round) * flat) / zoom
        let deskMid: Float = f.flatCentre * Self.k, mid2: Float = frameMid + (deskMid - frameMid) * flat
        camera.position = SCNVector3(0, mid2 + sin(tilt) * far2 + drop * half * far2, cos(tilt) * far2)
        camera.eulerAngles = SCNVector3(-tilt, 0, 0)

        let g = f.solid * Self.k
        let around = max(g.x, g.z)
        let gx: Float = (g.x + around) * 0.74, gz: Float = (g.z + around) * 0.74
        ground.scale = SCNVector3(gx, gz, 1)
        ground.position.y = -0.015
        ground.opacity = CGFloat(max(0, 1 - flat * 3))
        trims.opacity = CGFloat(max(0, 1 - flat * 6))

        // glass: only the outside facing the viewer fades, the inside of the far walls stays
        let gapI: Float = insideGoal - inside
        if abs(gapI) > 0.003 { moving = true; inside += gapI * (1 - exp(-dt * 7)) } else { inside = insideGoal }
        let glass: Float = inside * max(0, 1 - flat * 4)
        for p in f.parts {
            guard case .cloth(_, .outer) = p.material else { continue }
            nodes[p.key]?.opacity = CGFloat(1 - glass * 0.9)
            nodes[p.key + "/sew"]?.opacity = CGFloat(1 - glass)
            for k in [p.key, p.key + "/in"] { nodes[k]?.castsShadow = glass < 0.4 }
        }
        snap.opacity = CGFloat(1 - glass)
        if f.pocket != nil {
            let gapP: Float = 1 - pocketShown
            if gapP > 0.003 { moving = true; pocketShown += gapP * (1 - exp(-dt * 6)) } else { pocketShown = 1 }
            for k in ["pocket", "pocket/sew"] { nodes[k]?.opacity = CGFloat(pocketShown * max(0, 1 - flat * 6)) }
        }

        // tapes fade in and out
        for n in tapes.childNodes {
            guard let id = n.name.flatMap(DimField.init) else { continue }
            let want: Float = measured == id ? 1 - min(1, flat * 5) : 0, now: Float = tapeAlpha[id] ?? 0, pull: Float = 1 - exp(-dt * 11), next: Float = now + (want - now) * pull
            if abs(want - now) > 0.004 { moving = true }
            tapeAlpha[id] = next
            n.opacity = CGFloat(next); n.isHidden = next < 0.01
        }
        return moving
    }

    private func smooth(_ x: Float) -> Float { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }

    // MARK: Geometry

    private func rebuild(_ f: StageFrame) {
        let k = Self.k
        for p in f.parts {
            guard let a = pos[p.key], let b = nrm[p.key], a.count == p.pos.count else { continue }
            var v = a, n = b
            if open > 0.0005 {
                // pieces peel off from the top down, swinging out on the way
                let h: Float = max(f.solid.y, 1), front = SIMD3<Float>(0, 0, 1)
                for i in v.indices {
                    let lag: Float = min(1, max(0, 1 - a[i].y / h)) * 0.35
                    let t: Float = smooth(open * 1.35 - lag)
                    let way: SIMD3<Float> = p.flat[i] - a[i], turn: SIMD3<Float> = front - b[i]
                    v[i] = a[i] + way * t
                    let swing: Float = sin(t * Float.pi) * h * 0.35
                    v[i].z += swing
                    n[i] = b[i] + turn * t
                }
            }
            if let q = f.pocket, q.host == p.key { hangPocket(q, v, n) }
            let geo = geometry(v.map { (q: SIMD3<Float>) -> SIMD3<Float> in q * k }, n, p)
            put(p.key, geo)
            if !p.stitches.isEmpty { put(p.key + "/sew", threads(p.stitches, v, n)) }
            if case .cloth(_, .outer) = p.material {
                var inside = v
                for i in inside.indices { let back: SIMD3<Float> = n[i] * 1.6; inside[i] = (v[i] - back) * k }
                put(p.key + "/in", geometry(inside, n.map { (q: SIMD3<Float>) -> SIMD3<Float> in -q }, p, inside: true))
            }
        }
        trim(f); layTapes(f)
    }

    private func hangPocket(_ q: StageFrame.Pocket, _ v: [SIMD3<Float>], _ n: [SIMD3<Float>]) {
        let nu = q.across, nv = q.hang.count / nu
        var a: [SIMD3<Float>] = [], out: [SIMD3<Float>] = []
        for (i, h) in q.hang.enumerated() {
            let x = Int(h.tri.x), y = Int(h.tri.y), z = Int(h.tri.z)
            let px: SIMD3<Float> = v[x] * h.w.x, py: SIMD3<Float> = v[y] * h.w.y, pz: SIMD3<Float> = v[z] * h.w.z
            let ox: SIMD3<Float> = n[x] * h.w.x, oy: SIMD3<Float> = n[y] * h.w.y, oz: SIMD3<Float> = n[z] * h.w.z
            let up: SIMD3<Float> = simd_normalize(ox + oy + oz) * -1
            // sewn flat at the sides and the bottom, standing open a little at the top
            let s: Float = Float(i % nu) / Float(nu - 1), t: Float = Float(i / nu) / Float(nv - 1)
            let belly: Float = sin(s * Float.pi) * (1 - t * t) * 6
            a.append(px + py + pz + up * (3 + belly)); out.append(up)
        }
        var nrm = out
        for j in 0..<nv { for i in 0..<nu {
            let k = j * nu + i
            let du: SIMD3<Float> = a[j * nu + min(i + 1, nu - 1)] - a[j * nu + max(i - 1, 0)]
            let dv: SIMD3<Float> = a[min(j + 1, nv - 1) * nu + i] - a[max(j - 1, 0) * nu + i]
            let c: SIMD3<Float> = simd_cross(du, dv)
            if simd_length(c) > 1e-6 { nrm[k] = simd_normalize(c) * (simd_dot(c, out[k]) < 0 ? -1 : 1) }
        } }
        let k = Self.k
        put("pocket", geometry(a.map { (r: SIMD3<Float>) -> SIMD3<Float> in r * k }, nrm, q.part))
        put("pocket/sew", threads(q.part.stitches, a, nrm))
    }

    private func put(_ key: String, _ g: SCNGeometry) {
        g.materials = [materials[key] ?? SCNMaterial()]
        if let n = nodes[key] { n.geometry = g } else { let n = SCNNode(geometry: g); nodes[key] = n; bag.addChildNode(n); if materials[key] == nil { style() } }
    }

    private func threads(_ list: [StageFrame.Stitch], _ v: [SIMD3<Float>], _ n: [SIMD3<Float>]) -> SCNGeometry {
        var p: [SCNVector3] = [], q: [SCNVector3] = [], idx: [Int32] = []
        p.reserveCapacity(list.count * 4); q.reserveCapacity(list.count * 4)
        for s in list {
            let i = Int(s.tri.x), j = Int(s.tri.y), l = Int(s.tri.z)
            func at(_ w: SIMD3<Float>, _ x: [SIMD3<Float>]) -> SIMD3<Float> { let a: SIMD3<Float> = x[i] * w.x, b: SIMD3<Float> = x[j] * w.y, c: SIMD3<Float> = x[l] * w.z; return a + b + c }
            let up: SIMD3<Float> = simd_normalize(at(SIMD3<Float>(repeating: 1.0 / 3), n))
            let lift: SIMD3<Float> = up * 0.7
            let a: SIMD3<Float> = at(s.a, v) + lift, b: SIMD3<Float> = at(s.b, v) + lift
            let side: SIMD3<Float> = simd_normalize(simd_cross(up, b - a)) * 0.55
            let base = Int32(p.count)
            for c in [a - side, b - side, b + side, a + side] { p.append(SCNVector3(c.x * Self.k, c.y * Self.k, c.z * Self.k)); q.append(SCNVector3(up.x, up.y, up.z)) }
            idx += [base, base + 1, base + 2, base, base + 2, base + 3]
        }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: p), SCNGeometrySource(normals: q)], elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
    }

    private func geometry(_ v: [SIMD3<Float>], _ n: [SIMD3<Float>], _ p: StageFrame.Part, inside: Bool = false) -> SCNGeometry {
        func source<T>(_ a: [T], _ s: SCNGeometrySource.Semantic, _ c: Int) -> SCNGeometrySource {
            SCNGeometrySource(data: a.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: s, vectorCount: a.count, usesFloatComponents: true, componentsPerVector: c, bytesPerComponent: 4, dataOffset: 0, dataStride: MemoryLayout<T>.stride)
        }
        var idx = p.index
        if inside { for i in stride(from: 0, to: idx.count, by: 3) { idx.swapAt(i + 1, i + 2) } }
        let e = SCNGeometryElement(data: idx.withUnsafeBufferPointer { Data(buffer: $0) }, primitiveType: .triangles, primitiveCount: idx.count / 3, bytesPerIndex: 4)
        return SCNGeometry(sources: [source(v, .vertex, 3), source(n, .normal, 3), source(p.uv, .texcoord, 2), source(p.shade, .color, 4)], elements: [e])
    }

    private func style() {
        var keys = Set(target?.parts.map(\.key) ?? [])
        if target?.pocket != nil {
            keys.insert("pocket")
            cloth("pocket", lining); material("pocket").isDoubleSided = true
            let m = material("pocket/sew"), light = lining.base.r * 0.3 + lining.base.g * 0.59 + lining.base.b * 0.11 > 0.7
            m.diffuse.contents = (light ? Ink.mix(lining.base, Ink(0x7A6A50), 0.55) : Ink.mix(lining.base, Ink(0xFFFFFF), 0.72)).ui
            m.roughness.contents = 0.7; m.isDoubleSided = true
        }
        for p in target?.parts ?? [] {
            switch p.material {
            case .cloth(_, let c):
                cloth(p.key, c == .lining ? lining : outer)
                if !p.stitches.isEmpty {
                    let m = material(p.key + "/sew"), light = outer.base.r * 0.3 + outer.base.g * 0.59 + outer.base.b * 0.11 > 0.7
                    m.diffuse.contents = (light ? Ink.mix(outer.base, Ink(0x7A6A50), 0.55) : Ink.mix(outer.base, Ink(0xFFFFFF), 0.72)).ui
                    m.roughness.contents = 0.7; m.isDoubleSided = true
                }
                if c == .outer { cloth(p.key + "/in", lined ? lining : outer, wrong: !lined) }
            case .zip: plain(p.key, Looks.zip(Ink.mix(outer.base, Ink(0x1E1C1A), 0.35)), mm: CGSize(width: 10, height: 10), rough: 0.75, shiftY: 0.5)
            case .strap:
                if webbing { plain(p.key, Looks.webbing, mm: CGSize(width: 8, height: 8), rough: 0.9) } else { cloth(p.key, outer) }
            case .cord: plain(p.key, Looks.cord, mm: CGSize(width: 10, height: 12), rough: 0.9)
            }
        }
        materials = materials.filter { k, _ in keys.contains(Self.part(k)) }
        for (k, n) in nodes { if let m = materials[k] { n.geometry?.materials = [m] } }
    }

    private func material(_ key: String) -> SCNMaterial {
        if let m = materials[key] { return m }
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.metalness.contents = 0.0
        materials[key] = m
        return m
    }

    private func cloth(_ key: String, _ f: FabricChoice, wrong: Bool = false) {
        let m = material(key), t = FabricArt.tile(f)
        Looks.cover(m.diffuse, t.image, t.mm, mirrored: t.mirrored)
        m.diffuse.intensity = wrong ? 0.82 : 1
        Looks.cover(m.normal, Looks.threads, CGSize(width: 9, height: 9))
        m.normal.intensity = 0.55
        m.roughness.contents = 0.92
    }

    private func plain(_ key: String, _ img: UIImage, mm: CGSize, rough: Double, shiftY: Float = 0) {
        let m = material(key)
        Looks.cover(m.diffuse, img, mm, y: shiftY)
        m.roughness.contents = rough
        m.isDoubleSided = true
    }

    // MARK: Hardware

    private lazy var puller: SCNNode = {
        let n = SCNNode(), slide = SCNNode(geometry: SCNBox(width: 0.10, height: 0.03, length: 0.09, chamferRadius: 0.015)), tag = SCNNode(geometry: SCNBox(width: 0.20, height: 0.014, length: 0.055, chamferRadius: 0.007))
        tag.position = SCNVector3(-0.13, 0.02, 0)
        for c in [slide, tag] { c.geometry?.materials = [Looks.brass]; n.addChildNode(c) }
        return n
    }()
    private lazy var snap: SCNNode = {
        let g = SCNCylinder(radius: 0.075, height: 0.025); g.materials = [Looks.brass]
        return SCNNode(geometry: g)
    }()

    private func trim(_ f: StageFrame) {
        let k = Self.k
        func stand(_ n: SCNNode, _ at: SIMD3<Float>, _ up: SIMD3<Float>, _ along: SIMD3<Float>) {
            let y = simd_normalize(up), z = simd_normalize(simd_cross(along, y)), x = simd_cross(y, z)
            let place: SIMD3<Float> = at * k + y * 0.02
            n.simdTransform = simd_float4x4(SIMD4<Float>(x, 0), SIMD4<Float>(y, 0), SIMD4<Float>(z, 0), SIMD4<Float>(place, 1))
            if n.parent == nil { trims.addChildNode(n) }
        }
        if let p = f.pull { stand(puller, p.0, p.2, p.1) } else { puller.removeFromParentNode() }
        if let b = f.button { stand(snap, b.0, b.1, SIMD3(1, 0, 0)) } else { snap.removeFromParentNode() }
        let old = trims.childNodes.filter { $0.name == "knot" }
        for (i, q) in f.knots.enumerated() {
            let n = i < old.count ? old[i] : {
                let g = SCNSphere(radius: 0.065); g.segmentCount = 20
                let m = SCNMaterial(); m.lightingModel = .physicallyBased; m.diffuse.contents = UIColor(red: 0.93, green: 0.91, blue: 0.86, alpha: 1); m.roughness.contents = 0.9; g.materials = [m]
                let n = SCNNode(geometry: g); n.name = "knot"; trims.addChildNode(n); return n
            }()
            n.simdPosition = q * k
        }
        for n in old.dropFirst(f.knots.count) { n.removeFromParentNode() }
    }

    /// Real tapes laid along the bag, printed in true centimetres or inches.
    private func layTapes(_ f: StageFrame) {
        let s = f.solid, k = Self.k, wide: Float = 22, slope: Float = 0.7071
        guard f.spec.pattern != .sleeve else { tapes.childNodes.forEach { $0.removeFromParentNode() }; return }
        func strip(_ id: DimField, _ a: SIMD3<Float>, _ along: SIMD3<Float>, _ across: SIMD3<Float>, _ up: SIMD3<Float>, _ len: Float) {
            let run: SIMD3<Float> = along * len, side: SIMD3<Float> = across * wide
            let b: SIMD3<Float> = a + run, c: SIMD3<Float> = b + side, d: SIMD3<Float> = a + side
            let corners: [SIMD3<Float>] = [a, b, c, d]
            let p: [SCNVector3] = corners.map { (q: SIMD3<Float>) -> SCNVector3 in SCNVector3(q.x * k, q.y * k, q.z * k) }
            let u = CGFloat(len / 1000), t: [CGPoint] = [CGPoint(x: 0, y: 1), CGPoint(x: u, y: 1), CGPoint(x: u, y: 0), CGPoint(x: 0, y: 0)]
            let g = SCNGeometry(sources: [SCNGeometrySource(vertices: p), SCNGeometrySource(normals: Array(repeating: SCNVector3(up.x, up.y, up.z), count: 4)), SCNGeometrySource(textureCoordinates: t)],
                                elements: [SCNGeometryElement(indices: [0, 1, 2, 0, 2, 3] as [Int32], primitiveType: .triangles)])
            g.materials = [inch ? Looks.tapeInch : Looks.tapeCm]
            let n = tapes.childNodes.first { $0.name == id.rawValue } ?? { let n = SCNNode(); n.name = id.rawValue; n.opacity = 0; n.castsShadow = false; tapes.addChildNode(n); return n }()
            n.geometry = g
        }
        let base = f.spec.pattern == .cosmetic ? Float(f.spec.w) : s.x, z = s.z / 2 + 18, x = base / 2
        strip(.w, SIMD3(-x, 0.6, z + wide * slope), SIMD3(1, 0, 0), SIMD3(0, slope, -slope), SIMD3(0, slope, slope), base)
        let left: Float = -s.x / 2 - 14, deep: Float = f.spec.pattern == .bucket ? 0 : s.z * 0.3
        strip(.h, SIMD3(left, 0, deep), SIMD3(0, 1, 0), SIMD3(-1, 0, 0), SIMD3(0, 0, 1), s.y)
        if Catalog.info(f.spec.pattern).dims.contains(where: { $0.field == .d }) {
            strip(.d, SIMD3(x + 16 + wide * slope, 0.6, s.z / 2), SIMD3(0, 0, -1), SIMD3(-slope, slope, 0), SIMD3(slope, slope, 0), s.z)
        }
    }
}

/// Textures drawn once.
enum Looks {
    /// Lays a picture over a surface whose texture coordinates are millimetres, at true scale.
    static func cover(_ p: SCNMaterialProperty, _ img: UIImage, _ mm: CGSize, mirrored: Bool = false, y: Float = 0) {
        p.contents = img
        p.wrapS = mirrored ? .mirror : .repeat; p.wrapT = p.wrapS
        p.mipFilter = .linear; p.maxAnisotropy = 8
        var t = SCNMatrix4MakeScale(Float(1 / mm.width), Float(1 / mm.height), 1)
        t.m42 = y
        p.contentsTransform = t
    }

    private static func solid(_ c: Ink, metal: Double, rough: Double) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased; m.metalness.contents = metal; m.roughness.contents = rough; m.diffuse.contents = c.ui
        return m
    }
    static let brass = solid(Ink(0xDEBF80), metal: 1, rough: 0.28), steel = solid(Ink(0xD9DADC), metal: 1, rough: 0.22)
    static let lacquer = solid(Ink(0x1E1C1A), metal: 0, rough: 0.35), enamel = solid(Ink(0xF4EFE4), metal: 0, rough: 0.3)

    private static func image(_ w: CGFloat, _ h: CGFloat, opaque: Bool = true, _ d: (CGContext) -> Void) -> UIImage {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = opaque
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: f).image { d($0.cgContext) }
    }
    private static func gradient(_ c: CGContext, _ stops: [(CGFloat, UIColor)], _ a: CGPoint, _ b: CGPoint) {
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: stops.map { $0.1.cgColor } as CFArray, locations: stops.map(\.0))!
        c.drawLinearGradient(g, start: a, end: b, options: [])
    }

    /// Light tent: bright ceiling, a big window on the left, darker floor.
    static let studio: UIImage = image(1024, 512) { c in
        gradient(c, [(0, UIColor(white: 1, alpha: 1)), (0.42, UIColor(white: 0.78, alpha: 1)), (0.55, UIColor(white: 0.55, alpha: 1)), (1, UIColor(white: 0.42, alpha: 1))], .zero, CGPoint(x: 0, y: 512))
        for (x, w, a) in [(CGFloat(120), CGFloat(230), CGFloat(0.95)), (640, 120, 0.7)] {
            c.setShadow(offset: .zero, blur: 40, color: UIColor.white.cgColor)
            c.setFillColor(UIColor(white: 1, alpha: a).cgColor)
            c.fill(CGRect(x: x, y: 90, width: w, height: 190))
        }
    }

    static let blob: UIImage = image(512, 512, opaque: false) { c in
        let steps: [(CGFloat, CGFloat)] = [(0, 0.40), (0.35, 0.33), (0.55, 0.19), (0.75, 0.06), (1, 0)]
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: steps.map { UIColor(red: 0.08, green: 0.07, blue: 0.12, alpha: $0.1).cgColor } as CFArray, locations: steps.map(\.0))!
        c.drawRadialGradient(g, startCenter: CGPoint(x: 256, y: 256), startRadius: 0, endCenter: CGPoint(x: 256, y: 256), endRadius: 256, options: [])
    }

    /// Normal map of a plain weave.
    static let threads: UIImage = {
        let n = 256, cells = 16.0
        var px = [UInt8](repeating: 255, count: n * n * 4)
        func height(_ x: Int, _ y: Int) -> Double {
            let u: Double = Double((x + n) % n) / Double(n) * cells
            let v: Double = Double((y + n) % n) / Double(n) * cells
            let over: Bool = (Int(u) + Int(v)) % 2 == 0
            let fu: Double = u - u.rounded(.down) - 0.5
            let fv: Double = v - v.rounded(.down) - 0.5
            let across: Double = over ? fv : fu, along: Double = over ? fu : fv
            let round: Double = 1 - 4 * across * across
            let arch: Double = 0.75 + 0.25 * cos(along * Double.pi)
            return round * arch
        }
        func byte(_ v: Double) -> UInt8 { UInt8((v * 0.5 + 0.5) * 255) }
        for y in 0..<n { for x in 0..<n {
            let dx: Double = (height(x - 1, y) - height(x + 1, y)) * 0.9
            let dy: Double = (height(x, y - 1) - height(x, y + 1)) * 0.9
            let l: Double = (dx * dx + dy * dy + 1).squareRoot()
            let i: Int = (y * n + x) * 4
            px[i] = byte(dx / l); px[i + 1] = byte(dy / l); px[i + 2] = byte(1 / l)
        } }
        let c = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        return UIImage(cgImage: c.makeImage()!)
    }()

    static func zip(_ tape: Ink) -> UIImage {
        image(256, 256) { c in
            c.setFillColor(tape.ui.cgColor); c.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
            for i in 0..<5 {
                let x = CGFloat(i) * 51.2
                c.setFillColor(Ink(0xC9A864).ui.cgColor)
                c.addPath(UIBezierPath(roundedRect: CGRect(x: x + 3, y: 78, width: 22, height: 58), cornerRadius: 6).cgPath)
                c.addPath(UIBezierPath(roundedRect: CGRect(x: x + 28.6, y: 120, width: 22, height: 58), cornerRadius: 6).cgPath)
                c.fillPath()
            }
            c.setStrokeColor(UIColor(white: 1, alpha: 0.35).cgColor); c.setLineWidth(4); c.setLineDash(phase: 0, lengths: [22, 10])
            for y in [22.0, 234.0] { c.move(to: CGPoint(x: 0, y: y)); c.addLine(to: CGPoint(x: 256, y: y)) }
            c.strokePath()
        }
    }

    /// The whole tape of a zip, 26 mm wide, teeth in the middle.
    static func zipTape(_ tape: Ink) -> UIImage {
        image(512, 512) { c in
            c.setFillColor(tape.ui.cgColor); c.fill(CGRect(x: 0, y: 0, width: 512, height: 512))
            c.setFillColor(UIColor(white: 1, alpha: 0.07).cgColor)
            for y in stride(from: 6.0, to: 512, by: 14) { c.fill(CGRect(x: 0, y: y, width: 512, height: 5)) }
            c.setFillColor(UIColor(white: 0, alpha: 0.22).cgColor); c.fill(CGRect(x: 0, y: 190, width: 512, height: 132))
            c.setFillColor(Ink(0xD8B878).ui.cgColor)
            for i in 0..<13 {
                let x = CGFloat(i) * 512 / 13
                c.addPath(UIBezierPath(roundedRect: CGRect(x: x + 3, y: 204, width: 17, height: 60), cornerRadius: 5).cgPath)
                c.addPath(UIBezierPath(roundedRect: CGRect(x: x + 22.7, y: 248, width: 17, height: 60), cornerRadius: 5).cgPath)
            }
            c.fillPath()
        }
    }

    static let webbing: UIImage = image(128, 128) { c in
        c.setFillColor(Ink(0xE6DCC6).ui.cgColor); c.fill(CGRect(x: 0, y: 0, width: 128, height: 128))
        c.setStrokeColor(UIColor(white: 0, alpha: 0.16).cgColor); c.setLineWidth(3)
        for i in 0..<8 { for j in 0..<8 { let x = CGFloat(i) * 16, y = CGFloat(j) * 16, s: CGFloat = i % 2 == 0 ? 1 : -1; c.move(to: CGPoint(x: x, y: y + 8 - 6 * s)); c.addLine(to: CGPoint(x: x + 16, y: y + 8 + 6 * s)) } }
        c.strokePath()
    }

    static let cord: UIImage = image(128, 128) { c in
        c.setFillColor(Ink(0xF1ECDF).ui.cgColor); c.fill(CGRect(x: 0, y: 0, width: 128, height: 128))
        c.setStrokeColor(UIColor(white: 0, alpha: 0.2).cgColor); c.setLineWidth(5)
        for i in -4..<8 { c.move(to: CGPoint(x: CGFloat(i) * 32, y: 128)); c.addLine(to: CGPoint(x: CGFloat(i) * 32 + 96, y: 0)) }
        c.strokePath()
    }

    private static func tape(_ inch: Bool) -> SCNMaterial {
        let img = image(8192, 180) { c in
            let k: CGFloat = 8.192
            c.setFillColor(Ink(0xEBD3A0).ui.cgColor); c.fill(CGRect(x: 0, y: 0, width: 8192, height: 180))
            c.setFillColor(Ink(0x1E1C1A).ui.cgColor)
            let small: CGFloat = inch ? 25.4 / 8 : 5, per = inch ? 8 : 2
            for i in 0..<Int(1000 / small) { let big = i % per == 0; c.fill(CGRect(x: CGFloat(i) * small * k - 1.5, y: 0, width: 3, height: big ? 60 : 34)) }
            UIGraphicsPushContext(c)
            for i in 1..<(inch ? 40 : 100) {
                let ten = !inch && i % 10 == 0
                let s = NSAttributedString(string: "\(i)", attributes: [.font: UIFont.systemFont(ofSize: inch ? 100 : (ten ? 60 : 52), weight: .bold), .foregroundColor: ten ? Ink(0xB4552D).ui : Ink(0x1E1C1A).ui])
                let w = s.size()
                s.draw(at: CGPoint(x: CGFloat(i) * (inch ? 25.4 : 10) * k - w.width / 2, y: 180 - w.height))
            }
            UIGraphicsPopContext()
        }
        let m = SCNMaterial()
        m.lightingModel = .constant; m.diffuse.contents = img; m.diffuse.mipFilter = .linear; m.diffuse.maxAnisotropy = 8; m.isDoubleSided = true
        return m
    }
    static let tapeCm = tape(false), tapeInch = tape(true)
}

/// The live bag, turned with a finger.
struct BagView: UIViewRepresentable {
    var stage: BagStage
    var touch = true

    func makeCoordinator() -> Hands { Hands(stage) }
    func makeUIView(context: Context) -> SCNView {
        let v = SCNView(frame: .zero, options: nil)
        v.scene = stage.scene; v.pointOfView = stage.camera; v.delegate = stage
        v.backgroundColor = .clear; v.isOpaque = false
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 120
        v.isUserInteractionEnabled = touch
        v.rendersContinuously = true
        v.isPlaying = true
        stage.view = v
        if touch {
            let h = context.coordinator
            let pan = UIPanGestureRecognizer(target: h, action: #selector(Hands.pan)); pan.maximumNumberOfTouches = 1
            let pinch = UIPinchGestureRecognizer(target: h, action: #selector(Hands.pinch))
            let twice = UITapGestureRecognizer(target: h, action: #selector(Hands.twice)); twice.numberOfTapsRequired = 2
            [pan, pinch, twice].forEach(v.addGestureRecognizer)
        }
        return v
    }
    func updateUIView(_ v: SCNView, context: Context) {}

    final class Hands: NSObject {
        let stage: BagStage
        init(_ s: BagStage) { stage = s }
        @objc func pan(_ g: UIPanGestureRecognizer) {
            switch g.state {
            case .began: stage.grab()
            case .changed: let t = g.translation(in: g.view); g.setTranslation(.zero, in: g.view); stage.drag(Float(t.x), Float(t.y))
            default: let v = g.velocity(in: g.view); stage.release(Float(v.x), Float(v.y))
            }
        }
        @objc func pinch(_ g: UIPinchGestureRecognizer) { stage.pinch(Float(g.scale)); g.scale = 1 }
        @objc func twice() { stage.reset() }
    }
}

/// Still pictures of bags, kept on disk.
@MainActor @Observable final class Gallery {
    private(set) var images: [String: UIImage] = [:]
    @ObservationIgnored private var asked: Set<String> = []
    nonisolated static let queue = DispatchQueue(label: "gallery", qos: .userInitiated)
    private static let folder: URL = {
        let v = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
        let u = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("bags-\(v)")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    private struct Look: Encodable { var s: BagSpec, o: FabricChoice, l: FabricChoice }
    static func key(_ d: Design) -> String {
        let e = JSONEncoder(); e.outputFormatting = .sortedKeys
        let bytes = (try? e.encode(Look(s: d.spec, o: d.outer, l: d.lining))) ?? Data()
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in bytes { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }
        return String(h, radix: 36)
    }

    func picture(_ d: Design, large: Bool = false) -> UIImage? { images[Self.key(d) + (large ? "-l" : "")] ?? images[Self.key(d)] }
    func load(_ d: Design, large: Bool = false) { make(Self.key(d) + (large ? "-l" : "")) { Self.render(d, side: large ? 1280 : 640) } }

    /// The moment of a step that says most, as a still from its film.
    func poster(_ d: Design, _ step: String) -> UIImage? { images[Self.key(d) + "-" + step] }
    func loadPoster(_ d: Design, _ step: SewStep, _ bag: BagPattern) {
        make(Self.key(d) + "-" + step.key) {
            guard let f = FilmMaker.film(step, bag) else { return nil }
            return FilmStage.still(FilmStage.Print(f, d), at: f.poster, size: CGSize(width: 1160, height: 840))
        }
    }

    private func make(_ k: String, _ draw: @escaping () -> UIImage?) {
        guard asked.insert(k).inserted else { return }
        let file = Self.folder.appendingPathComponent(k + ".png")
        Self.queue.async {
            var img = UIImage(contentsOfFile: file.path)?.preparingForDisplay()
            if img == nil { img = draw(); try? img?.pngData()?.write(to: file) }
            guard let img else { return }
            DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.35)) { self.images[k] = img } }
        }
    }

    nonisolated static func render(_ d: Design, side: CGFloat) -> UIImage {
        let st = BagStage()
        st.margin = 1.12; st.drop = 0; st.air = 1
        st.showNow(d)
        st.look(yaw: -0.48, pitch: 0.2, at: true)
        st.step(1.0 / 60, aspect: 1)
        let r = SCNRenderer(device: nil, options: nil)
        r.scene = st.scene; r.pointOfView = st.camera
        return r.snapshot(atTime: 0, with: CGSize(width: side, height: side), antialiasingMode: .multisampling4X)
    }
}
