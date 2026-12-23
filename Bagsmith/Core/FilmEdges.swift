import Foundation

/// A bag standing wrong side out with its opening up. Its top edge is folded twice onto the wrong side, which now is outside.
final class Brim {
    let r: Reel, first: Double, second: Double
    private(set) var body: BagBody
    /// The two folds of the front and of the back.
    let folds: [(one: Act, two: Act)]
    /// How far the hem lies from the wall: more when straps go in between.
    let gap: Double
    /// How far down the sides are left open.
    var vent = 0.0
    /// Moves the whole bag.
    var world: (V3, Double) -> V3 = { v, _ in v }
    /// What lay outside lies inside once the bag has been turned: 1 before, -1 after, for a height on the bag.
    var side: (Double, Double) -> Double = { _, _ in 1 }

    init(_ r: Reel, first: Double, second: Double, gap: Double, folds: [(one: Act, two: Act)]) {
        self.r = r; body = BagBody(r.bag); self.first = first; self.second = second; self.gap = gap; self.folds = folds
        body.apart = 0
    }
    var tall: Double { body.tall }

    /// A point of a side piece, `out` millimetres away from its wrong side.
    func wall(_ id: PieceID, _ copy: Int, _ q: V2, _ out: Double) -> V3 {
        var v = BagBody.inside(body.at(id, copy, q, 1))
        // above the notches the sides are open: front and back stand a little apart
        if vent > 0, q.y < vent {
            let w = Box2(r.piece(id).stitch).maxX, near = 1 - Ease.smooth(min(q.x, w - q.x) / 45)
            v.z += (copy == 0 ? 6 : -6) * near * Ease.smooth(1 - max(0, q.y) / vent)
        }
        return out == 0 ? v : body.shrink(v, -out)
    }
    func pose(_ id: PieceID, _ copy: Int, _ q: V2, _ t: Double) -> V3 {
        if q.y >= 0 || id == .base { return world(wall(id, copy, q, 0), t) }
        // height above the finished edge, and distance from the wall
        let f = folds[min(copy, folds.count - 1)]
        let a = Crease(at: V2(0, second), to: V2(0, 1), act: f.one, gap: 1.5, soft: 5)(V3(0, 0, -q.y), t)
        let b = Crease(at: V2(0, 0), to: V2(0, 1), act: f.two, gap: gap, soft: 10)(a, t)
        let rim = wall(id, copy, V2(q.x, 0), b.y * side(tall + min(0, b.z), t))
        return world(V3(rim.x, rim.y + b.z, rim.z), t)
    }

    /// Everything but the base with its hem; returns the sheets in the order of `body.parts`.
    func build(cell: Double? = nil) -> [Int] {
        let sa = first + second
        return body.parts.map { part in
            let p = r.piece(part.id), k = body.breaks(part.id)
            let line = part.id == .base ? p.stitch : p.stitch.map { V2($0.x, $0.y < 0.01 ? -sa : $0.y) }
            return r.cloth(line, .outer, xs: k.xs, ys: k.ys + (part.id == .base ? [] : [-second, -second / 2, -5, 0]), cell: cell, splits: k.splits) { q, t in self.pose(part.id, part.copy, q, t) }
        }
    }

    /// Along the lower fold of the hem, once around or one side after the other. Drawn on the face that shows.
    func seam(_ hosts: [Int], _ y: Double) -> [(host: Int, path: [V2])] {
        FilmMaker.rim(body, hosts, y).map { ($0.host, $0.path) }
    }

    /// Turning right side out through the top. `up` is how much hangs above the edge.
    func turning(_ pull: Act, _ over: Act, up: Double = 0) -> (V3, Double) -> V3 {
        let h = tall, sock = Sock(fold: { t in -24 + (h + 48) * pull(t) }, necks: [], shrink: { self.body.shrink($0, 4) }, clear: 3)
        side = { y, t in 1 - 2 * Ease.smooth((-24 + (h + 48) * pull(t) - min(y, h)) / 16 + 0.5) }
        return { v, t in
            if pull.raw(t) <= 0 { return v }
            let f = -24 + (h + 48) * pull(t), g = sock(v, t), high = up * Ease.smooth((f - h * 0.55) / (h * 0.5)) * (1 - over(t))
            let y = g.y - f - 25 * Ease.smooth((f - h + 20) / 44), a = Double.pi * over(t), c = cos(a), s = sin(a), dy = y - h / 2
            return V3(g.x * c - dy * s, h / 2 + g.x * s + dy * c + high + sin(a) * max(0, self.body.wide - h) * 0.5, g.z)
        }
    }
}

extension FilmMaker {
    // MARK: Hems on the finished bag

    /// Folded twice all round, the strap ends pushed under it, stitched once around.
    static func hemTop(_ bag: BagPattern) -> Film {
        let probe = BagBody(bag), r = Reel(bag, size: max(probe.wide + bag.spec.d, probe.tall * 1.2)), drum = probe.kind == .drum
        r.fine = min(r.size, 260)
        r.look(-24, 30)
        r.wait(0.5)
        let one = r.act(1.6), two = r.act(1.7, after: 0.25), slide = r.act(1.5, after: 0.25), pinned = r.clock
        r.wait(0.6)
        let seam = r.act(5.2)
        let rim = Brim(r, first: 10, second: 30, gap: 5.0, folds: [(one, two)]), hosts = rim.build()
        let straps = hemStraps(r, rim, come: slide, lift: .never)
        let sheets = straps.map { r.film.sheets[$0] }
        // pins hold the strap ends under the hem
        let runs = rim.seam(hosts, -27), ends = strapEnds(rim)
        r.pins(ends.map { e in (hosts[e.host], V2(e.x, -30), V2(0, 1)) }, side: 1, long: 30, from: pinned) { i in
            seam.from + (seam.to - seam.from) * max(0.03, sharing(runs, hosts[ends[i].host], V2(ends[i].x, -27)) - 0.02)
        }
        r.sew(runs, side: 1, act: seam)
        let close = max(70, min(r.size * 0.3, 110)), front = V3(0, rim.tall - 10, drum ? probe.wide / 2 : bag.spec.d / 2)
        r.zoom(-34, 30, close, at: one.from - 0.35) { _ in front + V3(-min(probe.wide * 0.2, 60), 0, 0) }
        let e0 = sheets[0], back = Box2(e0.flat).maxY / 2
        r.zoom(drum ? -70 : -28, 24, close * 1.05, at: slide.from - 0.3) { t in e0.pose(V2(6, back), max(t, slide.to)) + V3(0, -14, 0) }
        r.zoom(-24, 26, max(probe.wide, bag.spec.d) * 0.62 + 20, at: seam.from - 0.5, spin: { t in 340 * seam.steady(t) }) { _ in V3(0, rim.tall - 30, 0) }
        r.look(-24, 26, at: seam.to + 0.05)
        return r.finish(hold: 2.2, poster: slide.from + 0.9)
    }

    /// Where along a run of seams a point on one sheet lies, 0...1.
    static func sharing(_ runs: [(host: Int, path: [V2])], _ host: Int, _ q: V2) -> Double {
        let total = runs.reduce(0) { $0 + Reel.long($1.path) }
        var before = 0.0
        for r in runs {
            let l = Reel.long(r.path), lo = min(r.path[0].x, r.path[r.path.count - 1].x), hi = max(r.path[0].x, r.path[r.path.count - 1].x)
            if r.host == host, q.x >= lo - 1, q.x <= hi + 1 { return (before + share(of: q, in: [r.path]) * l) / total }
            before += l
        }
        return 0
    }

    /// The places on the top edge where strap ends go in: side piece and position.
    private static func strapEnds(_ rim: Brim) -> [(host: Int, x: Double)] {
        let bag = rim.r.bag, parts = rim.body.parts
        if rim.body.kind == .drum {
            let len = Box2(bag.piece(.side)!.stitch).maxX
            return parts.count == 3 ? [(0, 2), (0, len - 2)] : [(0, 2), (0, len / 2)]
        }
        let mid = Box2(bag.piece(.panel)!.stitch).w / 2, h = half(bag)
        return [0, 1].flatMap { [($0, mid - h), ($0, mid + h)] }
    }

    /// Straps whose ends lie under the hem, against the wrong side. `come` pushes them in from below, `lift` folds them up over the hem.
    /// Each strap is one sheet; x runs along it.
    static func hemStraps(_ r: Reel, _ rim: Brim, come: Act, lift: Act) -> [Int] {
        let bag = r.bag, s = bag.spec, drum = rim.body.kind == .drum, sw = Drafter.strapWidth(drum ? max(s.w, 260) : s.w), hem = rim.second, h = rim.tall
        let seen = come.to < 0 ? Reel.shown : Reel.fadeIn(Act(from: come.from, to: come.from + 0.4)), under = 2.2, over = rim.gap + 2.6
        if drum {
            // both ends at opposite sides; the loop hangs in front, then stands up as an arch
            let rad = s.w / 2, around = Double.pi * rad, total = min(s.extra + 60, around * 0.9 + h * 1.3), low = loop(V2(0, 0), V2(around, 0), total), full = Reel.long(low)
            let arch = loop(V2(-rad - over, 0), V2(rad + over, 0), max(total - 2 * hem, 3 * rad)), long = Reel.long(arch)
            return [r.sheet(Lattice.rect(V2(0, 0), V2(full, sw)), .strap, .strap, xs: [hem, full - hem], cell: sw / 2, alpha: seen) { q, t in
                let g = along(low, q.x), m = g.p + g.n * (q.y - sw / 2), a = m.x / around * Double.pi - Double.pi / 2
                let lost = 1 - come(t), out: Double = under + 5 * Ease.smooth((m.y - hem) / 10) + 30 * lost
                let y0 = h - m.y, far = rad + out * rim.side(y0, t), hang = V3(sin(a) * far, y0 - lost * h * 0.35, cos(a) * far), e = lift(t)
                if e <= 0 { return rim.world(hang, t) }
                let left = q.x < full / 2, d = left ? q.x : full - q.x
                if d <= hem { return rim.world(hang, t) }
                // beyond the hem it turns up; the arch and the hanging loop have the same length
                let k = along(arch, min(long, max(0, (q.x - hem) / (full - 2 * hem) * long))), high = h - hem + k.p.y
                let near = 1 - Ease.smooth(k.p.y / 90), up = V3(k.p.x + (left ? -1 : 1) * over * (rim.side(high, t) - 1) * near, high, sw / 2 - q.y)
                let bump = sin(Double.pi * e) * min(1, (d - hem) / 60)
                return rim.world(V3.lerp(hang, up, e) + V3((left ? -1 : 1) * bump * 26, 0, bump * rad * 0.9), t)
            }]
        }
        let mid = Box2(bag.piece(.panel)!.stitch).w / 2, w = half(bag), total = min(s.extra + 60, h * 2.6), path = loop(V2(mid - w, 1.5), V2(mid + w, 1.5), total), full = Reel.long(path), id = PieceID.panel
        return [0, 1].map { copy in
            let way: Double = copy == 0 ? 1 : -1, z = abs(rim.wall(id, copy, V2(mid, 5), 0).z)
            return r.sheet(Lattice.rect(V2(0, 0), V2(full, sw)), .strap, .strap, xs: [hem, full - hem], cell: sw / 2, alpha: seen) { q, t in
                let g = along(path, q.x), m = g.p + g.n * (q.y - sw / 2), lost = 1 - come(t), e = lift(t)
                // on the wrong side everything is mirrored
                let x = way * (mid - m.x)
                if e <= 0 || m.y <= hem {
                    let out: Double = under + 3 * Ease.smooth((m.y - hem) / 10)
                    return rim.world(V3(x, h - m.y - lost * h * 0.35, way * (z + out * rim.side(h - m.y, t) + 26 * lost)), t)
                }
                let d = m.y - hem, a = Double.pi * e, base = under + 3 * Ease.smooth(d / 10) * (1 - e) + (over - under) * e * Ease.smooth(d / 5)
                let y = h - hem - cos(a) * d
                return rim.world(V3(x, y, way * (z + base * rim.side(y, t) + sin(a) * d)), t)
            }
        }
    }

    /// Straps folded up over the hem and held with a square and a cross; then the bag is turned right side out.
    static func strapCross(_ bag: BagPattern) -> Film {
        let probe = BagBody(bag), r = Reel(bag, size: max(probe.wide + bag.spec.d, probe.tall * 1.3)), drum = probe.kind == .drum, s = bag.spec
        r.fine = 190
        r.look(-24, 26)
        r.wait(0.6)
        let lift = r.act(2.4), rim = Brim(r, first: 10, second: 30, gap: 5.0, folds: [(.done, .done)])
        let hosts = rim.build()
        r.before(rim.seam(hosts, -27), side: 1)
        let straps = hemStraps(r, rim, come: .done, lift: lift), sw = Drafter.strapWidth(drum ? max(s.w, 260) : s.w)
        // the strap crosses the hem between 30 and 60 mm from its end
        let a = 33.0, b = 57.0, u = 2.5, v = sw - 2.5
        func box(_ strap: Int, _ flip: Bool) -> [(host: Int, path: [V2])] {
            let total = Box2(r.film.sheets[strap].flat).maxX
            func q(_ x: Double, _ y: Double) -> V2 { V2(flip ? total - x : x, y) }
            return [(strap, [q(a, u), q(b, u), q(b, v), q(a, v), q(a, u), q(b, v)]), (strap, [q(b, u), q(a, v)])]
        }
        func spot(_ strap: Int, _ flip: Bool) -> (Double) -> V3 {
            let sheet = r.film.sheets[strap], total = Box2(sheet.flat).maxX
            return { t in sheet.pose(V2(flip ? total - 45 : 45, sw / 2), max(t, lift.to)) }
        }
        func side(_ strap: Int, _ flip: Bool) -> Double {
            // the face that points away from the bag
            let sheet = r.film.sheets[strap], total = Box2(sheet.flat).maxX, q = V2(flip ? total - 45 : 45, sw / 2), n = sheet.up(q, lift.to), p = sheet.pose(q, lift.to)
            return (drum ? n.x * p.x : n.z * p.z) > 0 ? 1 : -1
        }
        let first = straps[0]
        r.zoom(drum ? -72 : -14, 18, 62, at: r.clock - 0.5, on: spot(first, false))
        r.wait(0.45)
        r.sew(box(first, false), side: side(first, false), time: 2.4)
        r.zoom(drum ? 72 : 14, 18, 62, at: r.clock - 0.1, on: spot(first, true))
        r.wait(0.95)
        let last = r.sew(box(first, true), side: side(first, true), time: 1.7)
        if straps.count > 1 { for f in [false, true] { r.sew(box(straps[1], f), side: side(straps[1], f), tool: .none, act: last) } }
        // turned right side out; the straps come along and stand up in the end
        let pull = r.act(3.0, after: 0.5), over = r.act(1.9, after: 0.1)
        let sheet = r.film.sheets[first], reach = Box2(sheet.flat).maxX, tip = sheet.pose(V2(reach / 2, sw / 2), pull.from).y - rim.tall + 12
        let move = rim.turning(pull, over, up: max(0, tip))
        rim.world = { v, t in
            if pull.raw(t) <= 0 { return v }
            let h = rim.tall
            if v.y <= h { return move(v, t) }
            // what stands above the edge follows the direction in which the edge points
            let f = V3(v.x, h, v.z), k = move(f, t), d = (k - move(f - V3(0, 5, 0), t)).unit
            // a single strap over the middle is laid aside while the bag comes through
            let u = pull.raw(t), a: Double = drum ? 1.4 * Ease.smooth(u * 4) * (1 - Ease.smooth((u - 0.62) / 0.38)) : 0
            return k + d * ((v.y - h) * cos(a)) + V3(0, 0, (v.y - h) * sin(a))
        }
        r.look(-22, 22, at: pull.from - 0.4)
        return r.finish(hold: 1.8, poster: lift.from + 1.5)
    }

    /// The channel for the cord: front and back are folded and stitched one after the other, the sides stay open. Then the bag is turned.
    static func casing(_ bag: BagPattern) -> Film {
        let probe = BagBody(bag), r = Reel(bag, size: max(probe.wide + bag.spec.d, probe.tall * 1.15)), w = Box2(bag.piece(.panel)!.stitch).w, s = bag.spec
        r.fine = min(r.size, 260)
        r.look(-24, 30)
        r.wait(0.5)
        let one = r.act(1.5), two = r.act(1.6, after: 0.2), pinned = r.clock
        r.wait(0.55)
        let seam = r.act(2.6), three = r.act(1.1, after: 0.9), four = r.act(1.1, after: 0.05), last = r.act(1.8, after: 0.25), show = r.clock
        r.wait(1.3)
        let pull = r.act(2.8, after: 0.3), over = r.act(1.7, after: 0.1)
        let rim = Brim(r, first: 10, second: 25, gap: 4.5, folds: [(one, two), (three, four)])
        rim.vent = Drafter.vent - Drafter.casing
        let hosts = rim.build()
        rim.world = rim.turning(pull, over)
        r.pins([0.8, 0.5, 0.2].map { (hosts[0], V2(w * $0, -25), V2(0, 1)) }, side: 1, long: 28, from: pinned) { i in seam.from + (seam.to - seam.from) * [0.17, 0.47, 0.77][i] }
        r.sew([(hosts[0], [V2(w - 2, -22), V2(2, -22)])], side: 1, act: seam)
        r.sew([(hosts[1], [V2(w - 2, -22), V2(2, -22)])], side: 1, act: last)
        let h = rim.tall, z = max(s.d / 2, 8), near = max(70, min(r.size * 0.3, 110))
        r.zoom(-34, 30, near, at: one.from - 0.35) { _ in V3(-w * 0.2, h - 8, z) }
        r.zoom(-20, 26, near * 1.1, at: seam.from - 0.5, on: { t in V3((seam.steady(t) - 0.5) * w * 0.7, h - 12, z) })
        r.look(152, 30, at: three.from - 0.75)
        // the open end of the channel, where the cord goes in
        r.zoom(248, 20, 48, at: show - 0.1) { _ in V3(-s.w / 2, h - 14, 0) }
        r.look(336, 26, at: pull.from - 0.1)
        return r.finish(hold: 1.7, poster: two.from + 0.75)
    }

    // MARK: Zigzag

    /// Both panels side by side, right side up, the edges zigzagged one after the other.
    static func neatenFirst(_ bag: BagPattern) -> Film {
        let p = bag.piece(.panel)!, b = p.cutBox, c = V2((b.minX + b.maxX) / 2, (b.minY + b.maxY) / 2), gap = 30.0, r = Reel(bag, size: max(2 * b.w + gap, b.h))
        r.fine = min(r.size, 330)
        r.look(-10, 56)
        r.wait(0.5)
        let hosts = [-1.0, 1.0].map { k in r.cloth(p.cut, .outer, cell: r.size / 14) { q, _ in V3(q.x - c.x + k * (b.w + gap) / 2, 0, q.y - c.y) } }
        let paths = Reel.beside(Reel.seams(p, [.side, .bottom]), p, r.sa * 0.55), all = paths.flatMap { $0 }
        r.wait(0.5)
        let first = r.act(4.4), second = r.act(1.8, after: 0.7)
        r.zoom(-14, 48, max(80, b.w * 0.34), at: first.from - 0.7, on: follow(r, hosts[0], all, first, keep: 0.94))
        r.sew(paths.map { (hosts[0], $0) }, side: 1, act: first, zigzag: true)
        r.look(10, 54, at: first.to - 0.1)
        r.sew(paths.map { (hosts[1], $0) }, side: 1, tool: .none, act: second, zigzag: true)
        return r.finish(hold: 1.2, poster: first.from + 1.6)
    }
}
