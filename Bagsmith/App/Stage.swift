import SceneKit
import SwiftUI
import UIKit

/// Sews on its own queue and always skips to the newest request.
final class Sewer {
    private let queue = DispatchQueue(label: "sewer", qos: .userInteractive)
    private let lock = NSLock()
    private var waiting: (spec: BagSpec, quick: Bool, fine: Bool, done: (StageFrame) -> Void)?
    private var busy = false

    /// `quick` is good enough while something moves. With `fine` the careful version follows as soon as nothing newer is waiting.
    func sew(_ s: BagSpec, quick: Bool, fine: Bool = false, _ done: @escaping (StageFrame) -> Void) {
        lock.lock(); defer { lock.unlock() }
        waiting = (s, quick, quick && fine, done)
        if !busy { busy = true; queue.async { self.run() } }
    }
    private func run() {
        while true {
            lock.lock()
            guard let job = waiting else { busy = false; lock.unlock(); return }
            waiting = nil
            lock.unlock()
            job.done(StageFrame.make(job.spec, quick: job.quick))
            if job.fine {
                lock.lock()
                if waiting == nil { waiting = (job.spec, false, false, job.done) }
                lock.unlock()
            }
        }
    }
}

/// Lets a 3D view appear softly once a few pictures of it have been drawn. The very first ones can still be without fabric and light.
final class Reveal {
    private let lock = NSLock()
    private weak var view: UIView?
    private var pictures = 0, done = false
    @MainActor init(_ v: UIView) {
        view = v
        // not quite gone: a view nobody could see might not be drawn at all
        v.alpha = 0.02
        // whatever happens, the bag is never kept back
        Task { @MainActor [weak self] in try? await Task.sleep(for: .seconds(2.5)); self?.show() }
    }
    /// The view has to go on drawing until it is there.
    var waiting: Bool { lock.lock(); defer { lock.unlock() }; return !done }
    /// Called after every picture that has the bag in it.
    func drew() {
        lock.lock(); pictures += 1; let enough: Bool = pictures == 4 && !done; lock.unlock()
        if enough { DispatchQueue.main.async { self.show() } }
    }
    @MainActor private func show() {
        lock.lock(); let first: Bool = !done; done = true; lock.unlock()
        guard first, let v = view else { return }
        UIView.animate(withDuration: 0.35, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) { v.alpha = 1 }
    }
}

/// The photo studio: bag, light, camera, measuring tapes. Units are millimetres / 100.
final class BagStage: NSObject, SCNSceneRendererDelegate, Handled {
    let scene = SCNScene()
    let camera = SCNNode()
    weak var view: SCNView?
    private var reveal: Reveal?

    private let lock = NSLock()
    private let sewer = Sewer()
    private let turn = SCNNode(), bag = SCNNode(), ground = SCNNode(), tapes = SCNNode()
    private var nodes: [String: SCNNode] = [:], materials: [String: SCNMaterial] = [:]
    private var target: StageFrame?
    private var pos: [String: [SIMD3<Float>]] = [:], nrm: [String: [SIMD3<Float>]] = [:]
    private var dirty = true, last: TimeInterval = 0, quietSince: TimeInterval = 0

    private var outer = FabricChoice(.plain, 0), lining = FabricChoice(.plain, 0), lined = true, webbing = false
    private var open: Float = 0, openSpeed: Float = 0, openGoal: Float = 0
    private var yaw: Float = -1.5, pitch: Float = 0.16, yawSpeed: Float = 0, pitchSpeed: Float = 0
    private var yawGoal: Float? = -0.5, holding = false, tall: Float = 800
    /// Nearer than the whole bag, wherever the fingers want it.
    private var loupe = Loupe()
    /// Straps right in front of the camera turn to glass.
    private var clear: [String: Float] = [:]
    /// How many points of a part keep their places from one size to the next.
    private var whole: [String: Int] = [:]
    /// The thread was drawn for a moving bag and has to be drawn again when it rests.
    private var coarse = false
    /// The part of the view's height that is free for the bag, and how far it has gone from there to all of it.
    private var share: Float = 1, full: Float = 0, fullSpeed: Float = 0, fullGoal: Float = 0, lens: Float = 1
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
    /// Stands on a plinth in a shop window and waits to be turned in (`enter`).
    private var window = false, entry: Float = 0, entering = false, arrived = false, posed = false, plinth: SCNNode?, plinthReach: Float?
    /// How fast bag and plinth go round while nobody touches them, in radians per second.
    private var drift: Float = 0, cruise: Float = 0.15

    override init() {
        super.init()
        scene.rootNode.addChildNode(turn)
        turn.addChildNode(bag); turn.addChildNode(tapes); turn.addChildNode(ground)
        let c = SCNCamera()
        c.fieldOfView = 24; c.projectionDirection = .vertical; c.zNear = 0.3; c.zFar = 200
        camera.camera = c
        scene.rootNode.addChildNode(camera)
        light()
    }

    private func light() {
        scene.lightingEnvironment.contents = Looks.studio
        // cloth is drawn with its own light and dark, which takes a fifth of the light away (Looks.dim)
        scene.lightingEnvironment.intensity = 1.07
        let key = SCNNode(), l = SCNLight()
        l.type = .directional; l.intensity = 1220; l.castsShadow = true; l.shadowMode = .forward
        l.shadowSampleCount = 16; l.shadowRadius = 9; l.shadowMapSize = CGSize(width: 2048, height: 2048)
        l.shadowColor = UIColor(white: 0, alpha: 0.78); l.shadowBias = 4
        l.automaticallyAdjustsShadowProjection = true
        key.light = l
        key.eulerAngles = SCNVector3(-0.86, -0.72, 0)
        key.position = SCNVector3(-6, 12, 9)
        scene.rootNode.addChildNode(key)

        let p = SCNPlane(width: 1, height: 1), m = SCNMaterial()
        m.lightingModel = .constant; m.writesToDepthBuffer = false; m.isDoubleSided = true
        p.materials = [m]
        ground.geometry = p
        ground.eulerAngles.x = -.pi / 2
        ground.castsShadow = false
        ground.renderingOrder = -10
    }

    // MARK: What to show

    func show(_ d: Design, quick: Bool = false, fine: Bool = false, inch: Bool = false) {
        lock.lock()
        let restyle = d.outer != outer || d.lining != lining || d.spec.lined != lined || d.spec.webbing != webbing || materials.isEmpty
        outer = d.outer; lining = d.lining; lined = d.spec.lined; webbing = d.spec.webbing; self.inch = inch
        if restyle { style() }
        lock.unlock()
        sewer.sew(d.spec, quick: quick, fine: fine) { [weak self] f in self?.take(f) }
        wake()
    }

    /// Builds everything at once, for pictures.
    func showNow(_ d: Design) {
        outer = d.outer; lining = d.lining; lined = d.spec.lined; webbing = d.spec.webbing
        take(StageFrame.make(d.spec))
        style()
    }

    /// For the shop window: set once, before the first picture.
    func display(_ d: Design) {
        window = true; yaw = -1.62; yawGoal = nil; pitch = 0.15; drop = 0.045
        show(d)
    }
    /// The bag turns towards its owner and comes a little closer. `at` is how much of that is done.
    func enter(at: Float = 0, hold: Bool = false, turns: Bool = true) { lock.lock(); cruise = turns ? 0.15 : 0; entry = min(1, max(0, at)); entering = true; posed = hold; lock.unlock(); wake() }

    func measure(_ f: DimField?) { lock.lock(); measured = f; lock.unlock(); wake() }
    func room(_ s: Float) { lock.lock(); share = min(1, max(0.2, s)); lock.unlock(); wake() }
    /// The bag alone, on the whole screen. Moves with the same spring as the panel (`Theme.sheet`).
    func fill(_ on: Bool) { lock.lock(); fullGoal = on ? 1 : 0; if !on { loupe.settle(home: true) }; lock.unlock(); wake() }
    func unfold(_ on: Bool) { lock.lock(); openGoal = on ? 1 : 0; loupe.settle(home: true); lock.unlock(); wake() }
    /// The side towards the viewer turns to glass, and the camera looks down into the bag.
    func lookInside(_ on: Bool) {
        lock.lock()
        insideGoal = on ? 1 : 0
        loupe.settle(home: true)
        let round: Float = 2 * .pi
        let home: Float = on ? Float.pi - (target?.pocket?.side ?? Float.pi) - 0.3 : -0.5
        yawGoal = home + ((yaw - home) / round).rounded() * round
        yawSpeed = 0; pitchSpeed = 0
        pitchGoal = on ? 0.5 : 0.16
        lock.unlock(); wake()
    }
    #if DEBUG
    func calm() { lock.lock(); cruise = 0; lock.unlock(); scene.rootNode.enumerateChildNodes { n, _ in n.light?.castsShadow = false } }
    /// Straight to one spot, for pictures: x, y and z from -1 to 1 through the bag.
    func near(_ p: SIMD3<Float>, _ zoom: Float, yaw y: Float, pitch t: Float) {
        lock.lock(); yaw = y; yawGoal = nil; pitch = t; pitchGoal = nil; loupe.visit(p * loupe.half, zoom); lock.unlock(); wake()
    }
    #endif
    func look(yaw y: Float, pitch p: Float, at once: Bool) {
        lock.lock(); yawGoal = y; pitch = p; if once { yaw = y; yawGoal = nil }
        lock.unlock(); wake()
    }

    private func take(_ f: StageFrame) {
        lock.lock()
        target = f
        // same mesh layout: glide to it. A new layout is so close to the old one that it can simply replace it.
        for p in f.parts {
            if let a = pos[p.key], let b = nrm[p.key], a.count != p.pos.count, p.whole > 0, whole[p.key] == p.whole {
                pos[p.key] = Array(a.prefix(p.whole)) + p.pos.dropFirst(p.whole); nrm[p.key] = Array(b.prefix(p.whole)) + p.nrm.dropFirst(p.whole)
            } else if pos[p.key]?.count != p.pos.count { pos[p.key] = p.pos; nrm[p.key] = p.nrm }
            whole[p.key] = p.whole
        }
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
        if openGoal > 0 {
            // pieces on the table do not turn, they slide
            let s = slope(dx, dy, 0, 0)
            if loupe.zoom > 1 { loupe.pinch(1, SIMD2(0, 0), s) }
            lock.unlock(); wake(); return
        }
        // close up the hand is calmer
        let calm: Float = 1 / max(1, loupe.zoom).squareRoot()
        yaw += dx * 0.0085 * calm
        let p = pitch + dy * 0.006 * calm
        pitch = p > 1.2 ? 1.2 + (p - 1.2) * 0.3 : (p < -0.12 ? -0.12 + (p + 0.12) * 0.3 : p)
        lock.unlock(); wake()
    }
    func release(_ vx: Float, _ vy: Float) {
        lock.lock()
        holding = false
        if openGoal > 0 { loupe.settle() } else {
            let calm: Float = 1 / max(1, loupe.zoom).squareRoot()
            yawSpeed = vx * 0.0085 * calm; pitchSpeed = vy * 0.003 * calm
        }
        if window { pitchGoal = 0.15 }
        lock.unlock(); wake()
    }
    /// Points of the view, from its middle, as slopes of the line of sight.
    private func slope(_ x: Float, _ y: Float, _ midX: Float, _ midY: Float) -> SIMD2<Float> {
        let one: Float = 2 * tan(Float(12) * .pi / 180) / lens / max(1, tall)
        return SIMD2((x - midX) * one, (midY - y) * one)
    }
    /// Two fingers have come down; what lies between them is what they hold.
    func takeHold(at spot: CGPoint) {
        let p = hit(spot)
        lock.lock()
        holding = true; yawGoal = nil; pitchGoal = nil; yawSpeed = 0; pitchSpeed = 0
        if let p { loupe.hold(own(p), among: target?.parts ?? [], mid: frameMid, scale: Self.k) }
        lock.unlock(); wake()
    }
    /// They are now apart by `s`, and have gone from `a` to `b`.
    func pinch(_ s: Float, _ a: CGPoint, _ b: CGPoint, in size: CGSize) {
        lock.lock()
        tall = Float(size.height)
        let x = Float(size.width / 2), y = Float(size.height / 2)
        loupe.pinch(s, slope(Float(a.x), Float(a.y), x, y), slope(Float(b.x), Float(b.y), x, y))
        lock.unlock(); wake()
    }
    func letGo(still: Bool) { lock.lock(); holding = still; loupe.settle(home: window); lock.unlock(); wake() }
    /// Two taps: close to that spot, and from there back to the whole bag.
    func twice(at spot: CGPoint) {
        guard let p = hit(spot), !window else { reset(); return }
        lock.lock()
        let far = loupe.zoom > 1.2
        if !far {
            let q = own(p)
            loupe.hold(q, among: target?.parts ?? [], mid: frameMid, scale: Self.k)
            loupe.visit(q, max(2.2, loupe.most * 0.6))
            yawSpeed = 0; pitchSpeed = 0; yawGoal = nil; pitchGoal = nil
        }
        lock.unlock()
        if far { reset() } else { wake() }
    }
    /// A point of the room in the bag's own directions, from its middle.
    private func own(_ p: SCNVector3) -> SIMD3<Float> {
        let deskMid: Float = (target?.flatCentre ?? 0) * Self.k, mid: Float = frameMid + (deskMid - frameMid) * smooth(open)
        return Loupe.turn(SIMD3(p.x, p.y - mid, p.z), -loupe.yaw)
    }
    /// What the finger points at. Glass does not count.
    private func hit(_ at: CGPoint) -> SCNVector3? {
        guard let v = view else { return nil }
        lock.lock(); tall = Float(v.bounds.height); lock.unlock()
        let all = v.hitTest(at, options: [.searchMode: SCNHitTestSearchMode.all.rawValue, .rootNode: bag])
        return all.filter { $0.node.opacity > 0.5 }.min { a, b in depth(a.worldCoordinates) < depth(b.worldCoordinates) }?.worldCoordinates
    }
    private func depth(_ p: SCNVector3) -> Float { let c = camera.position, x = p.x - c.x, y = p.y - c.y, z = p.z - c.z; return x * x + y * y + z * z }
    func reset() { lock.lock(); loupe.settle(home: true); yawGoal = (yaw / (2 * .pi)).rounded() * 2 * .pi - 0.5; pitchSpeed = 0; pitchGoal = insideGoal > 0 ? 0.5 : 0.16; lock.unlock(); wake() }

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
        let rest = quietSince > 0 && time - quietSince > 0.8 && reveal?.waiting != true
        lock.unlock()
        if rest {
            DispatchQueue.main.async {
                // something may have moved since
                self.lock.lock(); let still = self.quietSince > 0; self.lock.unlock()
                if still { self.view?.rendersContinuously = false }
            }
        }
    }
    func renderer(_ renderer: SCNSceneRenderer, didRenderScene scene: SCNScene, atTime time: TimeInterval) {
        lock.lock(); let r: Reveal? = target == nil ? nil : reveal; lock.unlock()
        r?.drew()
    }
    /// The view this stage is seen in.
    @MainActor func appear(in v: SCNView) { let r = Reveal(v); lock.lock(); reveal = r; lock.unlock(); view = v }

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
        let shifting: Bool = far > 0.05 || abs(openGoal - open) > 0.0005 || abs(openSpeed) > 0.001
        if dirty || (coarse && !shifting) { coarse = shifting; rebuild(f); dirty = false }

        // turning
        if !holding {
            if let g = yawGoal { let d = g - yaw; yaw += d * (1 - exp(-dt * 3.6)); if abs(d) > 0.002 { moving = true } else { yawGoal = nil } }
            if abs(yawSpeed) > 0.01 || abs(pitchSpeed) > 0.01 { yaw += yawSpeed * dt; pitch += pitchSpeed * dt; yawSpeed *= exp(-dt * 2.6); pitchSpeed *= exp(-dt * 5); moving = true }
            if let g = pitchGoal { let d: Float = g - pitch; pitch += d * (1 - exp(-dt * 4.2)); if abs(d) > 0.002 { moving = true } else { pitchGoal = nil } }
            let lim = min(1.2, max(-0.12, pitch))
            if abs(lim - pitch) > 0.0005 { pitch += (lim - pitch) * (1 - exp(-dt * 12)); moving = true }
        }
        var come: Float = 0
        if window {
            if entering {
                if entry < 1 && !posed { entry = min(1, entry + dt / 3.6); moving = true }
                let left: Float = 1 - entry
                come = 1 - left * left * left
                // from here on it belongs to the finger
                if entry < 1 || posed { yaw = -1.62 + 1.12 * come } else { entering = false; arrived = true }
            } else {
                come = arrived ? 1 : 0
                if !arrived || cruise > 0 { moving = true }
                // stops under the finger and gets going again gently
                if holding || yawGoal != nil { drift = 0 } else if arrived { drift += (cruise - drift) * (1 - exp(-dt * 0.9)); yaw += drift * dt }
            }
        }
        let flat = smooth(open)
        let front = (yaw / (2 * .pi)).rounded() * 2 * .pi
        let facing: Float = yaw + (front - yaw) * flat
        turn.eulerAngles = SCNVector3(0, facing, 0)
        let tilt = pitch * (1 - flat)

        // the whole screen or the part above the panel: the view keeps its size, only the lens opens
        let speed: Float = 2 * .pi / 0.5, pull: Float = (fullGoal - full) * speed * speed - 2 * speed * fullSpeed
        fullSpeed += pull * dt; full += fullSpeed * dt
        if abs(fullGoal - full) > 0.0005 || abs(fullSpeed) > 0.001 { moving = true } else { full = fullGoal; fullSpeed = 0 }
        let part: Float = share + (1 - share) * full

        // camera distance follows the bag
        let (s, mid) = extent(f)
        let slow = 1 - exp(-dt * 6)
        let gapX: Float = abs(s.x - frameSize.x), gapY: Float = abs(s.y - frameSize.y), gapM: Float = abs(mid - frameMid)
        if max(gapX, gapY, gapM) > 0.002 { moving = true }
        frameSize += (s - frameSize) * slow; frameMid += (mid - frameMid) * slow
        let fov = Float(24) * .pi / 180 / 2
        let half: Float = 2 * tan(fov), shape: Float = max(aspect / part, 0.2)
        if part != lens { lens = part; camera.camera?.fieldOfView = CGFloat(2 * atan(tan(fov) / part) * 180 / Float.pi) }
        let above: Float = air + (min(air, 1.12) - air) * full, edge: Float = margin + (min(margin, 1.12) - margin) * full
        func distance(_ w: Float, _ h: Float) -> Float { let tall: Float = h / half * above, wide: Float = w / half / shape; return max(tall, wide) * edge }
        let seenW: Float = frameSize.x * 0.94 + frameSize.z * 0.5, seenH: Float = frameSize.y + frameSize.z * 0.25
        let share: Float = 0.5 + 0.05 * come, shown: Float = max(frameSize.x / (share * half * shape), frameSize.y / (0.53 * half))
        let round: Float = window ? shown : distance(seenW, seenH) + frameSize.z / 2
        let table = distance(f.flatSize.x * Self.k, f.flatSize.y * Self.k)
        let deskMid: Float = f.flatCentre * Self.k, mid2: Float = frameMid + (deskMid - frameMid) * flat
        let low: Float = drop + (-0.02 - drop) * full          // on the whole screen it stands a little higher, over the buttons
        loupe.base = round + (table - round) * flat
        loupe.yaw = facing; loupe.tilt = tilt; loupe.rise = low * half
        // 10 cm of the bag fill the part above the panel: near enough to count threads
        loupe.nearest = 100 * Self.k / half
        let desk = SIMD3<Float>(f.flatSize.x, f.flatSize.y, 0.2) * Self.k
        loupe.half = (s + (desk - s) * flat) / 2
        if loupe.step(dt, among: f.parts, mid: frameMid, scale: Self.k, free: flat > 0.01 || insideGoal > 0) { moving = true }
        let eye = loupe.eye
        camera.position = SCNVector3(eye.x, mid2 + eye.y, eye.z)
        camera.eulerAngles = SCNVector3(-tilt, 0, 0)

        ground.opacity = CGFloat(max(0, 1 - flat * 3))
        for p in f.parts where p.material == .metal || p.material == .strap || p.material == .cord {
            let want: Float = flat > 0.01 ? 1 : loupe.glass(p, frameMid, Self.k), was: Float = clear[p.key] ?? 1, gap: Float = want - was
            let now: Float = abs(gap) < 0.004 ? want : was + gap * (1 - exp(-dt * 10))
            if now != was { moving = true }
            clear[p.key] = now
            let there: Float = now * (p.material == .metal ? max(0, 1 - flat * 6) : 1)
            for k in [p.key, p.key + "/sew"] { nodes[k]?.opacity = CGFloat(there); nodes[k]?.castsShadow = now > 0.4 }
        }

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
        if f.pocket != nil {
            let gapP: Float = 1 - pocketShown
            if gapP > 0.003 { moving = true; pocketShown += gapP * (1 - exp(-dt * 6)) } else { pocketShown = 1 }
            for k in ["pocket", "pocket/sew"] { nodes[k]?.opacity = CGFloat(pocketShown * max(0, 1 - flat * 6)) }
        }

        // tapes fade in and out
        for n in tapes.childNodes {
            guard let id = n.name.flatMap(DimField.init) else { continue }
            let clear: Float = max(0, 1 - flat * 5) * (fullGoal > 0 ? 0 : 1)
            let want: Float = measured == id ? clear : 0, now: Float = tapeAlpha[id] ?? 0, pull: Float = 1 - exp(-dt * 11), next: Float = now + (want - now) * pull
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
                let still = open <= 0.0005
                for i in inside.indices { let back: SIMD3<Float> = still && i < p.back.count ? p.back[i] : n[i] * -p.depth[i]; inside[i] = (v[i] + back) * k }
                put(p.key + "/in", geometry(inside, n.map { (q: SIMD3<Float>) -> SIMD3<Float> in -q }, p, inside: true))
            }
        }
        if window && plinth == nil {
            // as wide as the bag needs to turn on it
            var far: Float = 0
            for p in f.parts {
                guard case .cloth(_, .outer) = p.material else { continue }
                for q in p.pos { far = max(far, q.x * q.x + q.z * q.z) }
            }
            let r: Float = far.squareRoot() * 1.08 + 10
            let n = SCNNode(geometry: Self.stone(r * k))
            n.position.y = -0.03; n.castsShadow = false; n.renderingOrder = -20
            turn.addChildNode(n); plinth = n; plinthReach = r
        }
        if let shade = f.ground.picture(within: plinthReach) { ground.geometry?.firstMaterial?.diffuse.contents = shade }
        let wide: Float = f.ground.reach * 2 * k
        ground.scale = SCNVector3(wide, wide, 1)
        ground.position = SCNVector3(f.ground.middle.x * k, -0.015, f.ground.middle.y * k)
        layTapes(f)
    }

    /// A round block of pale stone, its edge softly broken. It goes on beyond the picture.
    private static func stone(_ r: Float) -> SCNGeometry {
        let soft: Float = 0.09, around = 144
        var line: [(at: SIMD2<Float>, up: SIMD2<Float>)] = [(SIMD2<Float>(0, 0), SIMD2<Float>(0, 1)), (SIMD2<Float>(r - soft, 0), SIMD2<Float>(0, 1))]
        for q in 1...8 {
            let a: Float = Float(q) / 8 * Float.pi / 2, s: Float = sin(a), c: Float = cos(a)
            line.append((SIMD2<Float>(r - soft + soft * s, soft * c - soft), SIMD2<Float>(s, c)))
        }
        line.append((SIMD2<Float>(r, -soft), SIMD2<Float>(1, 0)))
        line.append((SIMD2<Float>(r, -9), SIMD2<Float>(1, 0)))
        var v: [SCNVector3] = [], n: [SCNVector3] = [], uv: [CGPoint] = [], idx: [Int32] = [], tone: [SIMD4<Float>] = []
        // one repeat of the stone is 6 units wide; the side takes a whole number of them
        let tile: Float = 6, times: Float = max(1, (2 * Float.pi * r / tile).rounded())
        for (j, p) in line.enumerated() { for i in 0...around {
            let a: Float = Float(i) / Float(around) * 2 * Float.pi, s: Float = sin(a), c: Float = cos(a)
            v.append(SCNVector3(p.at.x * s, p.at.y, p.at.x * c)); n.append(SCNVector3(p.up.x * s, p.up.y, p.up.x * c))
            // the top faces the lamp: a little less of it, or the stone burns out
            let less: SIMD4<Float> = SIMD4<Float>(0.24, 0.22, 0.16, 0) * p.up.y
            tone.append(SIMD4<Float>(1, 1, 1, 1) - less)
            let flat: Bool = j < line.count - 2
            uv.append(flat ? CGPoint(x: Double(p.at.x * s / tile), y: Double(p.at.x * c / tile)) : CGPoint(x: Double(Float(i) / Float(around) * times), y: Double(-p.at.y / tile)))
        } }
        let row = Int32(around + 1)
        for j in 0..<Int32(line.count - 1) { for i in 0..<Int32(around) {
            let a: Int32 = j * row + i, b: Int32 = a + row
            idx += [a, b, b + 1, a, b + 1, a + 1]
        } }
        let paint = SCNGeometrySource(data: tone.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: .color, vectorCount: tone.count, usesFloatComponents: true, componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: MemoryLayout<SIMD4<Float>>.stride)
        let g = SCNGeometry(sources: [SCNGeometrySource(vertices: v), SCNGeometrySource(normals: n), SCNGeometrySource(textureCoordinates: uv), paint], elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased; m.metalness.contents = 0.0; m.roughness.contents = 0.95; m.isDoubleSided = true
        m.diffuse.contents = UIImage(named: "Stone") ?? UIColor(red: 0.89, green: 0.855, blue: 0.804, alpha: 1)
        m.diffuse.wrapS = .repeat; m.diffuse.wrapT = .repeat; m.diffuse.mipFilter = .linear; m.diffuse.maxAnisotropy = 8
        m.multiply.contents = Looks.dim
        g.materials = [m]
        return g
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
        let t = Stitching(list, v, n, moving: coarse), k = Self.k
        func source<T>(_ a: [T], _ s: SCNGeometrySource.Semantic, _ c: Int) -> SCNGeometrySource {
            SCNGeometrySource(data: a.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: s, vectorCount: a.count, usesFloatComponents: true, componentsPerVector: c, bytesPerComponent: 4, dataOffset: 0, dataStride: MemoryLayout<T>.stride)
        }
        let e = SCNGeometryElement(data: t.index.withUnsafeBufferPointer { Data(buffer: $0) }, primitiveType: .triangles, primitiveCount: t.index.count / 3, bytesPerIndex: 4)
        let p: [SIMD3<Float>] = t.pos.map { (q: SIMD3<Float>) -> SIMD3<Float> in q * k }
        return SCNGeometry(sources: [source(p, .vertex, 3), source(t.nrm, .normal, 3), source(t.uv, .texcoord, 2), source(t.tone, .color, 4)], elements: [e])
    }

    private func geometry(_ v: [SIMD3<Float>], _ n: [SIMD3<Float>], _ p: StageFrame.Part, inside: Bool = false) -> SCNGeometry {
        func source<T>(_ a: [T], _ s: SCNGeometrySource.Semantic, _ c: Int) -> SCNGeometrySource {
            SCNGeometrySource(data: a.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: s, vectorCount: a.count, usesFloatComponents: true, componentsPerVector: c, bytesPerComponent: 4, dataOffset: 0, dataStride: MemoryLayout<T>.stride)
        }
        var idx = p.index, shade = inside ? p.inner : p.shade
        if inside {
            idx.removeAll(keepingCapacity: true)
            for i in stride(from: 0, to: p.index.count, by: 3) {
                let a = p.index[i], b = p.index[i + 1], c = p.index[i + 2]
                if max(p.depth[Int(a)], p.depth[Int(b)], p.depth[Int(c)]) > StageFrame.Part.least { idx += [a, c, b] }
            }
        }
        // cut pieces lie flat and in full light
        let lit: Float = smooth(open)
        if lit > 0 { for i in shade.indices { shade[i] += (SIMD4<Float>(1, 1, 1, 1) - shade[i]) * lit } }
        let e = SCNGeometryElement(data: idx.withUnsafeBufferPointer { Data(buffer: $0) }, primitiveType: .triangles, primitiveCount: idx.count / 3, bytesPerIndex: 4)
        return SCNGeometry(sources: [source(v, .vertex, 3), source(n, .normal, 3), source(p.uv, .texcoord, 2), source(shade, .color, 4)], elements: [e])
    }

    private func style() {
        var keys = Set(target?.parts.map(\.key) ?? [])
        if target?.pocket != nil {
            keys.insert("pocket")
            cloth("pocket", lining); material("pocket").isDoubleSided = true
            thread("pocket", on: lining.base)
        }
        for p in target?.parts ?? [] {
            switch p.material {
            case .cloth(_, let c):
                cloth(p.key, c == .lining ? lining : outer)
                if !p.stitches.isEmpty { thread(p.key, on: outer.base) }
                material(p.key).isDoubleSided = c == .lining || !p.backed
                if c == .outer { cloth(p.key + "/in", lined ? lining : outer, wrong: !lined) }
            case .zip: plain(p.key, Looks.zip(Ink.mix(outer.base, Ink(0x1E1C1A), 0.35)), mm: CGSize(width: 10, height: 10), rough: 0.75, shiftY: 0.5)
            case .strap:
                if !p.stitches.isEmpty { thread(p.key, on: webbing ? Ink(0xE6DCC6) : outer.base) }
                if webbing { plain(p.key, Looks.webbing, mm: CGSize(width: 8, height: 8), rough: 0.9) } else { cloth(p.key, outer) }
            case .metal: materials[p.key] = Looks.brass
            case .cord: plain(p.key, Looks.cord, mm: CGSize(width: 10, height: 12), rough: 0.9)
            }
        }
        materials = materials.filter { k, _ in keys.contains(Self.part(k)) }
        for (k, n) in nodes { if let m = materials[k] { n.geometry?.materials = [m] } }
    }

    /// Thread that shows on this cloth.
    private func thread(_ key: String, on c: Ink) {
        let m = material(key + "/sew"), light: Bool = c.r * 0.3 + c.g * 0.59 + c.b * 0.11 > 0.7
        m.diffuse.contents = (light ? Ink.mix(c, Ink(0x7A6A50), 0.55) : Ink.mix(c, Ink(0xFFFFFF), 0.72)).ui
        m.roughness.contents = 0.7; m.isDoubleSided = true
        m.multiply.contents = Looks.twist; m.multiply.wrapS = .repeat; m.multiply.wrapT = .clamp; m.multiply.mipFilter = .linear; m.multiply.maxAnisotropy = 8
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
        Looks.cover(m.normal, Looks.weave, Looks.weaveSize)
        // a photo brings its own threads
        if f.photo == nil { Looks.cover(m.multiply, Looks.grain, Looks.weaveSize) } else { m.multiply.contents = Looks.dim }
        m.normal.intensity = f.photo == nil ? 1 : 0.6
        m.roughness.contents = 0.92
    }

    private func plain(_ key: String, _ img: UIImage, mm: CGSize, rough: Double, shiftY: Float = 0) {
        let m = material(key)
        Looks.cover(m.diffuse, img, mm, y: shiftY)
        m.multiply.contents = Looks.dim
        m.roughness.contents = rough
        m.isDoubleSided = true
    }

    // MARK: Tapes

    /// Real tapes laid along the bag, printed in true centimetres or inches.
    private func layTapes(_ f: StageFrame) {
        let s = f.solid, k = Self.k, wide: Float = 22, slope: Float = 0.7071
        guard f.spec.pattern != .sleeve else { tapes.childNodes.forEach { $0.removeFromParentNode() }; return }
        func strip(_ id: DimField, _ a: SIMD3<Float>, _ along: SIMD3<Float>, _ across: SIMD3<Float>, _ up: SIMD3<Float>, _ len: Float) {
            let side: SIMD3<Float> = across * wide
            // a number the end would cut in two is left out: the strip under the lines stays plain there
            let step: Float = inch ? 25.4 : 10, room: Float = inch ? 9 : 4.4
            let last: Float = ((len + room) / step).rounded(.down) * step, stop: Float = last > step && last + room > len ? min(len, last - room) : len
            func at(_ x: Float, _ y: Float) -> SCNVector3 { let q: SIMD3<Float> = (a + along * x + side * y) * k; return SCNVector3(q.x, q.y, q.z) }
            let line: Float = inch ? 0.36 : 0.4
            let p: [SCNVector3] = [at(0, 0), at(stop, 0), at(stop, 1), at(0, 1), at(stop, 1 - line), at(len, 1 - line), at(len, 1), at(stop, 1), at(stop, 0), at(len, 0), at(len, 1 - line), at(stop, 1 - line)]
            let u = CGFloat(len / 1000), v = CGFloat(stop / 1000), l = CGFloat(line)
            let t: [CGPoint] = [CGPoint(x: 0, y: 1), CGPoint(x: v, y: 1), CGPoint(x: v, y: 0), CGPoint(x: 0, y: 0), CGPoint(x: v, y: l), CGPoint(x: u, y: l), CGPoint(x: u, y: 0), CGPoint(x: v, y: 0),
                                CGPoint(x: v, y: l), CGPoint(x: v, y: l), CGPoint(x: v, y: l), CGPoint(x: v, y: l)]
            let g = SCNGeometry(sources: [SCNGeometrySource(vertices: p), SCNGeometrySource(normals: Array(repeating: SCNVector3(up.x, up.y, up.z), count: 12)), SCNGeometrySource(textureCoordinates: t)],
                                elements: [SCNGeometryElement(indices: [0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7, 8, 9, 10, 8, 10, 11] as [Int32], primitiveType: .triangles)])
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

extension Relief.Ground {
    /// The shade as a picture, warm grey on nothing. On a plinth it ends with the stone.
    func picture(within edge: Float? = nil) -> UIImage? {
        let n = Relief.Ground.side
        var px = [UInt8](repeating: 0, count: n * n * 4)
        for i in 0..<(n * n) {
            var a: Float = Float(dark[i]) / 255 * 0.86
            if let e = edge {
                let x: Float = middle.x - reach + (Float(i % n) + 0.5) * 2 * reach / Float(n), z: Float = middle.y - reach + (Float(i / n) + 0.5) * 2 * reach / Float(n)
                a *= min(1, max(0, (e - 5 - (x * x + z * z).squareRoot()) / 14))
            }
            px[i * 4] = UInt8(38 * a); px[i * 4 + 1] = UInt8(30 * a); px[i * 4 + 2] = UInt8(24 * a); px[i * 4 + 3] = UInt8(255 * a)
        }
        guard let bytes = CGDataProvider(data: Data(px) as CFData) else { return nil }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        let i = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info, provider: bytes, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        return i.map { UIImage(cgImage: $0) }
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
    static let bead = solid(Ink(0xB4552D), metal: 0, rough: 0.18)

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

    /// Woven cloth, 12 cm of it, drawn by tools/cloth/make.py: the surface of its threads, and how light and dark they are.
    static let weave = UIImage(named: "ClothSurface") ?? threads, grain = UIImage(named: "ClothGrain") ?? UIImage()
    static let weaveSize = CGSize(width: 120, height: 120)
    /// The middle of `grain`, for everything else in the same light.
    static let dim = UIColor(red: 0.906, green: 0.906, blue: 0.906, alpha: 1)

    /// The turns of a twisted thread, as light as `dim` on top and darker between them.
    static let twist: UIImage = {
        let n = 96
        var px = [UInt8](repeating: 255, count: n * n * 4)
        for y in 0..<n { for x in 0..<n {
            let a: Double = Double(x) / Double(n) * 3 + Double(y) / Double(n) * 1.5
            let off: Double = abs(a - a.rounded(.down) - 0.5) * 2, light: Double = 231 * (1 - 0.4 * off * off * off), i: Int = (y * n + x) * 4
            for c in 0..<3 { px[i + c] = UInt8(light) }
        } }
        let c = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        return UIImage(cgImage: c.makeImage()!)
    }()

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
    /// The front shows the teeth; the back only the tape and the two seams that hold them.
    static func zipTape(_ tape: Ink, back: Bool = false) -> UIImage {
        image(512, 512) { c in
            c.setFillColor(tape.ui.cgColor); c.fill(CGRect(x: 0, y: 0, width: 512, height: 512))
            c.setFillColor(UIColor(white: 1, alpha: 0.07).cgColor)
            for y in stride(from: 6.0, to: 512, by: 14) { c.fill(CGRect(x: 0, y: y, width: 512, height: 5)) }
            c.setFillColor(UIColor(white: 0, alpha: 0.22).cgColor); c.fill(CGRect(x: 0, y: 190, width: 512, height: 132))
            if back {
                c.setFillColor(UIColor(white: 1, alpha: 0.3).cgColor)
                for i in 0..<16 { for y in [CGFloat(206), 298] { c.fill(CGRect(x: CGFloat(i) * 32 + 4, y: y, width: 20, height: 6)) } }
                return
            }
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
        stage.appear(in: v)
        v.scene = stage.scene; v.pointOfView = stage.camera; v.delegate = stage
        v.backgroundColor = .clear; v.isOpaque = false
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 120
        #if DEBUG
        // a test machine without a graphics chip has enough to do with the taps
        if UserDefaults.standard.bool(forKey: "calm") { v.antialiasingMode = .none; v.preferredFramesPerSecond = 8; stage.calm() }
        #endif
        v.isUserInteractionEnabled = touch
        v.rendersContinuously = true
        v.isPlaying = true
        if touch { context.coordinator.hold(v) }
        return v
    }
    func updateUIView(_ v: SCNView, context: Context) {}

}

/// Still pictures of bags, kept on disk.
/// Takes a picture of a scene. The light of the room is worked out by the system on the side; at a first start it can come later than the
/// picture, and then every side away from the lamp would be black. So a white ball in front of the camera tells first whether it is there.
/// A busy phone can also fail to draw at all; the system then hands out a black box. Neither is ever shown: there is no picture, and whoever wants one asks again.
enum Portrait {
    /// `open`: nothing lies behind the subject, so the upper corners have to be clear.
    static func take(_ scene: SCNScene, _ camera: SCNNode, _ size: CGSize, open: Bool) -> UIImage? {
        let r = SCNRenderer(device: nil, options: nil)
        r.scene = scene; r.pointOfView = camera
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased; m.metalness.contents = 0.0; m.roughness.contents = 1.0; m.diffuse.contents = UIColor.white
        m.readsFromDepthBuffer = false
        let shape = SCNSphere(radius: 0.2), ball = SCNNode(geometry: shape), near: Double = camera.camera?.zNear ?? 1
        shape.materials = [m]
        ball.position = SCNVector3(0, 0, -Float(near) - 1); ball.renderingOrder = 100; ball.castsShadow = false
        let lamps: [SCNLight] = scene.rootNode.childNodes(passingTest: { n, _ in n.light != nil }).compactMap { $0.light }, power: [CGFloat] = lamps.map { $0.intensity }
        for l in lamps { l.intensity = 0 }
        camera.addChildNode(ball)
        var lit = false
        for i in 0..<40 {
            if i > 0 { Thread.sleep(forTimeInterval: 0.05) }
            if middle(r.snapshot(atTime: 0, with: CGSize(width: 32, height: 32), antialiasingMode: .none)) > 40 { lit = true; break }
        }
        ball.removeFromParentNode()
        for (l, p) in zip(lamps, power) { l.intensity = p }
        guard lit else { return nil }
        var image: UIImage = r.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
        #if DEBUG
        // -broken 1 plays a phone that cannot draw
        if UserDefaults.standard.bool(forKey: "broken") { image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { c in UIColor.black.setFill(); c.fill(CGRect(x: 0, y: 0, width: 64, height: 64)) } }
        #endif
        return failed(image, open) ? nil : image
    }
    /// Nothing but black, or something black where there should be nothing.
    private static func failed(_ image: UIImage, _ open: Bool) -> Bool {
        guard let cg = image.cgImage else { return true }
        let n = 24
        var px = [UInt8](repeating: 0, count: n * n * 4)
        let drawn: Bool = px.withUnsafeMutableBytes { b in
            guard let c = CGContext(data: b.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.interpolationQuality = .medium
            c.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
            return true
        }
        guard drawn else { return false }
        if open && max(px[3], px[(n - 1) * 4 + 3]) > 128 { return true }
        return !stride(from: 0, to: px.count, by: 4).contains { max(px[$0], px[$0 + 1], px[$0 + 2]) > 6 }
    }
    /// How light the middle of a small picture is, 0 to 255.
    private static func middle(_ image: UIImage) -> Int {
        guard let cg = image.cgImage, let dot = cg.cropping(to: CGRect(x: cg.width / 2, y: cg.height / 2, width: 1, height: 1)) else { return 255 }
        var px: [UInt8] = [0, 0, 0, 0]
        guard let c = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 255 }
        c.draw(dot, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (Int(px[0]) + Int(px[1]) + Int(px[2])) / 3
    }
}

/// Pictures are only drawn while the app is in front: behind other apps the system refuses, and what comes out is black.
final class Awake: @unchecked Sendable {
    private let lock = NSCondition()
    private var on = true
    init() {
        let c = NotificationCenter.default
        c.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { [weak self] _ in self?.set(false) }
        c.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil) { [weak self] _ in self?.set(true) }
    }
    private func set(_ v: Bool) { lock.lock(); on = v; lock.broadcast(); lock.unlock() }
    /// Holds the calling thread until the app is in front. Never on the main thread.
    func wait() { lock.lock(); while !on { lock.wait() }; lock.unlock() }
}

@MainActor @Observable final class Gallery {
    private(set) var images: [String: UIImage] = [:]
    @ObservationIgnored private var asked: Set<String> = []
    nonisolated static let queue = DispatchQueue(label: "gallery", qos: .userInitiated)
    nonisolated private static let quick = DispatchQueue(label: "shelf", qos: .userInitiated)
    nonisolated private static let awake = Awake()
    /// The bags as they come are in the app as finished pictures (tools/store/tiles.py): there at once, whatever the phone is busy with.
    nonisolated private static let shelf: [String: String] = Dictionary(Catalog.all.map { (Gallery.key(Design.fresh($0.id)), "Bag-" + $0.id.rawValue) }, uniquingKeysWith: { a, _ in a })
    nonisolated private static func ready(_ k: String, large: Bool) -> UIImage? {
        guard let name = shelf[k] else { return nil }
        return (large ? UIImage(named: name + "-l") : nil) ?? UIImage(named: name)
    }
    private static let folder: URL = {
        let v = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
        let u = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("bags-\(v)")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    private struct Look: Encodable { var s: BagSpec, o: FabricChoice, l: FabricChoice }
    nonisolated static func key(_ d: Design) -> String {
        let e = JSONEncoder(); e.outputFormatting = .sortedKeys
        let bytes = (try? e.encode(Look(s: d.spec, o: d.outer, l: d.lining))) ?? Data()
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in bytes { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }
        return String(h, radix: 36)
    }

    func picture(_ d: Design, large: Bool = false) -> UIImage? { images[Self.key(d) + (large ? "-l" : "")] ?? images[Self.key(d)] }
    /// For a small spot: made smaller with care, so that fine stripes stay stripes.
    func small(_ d: Design) -> UIImage? { images[Self.key(d) + "-s"] ?? images[Self.key(d)] }
    func load(_ d: Design, large: Bool = false) {
        let k = Self.key(d), name = k + (large ? "-l" : "")
        guard asked.insert(name).inserted else { return }
        let draw: () -> UIImage? = { Self.render(d, side: large ? 1280 : 640) }
        guard Self.shelf[k] != nil else { paint(name, 0, draw); return }
        Self.quick.async {
            let whole = Self.ready(k, large: large)
            if let img = large ? whole?.preparingForDisplay() : whole?.preparingThumbnail(of: CGSize(width: 640, height: 640)) { self.hang(name, img) } else { DispatchQueue.main.async { self.paint(name, 0, draw) } }
        }
    }
    /// The picture for the first page of the pattern, drawn on the spot. Never on the main thread.
    nonisolated static func cover(_ d: Design) -> UIImage? {
        if let img = ready(key(d), large: true) { return img }
        for _ in 0..<4 {
            awake.wait()
            if let img = render(d, side: 900) { return img }
            Thread.sleep(forTimeInterval: 0.4)
        }
        return nil
    }

    /// The moment of a step that says most, as a still from its film.
    func poster(_ d: Design, _ step: String) -> UIImage? { images[Self.key(d) + "-" + step] }
    func loadPoster(_ d: Design, _ step: SewStep, _ bag: BagPattern) {
        let name = Self.key(d) + "-" + step.key
        guard asked.insert(name).inserted else { return }
        paint(name, 0) {
            guard let f = FilmMaker.film(step, bag) else { return nil }
            return FilmStage.portrait(FilmStage.Print(f, d), at: f.poster, size: CGSize(width: 1160, height: 840))
        }
    }

    /// Draws a picture, or finds the one drawn earlier. One that went wrong is tried again a little later, behind the others.
    private func paint(_ k: String, _ round: Int, _ draw: @escaping () -> UIImage?) {
        let file = Self.folder.appendingPathComponent(k + ".png"), awake = Self.awake
        Self.queue.asyncAfter(deadline: .now() + 0.7 * Double(round)) {
            if let old = UIImage(contentsOfFile: file.path)?.preparingForDisplay() { self.hang(k, old); return }
            awake.wait()
            if let new = draw() { self.hang(k, new); try? new.pngData()?.write(to: file); return }
            // given up for now: the next time it is wanted, it starts over
            DispatchQueue.main.async { if round < 6 { self.paint(k, round + 1, draw) } else { self.asked.remove(k) } }
        }
    }
    nonisolated private func hang(_ k: String, _ img: UIImage) {
        let little: UIImage? = k.contains("-") ? nil : img.preparingThumbnail(of: CGSize(width: 144 * img.size.width / max(1, img.size.height), height: 144))
        DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.35)) { self.images[k] = img; if let little { self.images[k + "-s"] = little } } }
    }

    #if DEBUG
    /// The same view, larger and from either side, with the distance of the camera so that several bags can be shown at one scale.
    nonisolated static func large(_ d: Design, side: CGFloat, yaw: Float) -> (UIImage?, Float) {
        let st = BagStage()
        st.margin = 1.2; st.drop = 0; st.air = 1
        st.showNow(d)
        st.look(yaw: yaw, pitch: 0.2, at: true)
        st.step(1.0 / 60, aspect: 1)
        return (Portrait.take(st.scene, st.camera, CGSize(width: side, height: side), open: true), st.camera.position.z / cos(st.camera.eulerAngles.x))
    }
    #endif

    nonisolated static func render(_ d: Design, side: CGFloat) -> UIImage? {
        let st = BagStage()
        st.margin = 1.12; st.drop = 0; st.air = 1
        st.showNow(d)
        st.look(yaw: -0.48, pitch: 0.2, at: true)
        st.step(1.0 / 60, aspect: 1)
        return Portrait.take(st.scene, st.camera, CGSize(width: side, height: side), open: true)
    }
}
