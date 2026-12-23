import Foundation

/// A bag held wrong side out while its seams are pressed and its corners are sewn.
struct Hold {
    let body: BagBody
    /// 1 standing on its base, 0 lying on its back with the base towards the viewer, -1 upside down, 2 lying on its front.
    var stand: (Double) -> Double = { _ in 0 }
    /// Tipped so that the lower corner on the left points sideways, in radians.
    var tilt: (Double) -> Double = { _ in 0 }
    /// Rolled over so that the side on the right comes to lie on top, in radians.
    var roll: (Double) -> Double = { _ in 0 }
    var open: (Double) -> Double
    /// How high and how deep (from the middle) everything that is held is.
    var high: Double, deep: (Double) -> Double
    var fin = 8.0

    init(_ body: BagBody, open: @escaping (Double) -> Double, stand: @escaping (Double) -> Double = { _ in 0 }, tilt: @escaping (Double) -> Double = { _ in 0 }, roll: @escaping (Double) -> Double = { _ in 0 }) {
        self.body = body; self.open = open; self.stand = stand; self.tilt = tilt; self.roll = roll
        high = body.tall
        let c = body.c
        deep = { t in c * sin(open(t) * Double.pi / 2) }
    }

    /// From the bag's own space (base at the bottom, front towards the viewer) to where it is held.
    func callAsFunction(_ v: V3, _ t: Double) -> V3 {
        let d = deep(t), al = -Double.pi / 2 * (1 - stand(t)), ca = cos(al), sa = sin(al), wide = body.wide / 2
        var x = v.x, y: Double = v.y * ca - v.z * sa
        let z: Double = v.y * sa + v.z * ca - high / 2 * sa
        // upside down everything hangs below where the base was
        let under: Double = ca < 0 ? -ca * high : 0
        var up: Double = d * abs(sa) + under + 2 + fin * abs(ca)
        let w = tilt(t)
        if w != 0 {
            let c = cos(w), s = sin(w)
            (x, y) = (x * c + y * s, y * c - x * s)
            up += wide * abs(s)
        }
        let r = roll(t)
        if r != 0 {
            let c = cos(r), s = sin(r)
            (x, y) = (x * c - y * s, x * s + y * c)
            up = d * abs(sa) * abs(c) + (wide + 2) * abs(s) + 2
        }
        return V3(x, y + up, z)
    }
}

extension FilmMaker {
    static let quarter = Double.pi / 2

    // MARK: One corner

    /// The seam across a corner, from fold to fold over the seam in the middle. `right` is the side of the bag as it lies right side out.
    static func boxSeam(_ body: BagBody, _ hosts: [Int], right: Bool, copy: Int = 0, at off: Double = 1) -> [(host: Int, path: [V2])] {
        let k = body.corner, e = 1.5
        if body.kind == .brick {
            // the end of the top and the end of the bottom, both on the same piece
            let w = body.bag.spec.w + 2 * k, half = (body.bag.spec.d - Drafter.zipGap) / 2, h = body.bag.spec.h, far = right != (copy == 1)
            let a: Double = far ? w - k + e : k - e, b: Double = far ? w : 0
            return [(hosts[copy], [V2(a, half + off), V2(b, half + off)]), (hosts[copy], [V2(b, half + h - off), V2(a, half + h - off)])]
        }
        let w = body.bag.spec.w + 2 * k, y = fold(body) + off
        return right ? [(hosts[0], [V2(w - k + e, y), V2(w, y)]), (hosts[1], [V2(0, y), V2(k - e, y)])] : [(hosts[1], [V2(w - k + e, y), V2(w, y)]), (hosts[0], [V2(0, y), V2(k - e, y)])]
    }
    /// The height on the panel where the wall ends and the base begins.
    static func fold(_ body: BagBody) -> Double { body.kind == .wedge ? Box2(body.bag.piece(.panel)!.stitch).maxY - body.c : body.tall }

    /// The middle of that seam, where the two seams meet.
    static func boxPoint(_ r: Reel, _ body: BagBody, _ hosts: [Int], right: Bool, copy: Int = 0, _ t: Double) -> V3 {
        let s = boxSeam(body, hosts, right: right, copy: copy, at: 0)
        return (r.film.sheets[s[0].host].pose(s[0].path[0], t) + r.film.sheets[s[1].host].pose(s[1].path[1], t)) * 0.5
    }

    /// First a pin through both seams, then one towards each end.
    static func boxPins(_ r: Reel, _ body: BagBody, _ hosts: [Int], right: Bool, copy: Int = 0, from: Double, seam: Act) {
        let k = body.corner, s = boxSeam(body, hosts, right: right, copy: copy, at: -1)
        func into(_ i: Int) -> V2 { body.kind == .brick ? V2(0, i == 0 ? -1 : 1) : V2(0, -1) }
        let a = s[0].path, b = s[1].path
        var at: [(host: Int, q: V2, into: V2)] = [(s[0].host, V2.lerp(a[1], a[0], 1 / k), into(0))]
        if k > 26 { at.append((s[0].host, V2.lerp(a[0], a[1], 0.2), into(0))); at.append((s[1].host, V2.lerp(b[1], b[0], 0.2), into(1))) }
        r.pins(at, side: -1, long: min(40, max(20, k * 0.8)), from: from) { i in seam.from + (seam.to - seam.from) * [0.47, 0.06, 0.86][i] }
    }

    private static func close(_ body: BagBody) -> Double { max(body.corner * 1.75, 52) }

    // MARK: Sides and bottom

    /// The seams of a bag that has a base, as far as they are sewn: with a cord they start below the opening.
    static func sideSeams(_ p: CutPiece, _ bag: BagPattern) -> [[V2]] {
        let from: Double = bag.spec.pattern == .drawstring || bag.spec.pattern == .gym ? Drafter.vent - Drafter.casing : -1e6
        return Reel.seams(p, [.side, .bottom]).map { $0.map { V2($0.x, max($0.y, from)) } }
    }

    static func sideBottom(_ bag: BagPattern, _ cloth: Cloth, gap: Double?) -> Film {
        if bag.spec.pattern == .sleeve { return flapSides(bag, cloth, gap: gap) }
        let p = bag.piece(.panel)!, b = p.cutBox, body = BagBody(bag, gap: gap ?? 120), k = body.breaks(.panel), boxed = body.kind == .box, s = bag.spec
        let mid = V2((b.minX + b.maxX) / 2, body.tall / 2), r = Reel(bag, size: max(b.w, b.h)), wide = Box2(p.stitch).maxX, foot = V2(wide / 2, Box2(p.stitch).maxY)
        r.look(-12, 54)
        r.wait(0.35)
        let turn = r.act(2.1), paths = Reel.seams(p, [.side, .bottom]), cutting = gap.map { Reel.opening(paths, at: foot, $0) }
        let seam = r.act(3.3, after: 0.35)
        // outside: laid on its side and pressed. Lining: straight on to the corners.
        let pressing = gap == nil, over = pressing && boxed ? r.act(2.0, after: 0.35) : .never, iron = pressing ? r.act(boxed ? 2.8 : 2.4, after: 0.25) : .never
        let corners = !pressing && boxed
        let rise = corners ? r.act(2.0, after: 0.4) : .never, shut = corners ? r.act(1.5) : .never, down = corners ? r.act(1.3, after: -0.3) : .never
        if corners { r.wait(0.7) }
        let one = corners ? r.act(1.9) : .never, up = corners ? r.act(1.2, after: 0.15) : .never, back = corners ? r.act(1.7, after: 0.1) : .never
        let open: (Double) -> Double = { t in pressing ? over(t) : 0.42 * rise(t) + 0.58 * shut(t) }
        let hold = Hold(body, open: open, stand: { t in rise(t) * (1 - back(t)) }, tilt: { t in 0.72 * rise(t) * (1 - down(t)) }, roll: { t in quarter * over(t) })
        // the iron comes from the top edge; the allowances open just ahead of its point
        let y0 = -p.allow[0] - 20, y1 = foot.y - (boxed ? body.c : 0) - 34
        func at(_ t: Double) -> Double { y0 + (y1 - y0) * iron.steady(t) }
        func spread(_ q: V2, _ t: Double) -> Double {
            if corners { return Ease.smooth((t - rise.from) / 1.2) }
            if t <= iron.from { return 0 }
            if q.y > foot.y { return Ease.smooth((t - iron.to + 0.7) / 0.9) }
            return Ease.smooth((at(t) + 95 - q.y) / 60)
        }
        let tug: (Double) -> BagBody.Pull? = { t in let a = quarter * (1 - down(t) + up(t)); return a > quarter - 1e-4 ? nil : { _, _ in a } }
        func place(_ copy: Int, _ q: V2, _ t: Double) -> V3 {
            let o = open(t), n = q.x < 0 || q.x > wide || q.y > foot.y ? spread(q, t) : (spread(V2(-1, 0), t) > 0 ? 1e-6 : 0)
            return hold(BagBody.inside(body.at(.panel, copy, q, o, slit: gap == nil ? 0 : 9 * o, spread: n, tug: tug(t))), t)
        }
        let low = r.cloth(p.cut, cloth, xs: k.xs, ys: k.ys, splits: corners ? k.splits : []) { q, t in place(1, q, t) }
        let page = Reel.over(mid, top: b.minY, long: b.h, turn, 2.7)
        let top = r.cloth(p.cut, cloth, xs: k.xs, ys: k.ys, splits: corners ? k.splits : []) { q, t in t < turn.to ? page(q, t) : place(0, q, t) }
        if cloth == .outer && bag.steps.contains(where: { $0.key == "strapBaste" }) {
            let sw = Drafter.strapWidth(s.w), h = half(bag), m0 = s.w / 2 + s.d / 2, path = loop(V2(m0 - h, -r.sa), V2(m0 + h, -r.sa), s.extra + 2 * r.sa), total = Reel.long(path)
            for host in [low, top] {
                let sheet = r.film.sheets[host]
                r.sheet(Lattice.rect(V2(0, 0), V2(total, sw)), .strap, .strap, cell: sw / 2, alpha: host == low ? Reel.fadeOut(Act(from: turn.to + 0.1, to: turn.to + 0.2)) : Reel.fadeOut(Act(from: turn.to - 0.5, to: turn.to - 0.2))) { q, t in
                    let g = along(path, q.x), m = g.p + g.n * (q.y - sw / 2)
                    return sheet.pose(m, t) + sheet.up(m, t) * 0.9
                }
            }
        }
        // pins hold the layers while they are sewn
        let runs = cutting?.sewn ?? paths
        r.pins([V2(wide, body.tall * 0.35), V2(wide, body.tall * 0.8), V2(0, body.tall * 0.8), V2(0, body.tall * 0.35)].map { q in (top, q, V2(q.x > 1 ? -1 : 1, 0)) }, side: -1, from: turn.to - 0.1) { i in
            let q = [V2(wide, body.tall * 0.35), V2(wide, body.tall * 0.8), V2(0, body.tall * 0.8), V2(0, body.tall * 0.35)][i]
            return seam.from + (seam.to - seam.from) * max(0.04, share(of: q, in: runs) - 0.03)
        }
        r.sew(runs.map { (top, $0) }, side: -1, act: seam)
        if let left = cutting?.left { gapMarks(r, top, left, -1, from: seam.to - 0.5) }
        r.look(14, 48, at: turn.to - 0.2)
        if pressing {
            let host = r.film.sheets[top]
            if boxed {
                r.look(-36, 36, at: over.from + 0.1)
                r.look(-24, 42, at: iron.from + 0.6)
            } else {
                r.look(-20, 46, at: iron.from - 0.3)
            }
            r.prop(.iron, alpha: { Ease.smooth(($0 - iron.from + 0.25) / 0.4) * (1 - Ease.smooth(($0 - iron.to + 0.1) / 0.5)) }) { t in
                let e = V2(boxed ? 0 : 4, at(t)), v = host.pose(e, t), high = 70 * (1 - Ease.smooth((t - iron.from + 0.25) / 0.7)) + 80 * Ease.smooth((t - iron.to + 0.25) / 0.7)
                return (V3(v.x, v.y + 2.4 + high, v.z), V3(0, 1, 0), V3(0, 0, 1))
            }
        } else if corners {
            let near = close(body), hosts = [top, low]
            r.zoom(-74, 20, near * 1.25, at: rise.from + 0.3) { t in boxPoint(r, body, hosts, right: true, t) }
            r.zoom(-82, 44, near, at: down.from + 0.1) { t in boxPoint(r, body, hosts, right: true, t) + V3(body.c * 0.55, 0, 0) }
            r.fine = min(r.size, max(body.c * 3.4, 150))
            boxPins(r, body, hosts, right: true, from: down.to, seam: one)
            r.sew(boxSeam(body, hosts, right: true), side: -1, act: one)
            // the other corner goes the same way at the same time, out of the picture
            r.sew(boxSeam(body, hosts, right: false), side: -1, tool: .none, act: one)
            r.look(-16, 34, at: up.from + 0.4)
            r.clock = back.to
            r.zoom(-10, 26, (gap ?? 120) * 0.95, at: back.to - 0.2) { t in hold(V3(0, 0, 0), t) }
            r.wait(1.0)
        } else if gap != nil, let left = cutting?.left, left.count > 1 {
            r.zoom(-8, 40, (gap ?? 120) * 0.95, at: seam.to - 0.1) { _ in V3(0, 0, foot.y - mid.y) }
            r.wait(0.8)
        }
        return r.finish(hold: 1.3, poster: turn.from + 1.25)
    }

    /// How far along the runs a point lies, 0...1.
    static func share(of q: V2, in runs: [[V2]]) -> Double {
        var run = 0.0, best = (d: Double.infinity, s: 0.0)
        for p in runs { for (a, b) in zip(p, p.dropFirst()) {
            let l = (b - a).length
            if l < 1e-6 { continue }
            let f = min(1, max(0, ((q.x - a.x) * (b.x - a.x) + (q.y - a.y) * (b.y - a.y)) / (l * l))), d = (V2.lerp(a, b, f) - q).length
            if d < best.d { best = (d, run + f * l) }
            run += l
        } }
        return best.s / max(run, 1)
    }

    // MARK: Boxed corners

    /// The lower corners: opened, pulled flat so the side seam lies on the bottom seam, sewn straight across.
    static func boxCorners(_ bag: BagPattern) -> Film {
        let p = bag.piece(.panel)!, b = p.cutBox, body = BagBody(bag), k = body.breaks(.panel), r = Reel(bag, size: max(b.w, b.h)), c = body.c
        r.fine = min(r.size, max(c * 3.4, 150))
        r.look(-14, 50)
        r.wait(0.5)
        let rise = r.act(2.2), shut = r.act(2.0), down = r.act(1.5, after: -0.35)
        let pinned = r.clock + 0.05
        r.wait(0.75)
        let one = r.act(2.2), up = r.act(1.4, after: 0.2)
        let turn = r.act(1.3, after: 0.2), two = r.act(1.4, after: 0.45), lift = r.act(1.3, after: 0.15), back = r.act(1.7, after: 0.1)
        let open: (Double) -> Double = { t in 0.42 * rise(t) + 0.58 * shut(t) }
        let hold = Hold(body, open: open, stand: { t in rise(t) * (1 - back(t)) }, tilt: { t in 0.72 * rise(t) * (1 - down(t)) })
        let tug: (Double) -> BagBody.Pull = { t in
            let a = quarter * (1 - down(t) + up(t)), b = quarter * (1 - turn(t) + lift(t))
            return { side, _ in side > 0 ? a : b }
        }
        let hosts = [0, 1].map { copy in
            r.cloth(p.cut, .outer, xs: k.xs, ys: k.ys, cell: max(6, r.size / 32), splits: k.splits) { q, t in hold(BagBody.inside(body.at(.panel, copy, q, open(t), spread: 1, tug: tug(t))), t) }
        }
        let sewn = sideSeams(p, bag)
        r.before(sewn.map { (hosts[0], $0) } + sewn.map { (hosts[1], $0) }, side: -1)
        let near = close(body)
        r.zoom(-74, 20, near * 1.25, at: rise.from + 0.35) { t in boxPoint(r, body, hosts, right: true, t) }
        r.zoom(-84, 44, near, at: down.from + 0.1) { t in boxPoint(r, body, hosts, right: true, t) + V3(c * 0.55, 0, 0) }
        boxPins(r, body, hosts, right: true, from: pinned, seam: one)
        r.sew(boxSeam(body, hosts, right: true), side: -1, act: one)
        r.zoom(-48, 26, near * 1.35, at: one.to - 0.1) { t in boxPoint(r, body, hosts, right: true, t) + V3(c * 0.4, c * 0.4, 0) }
        r.zoom(80, 42, near * 1.1, at: turn.from - 0.75) { t in boxPoint(r, body, hosts, right: false, t) + V3(-c * 0.5, 0, 0) }
        boxPins(r, body, hosts, right: false, from: turn.to - 0.1, seam: two)
        r.sew(boxSeam(body, hosts, right: false), side: -1, act: two)
        r.look(-24, 34, at: lift.to - 0.5)
        return r.finish(hold: 1.8, poster: one.from + 1.3)
    }

    /// Outside and lining hang together at the zip: first the corners of one, then all turned upside down for the other.
    static func boxBoth(_ bag: BagPattern) -> Film {
        let p = bag.piece(.panel)!, body = BagBody(bag, gap: 80), box = Box2(p.stitch), c = body.c, w = box.w, r = Reel(bag, size: max(w, box.maxY * 1.6))
        r.fine = min(r.size, max(c * 3.4, 130))
        r.look(-16, 48)
        r.wait(0.5)
        let rise = r.act(2.1), shut = r.act(1.8), down = r.act(1.3, after: -0.3)
        let pinned = r.clock + 0.05
        r.wait(0.7)
        let one = r.act(1.8), up = r.act(1.1, after: 0.15), turn = r.act(1.0, after: 0.2), two = r.act(1.2, after: 0.6), lift = r.act(1.0, after: 0.1)
        let flip = r.act(1.9, after: 0.1), press = r.act(1.1, after: 0.1), three = r.act(1.4, after: 0.4), free = r.act(1.0, after: 0.1), back = r.act(1.7, after: 0.1)
        let open: (Double) -> Double = { t in 0.42 * rise(t) + 0.58 * shut(t) }
        func rim(_ t: Double) -> Double { body.at(.panel, 0, V2(w / 2, 0), open(t)).y + 6 }
        var hold = Hold(body, open: open, stand: { t in rise(t) - 2 * flip(t) + back(t) }, tilt: { t in 0.72 * rise(t) * (1 - down(t)) })
        hold.high = 2 * rim(1e4)
        let held = hold
        let spread: (Double) -> Double = { t in max(1e-6, Ease.smooth((t - rise.from) / 1.2)) }
        let outer: (Double) -> BagBody.Pull = { t in
            let a = quarter * (1 - down(t) + up(t)), b = quarter * (1 - turn(t) + lift(t))
            return { side, _ in side > 0 ? a : b }
        }
        let inner: (Double) -> BagBody.Pull = { t in let a = quarter * (1 - press(t) + free(t)); return { _, _ in a } }
        let k = body.breaks(.panel), cell = max(6, r.size / 32)
        let out = [0, 1].map { copy in
            r.cloth(p.cut, .outer, xs: k.xs, ys: k.ys, cell: cell, splits: k.splits) { q, t in held(BagBody.inside(body.at(.panel, copy, q, open(t), spread: spread(t), tug: outer(t))), t) }
        }
        let lin = [0, 1].map { copy in
            r.cloth(p.cut, .lining, xs: k.xs, ys: k.ys, cell: cell, splits: k.splits) { q, t in
                let v = body.at(.panel, copy, q, open(t), slit: 7 * open(t), spread: spread(t), tug: inner(t))
                return held(V3(-v.x, 2 * rim(t) - v.y, -v.z), t)
            }
        }
        r.sheet(Lattice.rect(V2(-w / 2, -6), V2(w / 2, 6)), .zip, .zip, cell: 12) { q, t in held(V3(-q.x, rim(t) + q.y * (0.4 + 0.6 * (1 - open(t))), q.y * 0.6), t) }
        let sides = Reel.seams(p, [.side]), foot = Reel.seams(p, [.bottom]), gap = Reel.opening(foot, at: V2(w / 2, box.maxY), 80)
        for h in out { r.before((sides + foot).map { (h, $0) }, side: -1) }
        for h in lin { r.before((sides + gap.sewn).map { (h, $0) }, side: -1) }
        gapMarks(r, lin[0], gap.left, -1, from: -3)
        let near = close(body)
        r.zoom(-74, 20, near * 1.25, at: rise.from + 0.3) { t in boxPoint(r, body, out, right: true, t) }
        r.zoom(-84, 42, near, at: down.from + 0.1) { t in boxPoint(r, body, out, right: true, t) + V3(c * 0.5, 0, 0) }
        boxPins(r, body, out, right: true, from: pinned, seam: one)
        r.sew(boxSeam(body, out, right: true), side: -1, act: one)
        r.look(-4, 34, at: one.to - 0.05)
        r.zoom(80, 40, near * 1.15, at: turn.from - 0.3) { t in boxPoint(r, body, out, right: false, t) + V3(-c * 0.4, 0, 0) }
        r.sew(boxSeam(body, out, right: false), side: -1, act: two)
        r.look(-30, 24, at: flip.from - 0.2)
        // upside down the lining stands on the table; both its corners at once
        r.zoom(-76, 40, near * 1.15, at: press.from - 0.5) { t in boxPoint(r, body, lin, right: true, t) + V3(c * 0.4, 0, 0) }
        r.sew(boxSeam(body, lin, right: true), side: -1, act: three)
        r.sew(boxSeam(body, lin, right: false), side: -1, tool: .none, act: three)
        r.look(-26, 36, at: free.to - 0.4)
        return r.finish(hold: 1.6, poster: one.from + 1.1)
    }

    /// The pouch that opens like a box: four corners outside, four in the lining, each pulled flat and sewn across.
    static func boxAll(_ bag: BagPattern) -> Film {
        let p = bag.piece(.panel)!, s = bag.spec, body = BagBody(bag, gap: 100), k = body.breaks(.panel), box = Box2(p.stitch), e = s.h / 2, r = Reel(bag, size: max(box.w, s.h + s.d))
        r.fine = min(r.size, max(e * 3.4, 120))
        r.look(-24, 36)
        r.wait(0.5)
        let rise = r.act(2.3), shut = r.act(1.8), down = r.act(1.3, after: -0.3)
        let pinned = r.clock + 0.05
        r.wait(0.7)
        let one = r.act(1.8), up = r.act(1.1, after: 0.15)
        let next = r.act(1.0, after: 0.45), two = r.act(1.3, after: 0.4), free = r.act(0.9, after: 0.1)
        let flip = r.act(1.9, after: 0.1), last = r.act(1.0, after: 0.05), three = r.act(1.3, after: 0.4), done = r.act(0.9, after: 0.1), back = r.act(1.8, after: 0.1)
        let open: (Double) -> Double = { t in 0.42 * rise(t) + 0.58 * shut(t) }
        /// Height of the zip: the top of the outside and the bottom of the lining.
        func top(_ t: Double) -> Double { 2 * e * sin(open(t) * quarter) + 1.5 }
        // lying on its front, then on its back
        var hold = Hold(body, open: open, stand: { t in 1 + rise(t) - 2 * flip(t) + back(t) }, tilt: { t in 0.72 * rise(t) * (1 - down(t)) })
        hold.high = 2 * top(1e4) + 3
        hold.deep = { t in Ease.mix(s.d / 2 + e, s.d / 2, open(t)) * Ease.smooth(rise.raw(t) * 2) }
        hold.fin = 2
        let held = hold
        let outer: (Double) -> BagBody.Pull = { t in
            let a = quarter * (1 - down(t) + up(t)), b = quarter * (1 - next(t) + free(t)), c = quarter * (1 - last(t) + done(t))
            return { side, copy in copy == 1 ? c : (side > 0 ? a : b) }
        }
        let inner: (Double) -> BagBody.Pull = { t in
            let b = quarter * (1 - next(t) + free(t)), c = quarter * (1 - last(t) + done(t))
            return { _, copy in copy == 1 ? b : c }
        }
        let cell = max(5, r.size / 32), ends = Reel.seams(p, [.end])
        let out = [0, 1].map { copy in
            r.cloth(p.cut, .outer, xs: k.xs, ys: k.ys, cell: cell, splits: k.splits) { q, t in held(BagBody.inside(body.at(.panel, copy, q, open(t), spread: 1, tug: outer(t))), t) }
        }
        let lin = [0, 1].map { copy in
            r.cloth(p.cut, .lining, xs: k.xs, ys: k.ys, cell: cell, splits: k.splits) { q, t in
                let v = BagBody.inside(body.at(.panel, copy, q, open(t), slit: 6 * open(t), spread: 1, tug: inner(t)))
                return held(V3(v.x, 2 * top(t) + 3 - v.y, -v.z), t)
            }
        }
        r.sheet(Lattice.rect(V2(-s.w / 2, -6), V2(s.w / 2, 6)), .zip, .zip, cell: 10) { q, t in held(V3(-q.x, top(t) + 1.5, q.y), t) }
        for h in out + lin { r.before(ends.map { (h, $0) }, side: -1) }
        r.before(out.map { ($0, [V2(0, box.maxY - 0.5), V2(box.w, box.maxY - 0.5)]) }, side: -1)
        let near = close(body)
        r.zoom(-74, 20, near * 1.25, at: rise.from + 0.35) { t in boxPoint(r, body, out, right: true, t) }
        r.zoom(-84, 42, near, at: down.from + 0.1) { t in boxPoint(r, body, out, right: true, t) + V3(e * 0.5, 0, 0) }
        boxPins(r, body, out, right: true, from: pinned, seam: one)
        r.sew(boxSeam(body, out, right: true), side: -1, act: one)
        // the other corners that lie on the table: outside and lining side by side
        r.look(52, 40, at: next.from - 0.6)
        r.sew(boxSeam(body, out, right: false), side: -1, act: two)
        for right in [true, false] { r.sew(boxSeam(body, lin, right: right, copy: 1), side: -1, tool: right ? .none : .needle, act: two) }
        r.look(-48, 40, at: flip.from + 0.2)
        for right in [true, false] {
            r.sew(boxSeam(body, out, right: right, copy: 1), side: -1, tool: right ? .needle : .none, act: three)
            r.sew(boxSeam(body, lin, right: right), side: -1, tool: right ? .needle : .none, act: three)
        }
        r.look(-28, 26, at: done.to - 0.3)
        return r.finish(hold: 1.8, poster: one.from + 1.1)
    }
}
