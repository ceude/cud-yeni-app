import SceneKit
import SwiftUI
import UIKit

/// The materials of one film: the user's own fabrics, their wrong sides, thread that can be told from them, and hardware.
final class FilmWardrobe {
    private let outer: FabricChoice, lining: FabricChoice, webbing: Bool
    private var made: [Film.Skin: SCNMaterial] = [:], inks: [String: SCNMaterial] = [:]
    /// The seam being sewn: red, unless the fabric is red.
    private let now: Ink

    init(_ d: Design) {
        outer = d.outer; lining = d.lining; webbing = d.spec.webbing
        let near = [d.outer.base, d.lining.base, FabricArt.back(d.outer.base), FabricArt.back(d.lining.base)]
        let pens = [Ink(0xD9261C), Ink(0x1F48C4), Ink(0xFFD21F)]
        func clear(_ p: Ink) -> Double { near.map { FabricArt.apart($0, p) }.min() ?? 1 }
        now = clear(pens[0]) > 0.25 ? pens[0] : pens.max { clear($0) < clear($1) }!
    }

    func colour(_ s: Film.Skin) -> Ink {
        switch s {
        case .cloth(let c, let wrong): let b = c == .lining ? lining.base : outer.base; return wrong ? FabricArt.back(b) : b
        case .paper: return Ink(0xFDFCF8)
        case .stiff: return Ink(0xF2EFE6)
        case .batting: return Ink(0xFBFAF6)
        case .zip, .zipBack, .bias: return tape
        case .strap: return webbing ? Ink(0xE6DCC6) : outer.base
        }
    }
    private var tape: Ink { Ink.mix(outer.base, Ink(0x1E1C1A), 0.45) }

    func skin(_ s: Film.Skin) -> SCNMaterial {
        if let m = made[s] { return m }
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.metalness.contents = 0.0
        m.roughness.contents = 0.92
        switch s {
        case .cloth(let c, let wrong):
            let t = wrong ? FabricArt.wrong(c == .lining ? lining : outer) : FabricArt.tile(c == .lining ? lining : outer)
            Looks.cover(m.diffuse, t.image, t.mm, mirrored: t.mirrored)
            Looks.cover(m.normal, Looks.weave, Looks.weaveSize)
        case .strap where !webbing:
            let t = FabricArt.tile(outer)
            Looks.cover(m.diffuse, t.image, t.mm, mirrored: t.mirrored)
            Looks.cover(m.normal, Looks.weave, Looks.weaveSize)
            // a shade deeper than the bag it lies on
            m.multiply.contents = UIColor(white: 0.86, alpha: 1)
        case .strap: Looks.cover(m.diffuse, Looks.webbing, CGSize(width: 8, height: 8))
        case .zip: Looks.cover(m.diffuse, Looks.zipTape(tape), CGSize(width: 26, height: 26), y: 0.5); m.roughness.contents = 0.75
        case .zipBack: Looks.cover(m.diffuse, Looks.zipTape(tape, back: true), CGSize(width: 26, height: 26), y: 0.5); m.roughness.contents = 0.85
        case .batting:
            m.diffuse.contents = colour(s).ui
            Looks.cover(m.normal, Looks.threads, CGSize(width: 34, height: 34)); m.normal.intensity = 0.35
        case .paper, .stiff, .bias:
            m.diffuse.contents = colour(s).ui
            Looks.cover(m.normal, Looks.threads, CGSize(width: 6, height: 6)); m.normal.intensity = s == .paper ? 0.05 : 0.3
        }
        made[s] = m
        return m
    }

    /// Thread, chalk and lines are chosen to stand out from what they lie on.
    func ink(_ i: Film.Ink, on s: Film.Skin) -> SCNMaterial {
        let ground = colour(s), key = "\(i.rawValue)-\(s)"
        if let m = inks[key] { return m }
        let light = FabricArt.light(ground) > 0.62
        let c: Ink
        switch i {
        case .now, .baste: c = now
        case .before: c = light ? Ink.mix(ground, Ink(0x4A4438), 0.62) : Ink.mix(ground, Ink(0xFFFFFF), 0.8)
        case .chalk: c = light ? Ink(0x2C5AA8) : Ink(0xFFFFFF)
        case .line: c = Ink(0x1E1C1A)
        }
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased; m.metalness.contents = 0.0; m.roughness.contents = 0.62
        m.diffuse.contents = c.ui
        if i == .now || i == .baste { m.emission.contents = Ink.mix(Ink(0x000000), c, 0.22).ui }
        m.isDoubleSided = true
        inks[key] = m
        return m
    }

    lazy var cord: SCNMaterial = {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased; m.metalness.contents = 0.0; m.roughness.contents = 0.9
        Looks.cover(m.diffuse, Looks.cord, CGSize(width: 10, height: 12))
        return m
    }()
}

/// Shows a step film and moves it on with every frame. Units are millimetres / 100.
final class FilmStage: NSObject, SCNSceneRendererDelegate, Handled {
    /// A film with its light and dress, prepared off the main thread.
    struct Print { let film: Film, wardrobe: FilmWardrobe, centre: SIMD3<Float>, reach: Float
        init(_ f: Film, _ d: Design) {
            film = f; wardrobe = FilmWardrobe(d)
            // how much room the film takes up in all, so one lamp can stand still for the whole of it
            var lo = SIMD3<Float>(repeating: 1e6), hi = SIMD3<Float>(repeating: -1e6)
            for k in 0...8 {
                let t: Double = f.length * Double(k) / 8
                for s in f.sheets where s.alpha(t) > 0.1 {
                    for j in stride(from: 0, to: s.flat.count, by: 5) { let p = FilmMesh.f(s.pose(s.flat[j], t)); lo = simd_min(lo, p); hi = simd_max(hi, p) }
                }
            }
            if lo.x > hi.x { lo = SIMD3<Float>(repeating: -100); hi = SIMD3<Float>(repeating: 100) }
            centre = (lo + hi) * 0.5 * FilmStage.k
            reach = min(9, simd_length(hi - lo) * 0.55 * FilmStage.k)
        }
    }

    let scene = SCNScene(), camera = SCNNode()
    weak var view: SCNView?
    /// Called on the main thread when the film has run to its end.
    var ended: (() -> Void)?

    fileprivate static let k: Float = 0.01
    private let lock = NSLock()
    private let root = SCNNode(), sun = SCNNode(), table = SCNNode()
    private var reel: Print?
    private var faces: [SCNNode] = [], backs: [SCNNode] = [], seams: [SCNNode] = [], cords: [SCNNode] = [], things: [SCNNode] = [], tools: [Int: SCNNode] = [:]
    private var places: [[SIMD3<Float>]] = [], sewn: [Double] = [], paths: [[V3]] = []
    private var undressed = false
    private var clock = 0.0, goal: Double?, flow = 0.0, playing = false, rate = 1.0, told = false
    private var last: TimeInterval = 0, quiet: TimeInterval = 0, drawn = -1.0
    private var yaw: Float = 0, pitch: Float = 0, zoom: Float = 1, yawSpeed: Float = 0, pitchSpeed: Float = 0, holding = false, free: Float = 0
    /// Where two fingers have moved the view, right and up, and where two taps send it.
    private var aside = SIMD2<Float>(0, 0), near: (zoom: Float, aside: SIMD2<Float>)?, size = CGSize(width: 1, height: 1), aspect: Float = 1
    private var top: Float = 0, bottom: Float = 0, topGoal: Float = 0, bottomGoal: Float = 0

    override init() {
        super.init()
        let c = SCNCamera()
        c.fieldOfView = 24; c.projectionDirection = .vertical; c.zNear = 0.2; c.zFar = 300
        camera.camera = c
        for n in [root, sun, table, camera] { scene.rootNode.addChildNode(n) }
        scene.background.contents = UIColor(Theme.tile)
        scene.lightingEnvironment.contents = Looks.studio
        scene.lightingEnvironment.intensity = 0.74
        let l = SCNLight()
        l.type = .directional; l.intensity = 480; l.castsShadow = true; l.shadowMode = .forward
        l.shadowSampleCount = 16; l.shadowRadius = 6; l.shadowMapSize = CGSize(width: 2048, height: 2048)
        l.shadowColor = UIColor(white: 0, alpha: 0.38); l.shadowBias = 1.5
        l.automaticallyAdjustsShadowProjection = false
        sun.light = l
        // the table only shows the shadows that fall on it
        let p = SCNPlane(width: 60, height: 60), m = SCNMaterial()
        m.lightingModel = .shadowOnly; m.writesToDepthBuffer = false
        p.materials = [m]
        table.geometry = p; table.eulerAngles.x = -.pi / 2; table.position.y = -0.08; table.castsShadow = false; table.renderingOrder = -10
    }

    // MARK: Playing

    var now: (time: Double, length: Double) { lock.lock(); defer { lock.unlock() }; return (goal ?? clock, reel?.film.length ?? 1) }

    func show(_ r: Print, at t: Double = 0) {
        lock.lock()
        reel = r; clock = t; goal = nil; flow = 0; playing = false; told = false; drawn = -1
        yaw = 0; pitch = 0; zoom = 1; aside = SIMD2(0, 0); near = nil; yawSpeed = 0; pitchSpeed = 0; free = 0
        top = topGoal; bottom = bottomGoal
        // built by whoever draws: two threads changing the same scene can undo each other's work
        undressed = true
        lock.unlock(); wake()
    }
    func play() { lock.lock(); if let r = reel, clock >= r.film.length - 0.01 { clock = 0 }; goal = nil; playing = true; told = false; free = 0; lock.unlock(); wake() }
    func pause() { lock.lock(); playing = false; lock.unlock(); wake() }
    func seek(_ t: Double) { lock.lock(); goal = min(reel?.film.length ?? 0, max(0, t)); playing = false; flow = 0; lock.unlock(); wake() }
    func slow(_ on: Bool) { lock.lock(); rate = on ? 0.5 : 1; lock.unlock() }
    /// Parts of the height covered by controls; the film is centred in what is left.
    func room(top t: CGFloat, bottom b: CGFloat) { lock.lock(); topGoal = Float(t); bottomGoal = Float(b); if drawn < 0 { top = topGoal; bottom = bottomGoal }; lock.unlock(); wake() }

    // MARK: Turning it by hand

    func grab() { lock.lock(); holding = true; yawSpeed = 0; pitchSpeed = 0; lock.unlock(); wake() }
    func drag(_ dx: Float, _ dy: Float) { lock.lock(); yaw -= dx * 0.0085; pitch += dy * 0.006; lock.unlock(); wake() }
    func release(_ vx: Float, _ vy: Float) { lock.lock(); holding = false; free = 0; yawSpeed = -vx * 0.0085; pitchSpeed = vy * 0.003; lock.unlock(); wake() }
    func takeHold(at spot: CGPoint) { lock.lock(); holding = true; near = nil; yawSpeed = 0; pitchSpeed = 0; free = 0; lock.unlock(); wake() }
    func pinch(_ s: Float, _ a: CGPoint, _ b: CGPoint, in area: CGSize) {
        lock.lock()
        size = area; near = nil
        (zoom, aside) = moved(s, a, b)
        free = 0
        lock.unlock(); wake()
    }
    func letGo(still: Bool) {
        lock.lock()
        holding = still; free = 0
        if zoom < 1.06 { near = (1, SIMD2(0, 0)) }
        lock.unlock(); wake()
    }
    func twice(at spot: CGPoint) {
        guard let area = view?.bounds.size, area.height > 1 else { return }
        lock.lock()
        let far = zoom > 1.2 || abs(yaw) + abs(pitch) > 0.01
        if !far { size = area; near = moved(2.4, spot, CGPoint(x: area.width / 2, y: area.height * CGFloat(1 + top - bottom) / 2)); free = 0 }
        lock.unlock()
        if far { reset() } else { wake() }
    }
    /// What two fingers do to zoom and place, so that the work under them stays under them.
    private func moved(_ s: Float, _ a: CGPoint, _ b: CGPoint) -> (zoom: Float, aside: SIMD2<Float>) {
        guard let f = reel?.film.frame(clock) else { return (zoom, aside) }
        let one: Float = 2 * tan(12 * Float.pi / 180) / Float(max(1, size.height)), high = Float(size.height)
        // the work sits in the middle of the free part
        let mid = SIMD2<Float>(Float(size.width) / 2, high * (1 + top - bottom) / 2)
        func slope(_ p: CGPoint) -> SIMD2<Float> { SIMD2((Float(p.x) - mid.x) * one, (mid.y - Float(p.y)) * one) }
        let z: Float = min(4, max(0.6, zoom * s)), whole: Float = reach(f)
        let p: SIMD2<Float> = aside + slope(a) * (whole / zoom) - slope(b) * (whole / z)
        let edge = SIMD2<Float>(Float(f.half.x), Float(f.half.y)) * Self.k
        return (z, SIMD2(min(edge.x, max(-edge.x, p.x)), min(edge.y, max(-edge.y, p.y))))
    }
    /// The distance that shows all of the work.
    private func reach(_ f: Film.Frame) -> Float {
        let half: Float = tan(12 * Float.pi / 180), left: Float = max(0.2, 1 - top - bottom)
        let tall: Float = Float(f.half.y) / half / left, wide: Float = Float(f.half.x) / half / max(aspect, 0.2)
        return (max(tall, wide) + Float(f.deep)) * Self.k
    }
    func reset() { lock.lock(); near = nil; free = 9; yawSpeed = 0; pitchSpeed = 0; lock.unlock(); wake() }

    private func wake() {
        lock.lock(); quiet = 0; lock.unlock()
        DispatchQueue.main.async { if let v = self.view, !v.rendersContinuously { v.rendersContinuously = true; v.setNeedsDisplay() } }
    }

    // MARK: Every frame

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt = last == 0 ? 1.0 / 60 : min(time - last, 1.0 / 20)
        last = time
        let vp = renderer.currentViewport
        lock.lock()
        let moving = step(dt, aspect: vp.height > 0 ? Float(vp.width / vp.height) : 1)
        if moving { quiet = 0 } else if quiet == 0 { quiet = time }
        let rest = quiet > 0 && time - quiet > 0.6
        lock.unlock()
        if rest {
            DispatchQueue.main.async {
                // something may have moved since
                self.lock.lock(); let still = self.quiet > 0; self.lock.unlock()
                if still { self.view?.rendersContinuously = false }
            }
        }
    }

    private func step(_ dt: Double, aspect: Float) -> Bool {
        guard let print = reel else { return true }
        if undressed { undressed = false; dress(print) }
        let film = print.film
        var moving = holding || playing
        // starting and stopping like a hand on a record, not like a switch
        let want: Double = playing ? rate : 0
        flow += (want - flow) * (1 - exp(-dt * 13))
        if !playing && flow < 0.002 { flow = 0 }
        if flow > 0 { clock += dt * flow; moving = true }
        if let g = goal {
            let gap: Double = g - clock
            if abs(gap) > 0.002 { clock += gap * (1 - exp(-dt * 24)); moving = true } else { clock = g; goal = nil }
        }
        if clock >= film.length {
            clock = film.length
            if playing { playing = false; flow = 0; if !told { told = true; DispatchQueue.main.async { self.ended?() } } }
        }
        let f = Float(dt)
        if !holding {
            if abs(yawSpeed) > 0.01 || abs(pitchSpeed) > 0.01 { yaw += yawSpeed * f; pitch += pitchSpeed * f; yawSpeed *= exp(-f * 2.6); pitchSpeed *= exp(-f * 5); moving = true }
            if let n = near {
                let e: Float = 1 - exp(-f * 8), gap: SIMD2<Float> = n.aside - aside
                zoom += (n.zoom - zoom) * e; aside += gap * e; moving = true
                if abs(n.zoom - zoom) + abs(gap.x) + abs(gap.y) < 0.002 { zoom = n.zoom; aside = n.aside; near = nil }
            }
            free += f
            // while the film plays, the view finds its way back by itself
            let pull: Float = free >= 9 ? 5 : (playing ? 2.2 * min(1, max(0, (free - 0.7) / 1.2)) : 0)
            if pull > 0, near == nil, abs(yaw) + abs(pitch) + abs(zoom - 1) + abs(aside.x) + abs(aside.y) > 0.002 {
                let e: Float = 1 - exp(-f * pull), home: Float = (yaw / (2 * Float.pi)).rounded() * 2 * Float.pi
                yaw -= (yaw - home) * e; pitch -= pitch * e; zoom += (1 - zoom) * e; aside -= aside * e; moving = true
                if abs(yaw - home) < 0.001 { yaw = 0 }
            }
        }
        let glide: Float = 1 - exp(-f * 9)
        if abs(topGoal - top) + abs(bottomGoal - bottom) > 0.0008 { top += (topGoal - top) * glide; bottom += (bottomGoal - bottom) * glide; moving = true }
        if clock != drawn { draw(clock); drawn = clock }
        self.aspect = aspect
        aim(film.frame(clock))
        return moving
    }

    private func aim(_ f: Film.Frame) {
        let low: Float = 4 * Float.pi / 180, high: Float = 88 * Float.pi / 180
        let y: Float = Float(f.yaw) * Float.pi / 180 + yaw
        let p0: Float = Float(f.pitch) * Float.pi / 180
        if !holding { pitch = min(high, max(low, p0 + pitch)) - p0 }
        let p: Float = min(high, max(low, p0 + pitch))
        let half: Float = tan(12 * Float.pi / 180), far: Float = reach(f) / zoom
        let to = SIMD3<Float>(sin(y) * cos(p), sin(p), cos(y) * cos(p))
        let up = SIMD3<Float>(-sin(y) * sin(p), cos(p), -cos(y) * sin(p))
        // moved down by what the controls cover, so the work sits in the middle of the free part
        let shift: Float = (bottom - top) * half * far
        let right = SIMD3<Float>(cos(y), 0, -sin(y))
        let place: SIMD3<Float> = FilmMesh.f(f.target) * Self.k + to * far + up * (aside.y - shift) + right * aside.x
        camera.simdPosition = place
        camera.simdOrientation = simd_quatf(angle: y, axis: SIMD3<Float>(0, 1, 0)) * simd_quatf(angle: -p, axis: SIMD3<Float>(1, 0, 0))
    }

    // MARK: Building

    private func dress(_ r: Print) {
        root.childNodes.forEach { $0.removeFromParentNode() }
        func add() -> SCNNode { let n = SCNNode(); n.isHidden = true; root.addChildNode(n); return n }
        let f = r.film
        faces = f.sheets.map { _ in add() }; backs = f.sheets.map { _ in add() }
        seams = f.threads.map { _ in add() }; cords = f.ropes.map { _ in add() }
        things = f.props.map { p in let n = FilmProps.make(p.kind); n.isHidden = true; root.addChildNode(n); return n }
        tools = [:]
        for (i, t) in f.threads.enumerated() where t.tool != .none {
            let n = FilmProps.tool(t.tool, scale: Float(t.width / 0.8))
            n.isHidden = true; root.addChildNode(n); tools[i] = n
        }
        places = Array(repeating: [], count: f.sheets.count); sewn = Array(repeating: -1, count: f.threads.count); paths = Array(repeating: [], count: f.ropes.count)
        let l = sun.light!
        l.orthographicScale = CGFloat(r.reach * 1.25); l.zNear = 0.1; l.zFar = CGFloat(r.reach * 8)
        let way = simd_normalize(SIMD3<Float>(-0.5, 1.3, 0.55))
        sun.simdPosition = r.centre + way * r.reach * 4
        sun.simdLook(at: r.centre, up: SIMD3<Float>(0, 1, 0), localFront: SIMD3<Float>(0, 0, -1))
    }

    private func draw(_ t: Double) {
        guard let r = reel else { return }
        let f = r.film
        var moved = [Bool](repeating: false, count: f.sheets.count)
        for (i, s) in f.sheets.enumerated() {
            let a = s.alpha(t)
            for n in [faces[i], backs[i]] { n.isHidden = a < 0.01; n.opacity = CGFloat(a); n.castsShadow = a > 0.35 }
            if a < 0.01 { continue }
            let p: [SIMD3<Float>] = s.flat.map { FilmMesh.f(s.pose($0, t)) }
            if p == places[i] { continue }
            moved[i] = true; places[i] = p
            let n = s.normals(p), v: [SIMD3<Float>] = p.map { (q: SIMD3<Float>) -> SIMD3<Float> in q * Self.k }
            let uv: [SIMD2<Float>] = s.flat.map { SIMD2<Float>(Float($0.x), Float($0.y)) }
            var turned = s.index
            for k in stride(from: 0, to: turned.count, by: 3) { turned.swapAt(k + 1, k + 2) }
            let front = Self.geometry(v, n, uv, turned), rear = Self.geometry(v, n.map { (q: SIMD3<Float>) -> SIMD3<Float> in -q }, uv, s.index)
            front.materials = [r.wardrobe.skin(s.face)]; rear.materials = [r.wardrobe.skin(s.back)]
            faces[i].geometry = front; backs[i].geometry = rear
        }
        for (i, h) in f.threads.enumerated() {
            let host = f.sheets[h.host], a = h.alpha(t) * host.alpha(t), done = h.done(t)
            let off = a < 0.02 || done < 0.02
            seams[i].isHidden = off; seams[i].opacity = CGFloat(a)
            if !off && (moved[h.host] || abs(done - sewn[i]) > 1e-4) {
                let m = h.mesh(host, t)
                let g = Self.geometry(m.pos.map { (q: SIMD3<Float>) -> SIMD3<Float> in q * Self.k }, m.nrm, m.uv, m.index)
                g.materials = [r.wardrobe.ink(h.ink, on: h.side > 0 ? host.face : host.back)]
                seams[i].geometry = g; seams[i].castsShadow = false
                sewn[i] = done
            }
            if let tool = tools[i] {
                let here = h.present(t)
                if here > 0.01, let q = h.head(host, t) {
                    tool.isHidden = false; tool.opacity = CGFloat(here)
                    // the needle goes up and down with every stitch
                    let bob: Double = h.tool == .needle ? abs(sin(done * Double.pi)) * 4 * h.width : 0
                    Self.stand(tool, q.at + q.up * (bob + (1 - here) * 18 * h.width), q.up, q.along)
                } else { tool.isHidden = true }
            }
        }
        for (i, c) in f.ropes.enumerated() {
            let a = c.alpha(t), path = a > 0.02 ? c.path(t) : []
            cords[i].isHidden = path.count < 2; cords[i].opacity = CGFloat(a)
            if path.count < 2 || path == paths[i] { continue }
            paths[i] = path
            let m = c.mesh(t), g = Self.geometry(m.pos.map { (q: SIMD3<Float>) -> SIMD3<Float> in q * Self.k }, m.nrm, m.uv, m.index)
            g.materials = [r.wardrobe.cord]; cords[i].geometry = g
        }
        for (i, p) in f.props.enumerated() {
            let a = p.alpha(t), n = things[i]
            n.isHidden = a < 0.02; n.opacity = CGFloat(a)
            if a < 0.02 { continue }
            let m = p.place(t)
            Self.stand(n, m.at, m.up, m.along)
        }
    }

    private static func stand(_ n: SCNNode, _ at: V3, _ up: V3, _ along: V3) {
        let y = FilmMesh.unit(FilmMesh.f(up)), f = FilmMesh.f(along)
        var x: SIMD3<Float> = simd_cross(y, f)
        if simd_length(x) < 1e-4 { x = simd_cross(y, SIMD3<Float>(0, 0, 1)) }
        x = simd_normalize(x)
        let z: SIMD3<Float> = simd_cross(x, y), p: SIMD3<Float> = FilmMesh.f(at) * k
        n.simdTransform = simd_float4x4(SIMD4<Float>(x, 0), SIMD4<Float>(y, 0), SIMD4<Float>(z, 0), SIMD4<Float>(p, 1))
    }

    fileprivate static func geometry(_ v: [SIMD3<Float>], _ n: [SIMD3<Float>], _ uv: [SIMD2<Float>], _ index: [Int32]) -> SCNGeometry {
        func source<T>(_ a: [T], _ s: SCNGeometrySource.Semantic, _ c: Int) -> SCNGeometrySource {
            SCNGeometrySource(data: a.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: s, vectorCount: a.count, usesFloatComponents: true, componentsPerVector: c, bytesPerComponent: 4, dataOffset: 0, dataStride: MemoryLayout<T>.stride)
        }
        let e = SCNGeometryElement(data: index.withUnsafeBufferPointer { Data(buffer: $0) }, primitiveType: .triangles, primitiveCount: index.count / 3, bytesPerIndex: 4)
        var all = [source(v, .vertex, 3), source(n, .normal, 3)]
        if uv.count == v.count { all.append(source(uv, .texcoord, 2)) }
        return SCNGeometry(sources: all, elements: [e])
    }

    // MARK: Pictures

    /// One moment of a film as a still picture.
    static func still(_ r: Print, at t: Double, size: CGSize) -> UIImage {
        let s = FilmStage()
        s.show(r, at: t)
        _ = s.step(0, aspect: Float(size.width / size.height))
        let p = SCNRenderer(device: nil, options: nil)
        p.scene = s.scene; p.pointOfView = s.camera
        return p.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
    }
}

/// Tools and hardware, made to measure in millimetres / 100. Up is +y, the way they point is +z.
enum FilmProps {
    private static func part(_ g: SCNGeometry, _ m: SCNMaterial, _ x: Float = 0, _ y: Float = 0, _ z: Float = 0, turn: SCNVector3 = SCNVector3(0, 0, 0)) -> SCNNode {
        g.materials = [m]
        let n = SCNNode(geometry: g)
        n.position = SCNVector3(x * 0.01, y * 0.01, z * 0.01); n.eulerAngles = turn
        return n
    }
    private static func rod(_ r: CGFloat, _ h: CGFloat) -> SCNCapsule { let c = SCNCapsule(capRadius: r * 0.01, height: h * 0.01); c.radialSegmentCount = 20; return c }
    private static func disc(_ r: CGFloat, _ h: CGFloat, _ chamfer: Bool = false) -> SCNGeometry { let c = SCNCylinder(radius: r * 0.01, height: h * 0.01); c.radialSegmentCount = 48; return c }

    static func tool(_ t: Film.Tool, scale: Float) -> SCNNode {
        let n = SCNNode(), body = SCNNode()
        n.addChildNode(body)
        switch t {
        case .none: break
        case .needle:
            // a machine needle: point, shaft, and the thicker shank
            let tip = SCNCone(topRadius: 0.0075, bottomRadius: 0.0004, height: 0.05), shaft = SCNCylinder(radius: 0.0075, height: 0.17), neck = SCNCone(topRadius: 0.0135, bottomRadius: 0.0075, height: 0.02), shank = SCNCylinder(radius: 0.0135, height: 0.16)
            var y: Float = 0
            for g in [tip, shaft, neck, shank] as [SCNGeometry] {
                let h = g.boundingBox.max.y - g.boundingBox.min.y
                g.materials = [Looks.steel]
                let p = SCNNode(geometry: g); p.position.y = y + h / 2; y += h
                body.addChildNode(p)
            }
            body.scale = SCNVector3(scale, scale, scale)
        case .cutter:
            // a rotary cutter, rolling along +z; drawn a little larger than life
            body.scale = SCNVector3(1.6, 1.6, 1.6)
            let quarter = Float.pi / 2, blade = disc(14, 0.5), hub = disc(4, 4.6), guide = disc(10.5, 2.4)
            body.addChildNode(part(blade, Looks.steel, 0, 13.5, 0, turn: SCNVector3(0, 0, quarter)))
            body.addChildNode(part(guide, Looks.lacquer, 2, 15, 0, turn: SCNVector3(0, 0, quarter)))
            body.addChildNode(part(hub, Looks.brass, 2, 13.5, 0, turn: SCNVector3(0, 0, quarter)))
            let grip = part(rod(6.2, 92), Looks.lacquer, 2.4, 50, -36, turn: SCNVector3(-0.78, 0, 0))
            grip.scale = SCNVector3(0.72, 1, 1)
            body.addChildNode(grip)
        }
        return n
    }

    static func make(_ k: Film.Prop.Kind) -> SCNNode {
        let n = SCNNode(), quarter = Float.pi / 2
        switch k {
        case .ring(let w):
            // a D-ring: the straight bar lies in the fold of the strap, the bow points away from it
            n.addChildNode(part(rod(1.6, CGFloat(w)), Looks.brass, 0, 0, 0, turn: SCNVector3(0, 0, quarter)))
            var last = SCNVector3(Float(-w / 2), 0, 0)
            for i in 1...20 {
                let u = Double(i) / 20, v = 1 - u, x: Double = -w / 2 * (v * v * v + 3 * v * v * u) + w / 2 * (3 * v * u * u + u * u * u), z: Double = w / 2 * 1.25 * 1.33 * 3 * v * u
                let here = SCNVector3(Float(x), 0, Float(z)), dx = here.x - last.x, dz = here.z - last.z, long = (dx * dx + dz * dz).squareRoot()
                let bit = part(rod(1.6, CGFloat(long) + 0.6), Looks.brass, (here.x + last.x) / 2, 0, (here.z + last.z) / 2)
                bit.eulerAngles = SCNVector3(quarter, 0, -atan2(dx, dz))
                n.addChildNode(bit); last = here
            }
        case .slider(let w):
            // three bars across the strap, joined at both sides
            for z in [Float(-11.5), 0, 11.5] { n.addChildNode(part(rod(1.55, CGFloat(w) + 3), Looks.brass, 0, 0, z, turn: SCNVector3(0, 0, quarter))) }
            for x in [Float(-w / 2), Float(w / 2)] { n.addChildNode(part(rod(1.7, 26.4), Looks.brass, x, 0, 0, turn: SCNVector3(quarter, 0, 0))) }
        case .pull:
            let slide = SCNBox(width: 0.09, height: 0.034, length: 0.1, chamferRadius: 0.016), tag = SCNBox(width: 0.052, height: 0.014, length: 0.2, chamferRadius: 0.007)
            n.addChildNode(part(slide, Looks.brass, 0, 1.4, 0)); n.addChildNode(part(tag, Looks.brass, 0, 3.6, -12))
        case .snapTop, .snapBase:
            n.addChildNode(part(disc(7.5, 1.4), Looks.brass, 0, 0.7, 0))
            let lip = SCNTorus(ringRadius: 0.068, pipeRadius: 0.0085); lip.ringSegmentCount = 48
            n.addChildNode(part(lip, Looks.brass, 0, 1.3, 0))
            n.addChildNode(k == .snapTop ? part(disc(2.6, 2.6), Looks.brass, 0, 1.9, 0) : part(disc(3.1, 0.5), Looks.steel, 0, 1.5, 0))
        case .knot:
            let s = SCNSphere(radius: 0.066); s.segmentCount = 28
            let m = SCNMaterial(); m.lightingModel = .physicallyBased; m.metalness.contents = 0.0; m.roughness.contents = 0.9
            Looks.cover(m.diffuse, Looks.cord, CGSize(width: 0.2, height: 0.2))
            let p = part(s, m); p.scale = SCNVector3(1, 0.88, 1); n.addChildNode(p)
        case .pin:
            // a closed safety pin, head first
            n.addChildNode(part(rod(0.8, 38), Looks.steel, -3, 0, -8, turn: SCNVector3(quarter, 0, 0)))
            n.addChildNode(part(rod(0.7, 34), Looks.steel, 3, 0, -8, turn: SCNVector3(quarter, 0, 0)))
            let coil = SCNTorus(ringRadius: 0.03, pipeRadius: 0.008)
            n.addChildNode(part(coil, Looks.steel, 0, 0, -27)); n.addChildNode(part(rod(4.6, 13), Looks.brass, 0, 0, 10, turn: SCNVector3(0, 0, quarter)))
        case .stick(let l):
            // a dressmaker's pin, lying on the cloth: the point ahead, the glass head outside the edge
            let long = CGFloat(l), at = Float(l)
            n.addChildNode(part(rod(long * 0.014, long), Looks.steel, 0, 0, -at * 0.12, turn: SCNVector3(quarter, 0, 0)))
            let bead = SCNSphere(radius: long * 0.062 * 0.01); bead.segmentCount = 24
            n.addChildNode(part(bead, Looks.bead, 0, 0, -at * 0.62))
        case .iron: n.addChildNode(iron())
        }
        return n
    }

    private static func iron() -> SCNNode {
        let n = SCNNode()
        func body(_ w: Float, _ l: Float, _ rings: [(inset: Float, y: Float)], _ m: SCNMaterial) {
            let h = FilmMesh.hull(FilmMesh.iron(w, l), rings)
            let g = FilmStage.geometry(h.pos.map { (q: SIMD3<Float>) -> SIMD3<Float> in q * FilmStage.k }, h.nrm, [], h.index)
            g.materials = [m]; n.addChildNode(SCNNode(geometry: g))
        }
        body(60, 116, [(0.8, 0), (0, 0.8), (0, 3.6), (0.8, 4.4)], Looks.steel)
        body(56, 110, [(0.6, 4.2), (0, 5.4), (0.3, 12), (1.6, 18), (4.2, 22.5), (8.5, 25.2), (12, 26)], Looks.enamel)
        body(34, 76, [(0, 25.6), (0.6, 29), (2.4, 31), (5, 31.8)], Looks.lacquer)
        let post = part(rod(5, 34), Looks.lacquer, 0, 40, -24), front = part(rod(5, 30), Looks.lacquer, 0, 38, 20)
        let grip = part(rod(6.5, 66), Looks.lacquer, 0, 54, -2, turn: SCNVector3(Float.pi / 2 + 0.08, 0, 0))
        for p in [post, front, grip] { n.addChildNode(p) }
        return n
    }
}
