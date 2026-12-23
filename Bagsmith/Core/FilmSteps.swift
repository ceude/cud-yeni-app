import Foundation

/// Every step of every pattern, staged with the real pieces at their real size.
enum FilmMaker {
    static func film(_ step: SewStep, _ bag: BagPattern) -> Film? {
        let args = step.args.map { a -> Double in if case .len(let v) = a { return v }; return 0 }
        switch step.key {
        case "cut": return cut(bag, step)
        case "pocket": return pocket(bag)
        case "strapFold": return strapFold(bag)
        case "strapBaste": return strapBaste(bag)
        case "sideBottom": return sideBottom(bag, .outer, gap: nil)
        case "liningGap": return sideBottom(bag, .lining, gap: bag.opening)
        case "boxCorners": return boxCorners(bag)
        case "neatenFirst": return neatenFirst(bag)
        case "sideVent": return sideVent(bag)
        case "casing": return casing(bag)
        case "hemTop": return hemTop(bag)
        case "strapCross": return strapCross(bag)
        case "interface": return interface(bag)
        case "padding": return padding(bag)
        case "layers": return layers(bag)
        case "closureFirst": return closure(bag, args.first ?? 25)
        case "flapSides": return flapSides(bag, .outer, gap: nil)
        case "flapMake": return flapMake(bag)
        case "strapOn": return strapOn(bag)
        case "zipSew": return zipSew(bag)
        case "zipAround", "zipAroundBox": return zipAround(bag, gap: bag.opening, bottomOnly: false)
        case "tubeBottom": return zipAround(bag, gap: bag.opening, bottomOnly: true)
        case "tubeEnds": return tubeEnds(bag)
        case "tabs": return tabs(bag)
        case "gymTabs": return tabs(bag)
        default: return FilmMaker.form(step, bag, args)
        }
    }

    // MARK: Pocket

    private static func pocket(_ bag: BagPattern) -> Film {
        let p = bag.piece(.pocket)!, wall = bag.piece(.panel) ?? bag.piece(.side)!
        let b = Box2(p.stitch), pw = b.w, ph = b.h, whole = Box2(wall.stitch), below = bag.pocketDrop
        let r = Reel(bag, size: max(pw, ph) * 1.25), c = V2(pw / 2, ph / 2)
        // wrong side up: x runs the other way
        r.look(-12, 52)
        r.wait(0.4)
        let hem1 = r.act(1.0), hem2 = r.act(1.0, after: -0.1), sewn = r.act(1.5, after: 0.1), left = r.act(0.9, after: 0.1), right = r.act(0.9, after: -0.35), foot = r.act(0.9, after: -0.3)
        let turn = r.act(1.9, after: 0.2), sides = r.act(2.6, after: 0.3)
        let creases: [Crease] = [
            Crease(at: V2(0, -20 - c.y), to: V2(0, -1), act: hem1, gap: 1.2, soft: 5),
            Crease(at: V2(0, -c.y), to: V2(0, -1), act: hem2, gap: 2.2, soft: 8),
            Crease(at: V2(pw / 2, 0), to: V2(1, 0), act: left, gap: 2.6, soft: 5),
            Crease(at: V2(-pw / 2, 0), to: V2(-1, 0), act: right, gap: 2.6, soft: 5),
            Crease(at: V2(0, ph - c.y), to: V2(0, 1), act: foot, gap: 2.6, soft: 5)]
        let mid = V2(whole.minX + whole.w / 2, 0)
        // the panel lies with its top edge away from the viewer; the pocket lands below that edge
        let panel = r.cloth(wall.cut, .lining, cell: max(14, whole.w / 22), alpha: Reel.fadeIn(Act(from: turn.from - 0.1, to: turn.from + 0.8))) { q, t in
            V3(q.x - mid.x, -3, q.y - below - c.y + 40 * (1 - turn(t)))
        }
        let host = r.cloth(p.cut, .lining, xs: [0, pw], ys: [-20, 0, ph], cell: 7) { q, t in
            var v = V3(c.x - q.x, 0, q.y - c.y)
            for k in creases { v = k(v, t) }
            let a = Double.pi * turn(t), lift = sin(a) * (pw * 0.55 + 20)
            return V3(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a) + lift, v.z)
        }
        r.sew([(host, [V2(pw - 0.5, -18), V2(0.5, -18)])], side: 1, act: sewn)
        r.sew([(host, [V2(3, 2), V2(3, ph - 3), V2(pw - 3, ph - 3), V2(pw - 3, 2)])], side: 1, act: sides)
        r.before([(panel, [V2(mid.x - pw / 2, below - 2), V2(mid.x + pw / 2, below - 2)])], side: 1, .chalk, alpha: Reel.fadeOut(Act(from: turn.to - 0.4, to: turn.to)))
        r.look(16, 56, at: turn.from - 0.2, room: 1.04)
        r.zoom(-10, 50, pw * 0.85, at: sides.from - 0.5) { _ in V3(0, 0, 0) }
        r.look(8, 54, at: sides.to + 0.1, room: 1.04)
        return r.finish(hold: 1.6, poster: sides.from + 1.6)
    }

    // MARK: Straps

    /// The strap folded in four, on a short piece of it.
    static func folds(_ sw: Double, _ a: [Act]) -> [Crease] {
        [Crease(at: V2(0, 0), to: V2(0, 1), act: a[0], gap: 2, back: a[1], soft: 12),
         Crease(at: V2(0, -sw), to: V2(0, -1), act: a[2], gap: 1.6, soft: 6),
         Crease(at: V2(0, sw), to: V2(0, 1), act: a[3], gap: 1.6, soft: 6),
         Crease(at: V2(0, 0), to: V2(0, 1), act: a[4], gap: 4.6, soft: 12)]
    }

    private static func strapFold(_ bag: BagPattern) -> Film {
        let p = bag.piece(.strap)!, sw = p.stitch[2].y / 4, len = min(Box2(p.cut).w, sw * 7.5)
        let r = Reel(bag, size: len)
        r.look(-24, 44)
        r.wait(0.4)
        let a = [r.act(1.3), r.act(1.1, after: 0.25), r.act(1.1, after: 0.1), r.act(1.1, after: -0.4), r.act(1.4, after: 0.15)]
        let creases = folds(sw, a)
        let host = r.cloth(Lattice.rect(V2(0, 0), V2(len, sw * 4)), .outer, ys: [sw, 2 * sw, 3 * sw], cell: 5) { q, t in
            var v = V3(len / 2 - q.x, 0, q.y - 2 * sw)
            for k in creases { v = k(v, t) }
            return V3(v.x, v.y, v.z + sw / 2 * a[4](t))
        }
        r.sew([(host, [V2(0, 2 * sw), V2(len, 2 * sw)])], side: -1, .chalk, tool: .none, act: Act(from: a[0].to - 0.1, to: a[0].to + 0.1))
        r.zoom(-20, 40, len * 0.42, at: a[4].to - 0.5) { _ in V3(0, 3, 0) }
        r.sew([(host, [V2(1, 2 * sw + 7), V2(len - 1, 2 * sw + 7)])], side: 1, time: 2.0)
        r.sew([(host, [V2(len - 1, 3 * sw - 2.6), V2(1, 3 * sw - 2.6)])], side: 1, time: 2.0)
        return r.finish(hold: 1.0, poster: a[3].from + 0.75)
    }

    /// A finished strap lying in a U: down from `a`, around, and up to `b`. Points are flat coordinates of the piece it lies on.
    static func loop(_ a: V2, _ b: V2, _ len: Double) -> [V2] {
        let half = (b.x - a.x) / 2, bow = Double.pi * abs(half), leg = max(10, (len - bow) / 2)
        // a short strap makes a flatter arch
        let k = min(1, max(0.25, (len - 20 - 2 * abs(half)) / (bow - 2 * abs(half))))
        var out = [a, V2(a.x, a.y + leg)]
        for i in 1..<24 { let g = Double.pi * Double(i) / 24; out.append(V2(a.x + half - cos(g) * half, a.y + leg + sin(g) * abs(half) * k)) }
        return out + [V2(b.x, b.y + leg), b]
    }

    /// Point and sideways direction at distance `s`.
    static func along(_ p: [V2], _ s: Double) -> (p: V2, n: V2) {
        var run = 0.0
        for (i, (a, b)) in zip(p, p.dropFirst()).enumerated() {
            let l = (b - a).length
            if run + l >= s || i == p.count - 2 {
                let f = max(0, s - run) / max(l, 1e-6), u = (b - a).unit
                // the direction changes smoothly from piece to piece
                let v = i + 2 < p.count ? (p[i + 2] - b).unit : u, w = i > 0 ? (a - p[i - 1]).unit : u
                let d = f < 0.5 ? V2.lerp((u + w).unit, u, f * 2).unit : V2.lerp(u, (u + v).unit, f * 2 - 1).unit
                return (V2.lerp(a, b, min(1, f)), V2(-d.y, d.x))
            }
            run += l
        }
        return (p[p.count - 1], V2(1, 0))
    }

    static func half(_ bag: BagPattern) -> Double { max(bag.spec.w * 0.22, Drafter.strapWidth(bag.spec.w)) }

    private static func strapBaste(_ bag: BagPattern) -> Film {
        let p = bag.piece(.panel)!, s = bag.spec, b = p.cutBox, c = V2((b.minX + b.maxX) / 2, (b.minY + b.maxY) / 2)
        let r = Reel(bag, size: max(b.w, b.h)), sa = r.sa, sw = Drafter.strapWidth(s.w), h = half(bag), mid = s.w / 2 + s.d / 2
        let long = s.extra + 2 * sa, path = loop(V2(mid - h, -sa), V2(mid + h, -sa), long)
        r.look(-10, 56)
        r.wait(0.4)
        let fall = r.act(2.0)
        let panel = r.cloth(p.cut, .outer, cell: r.size / 14, Reel.up(c))
        r.before([-1.0, 1.0].flatMap { k in [-0.5, 0.5].map { e in (panel, [V2(mid + k * h + e * sw, -sa), V2(mid + k * h + e * sw, 14)]) } }, side: 1, .chalk)
        let total = Reel.long(path)
        let host = r.sheet(Lattice.rect(V2(0, 0), V2(total, sw)), .strap, .strap, cell: sw / 2, alpha: Reel.fadeIn(Act(from: fall.from, to: fall.from + 0.5))) { q, t in
            let g = along(path, q.x), m = g.p + g.n * (q.y - sw / 2)
            // one end lands first, the rest of the loop follows
            let e = Ease.smooth(fall.raw(t) * 1.5 - 0.5 * q.x / total)
            return V3(m.x - c.x, 3 + (1 - e) * r.size * 0.45, m.y - c.y + (1 - e) * r.size * 0.12)
        }
        r.zoom(-16, 48, h + sw * 1.6, at: fall.to - 0.3) { _ in V3(0, 0, -c.y) }
        r.sew([(host, [V2(4, 1), V2(4, sw - 1)])], side: 1, .now, time: 1.1)
        r.wait(0.25)
        r.sew([(host, [V2(total - 4, sw - 1), V2(total - 4, 1)])], side: 1, .now, time: 1.1)
        r.look(12, 54, at: r.clock + 0.1)
        return r.finish(hold: 1.9, poster: fall.to + 1.4)
    }

    // MARK: Two layers

    static func gapMarks(_ r: Reel, _ host: Int, _ left: [V2], _ side: Double, from t: Double) {
        guard let a = left.first, let b = left.last, left.count > 1 else { return }
        let k = max(9, r.size / 40)
        for (p, q) in [(a, left[1]), (b, left[left.count - 2])] {
            let u = (q - p).unit, n = V2(-u.y, u.x)
            r.sew([(host, [p - n * k, p + n * k])], side: side, .now, tool: .none, act: Act(from: t, to: t + 0.5))
        }
    }

    static func flapSides(_ bag: BagPattern, _ cloth: Cloth, gap: Double?) -> Film {
        let front = bag.piece(.front)!, back = bag.piece(.back)!, b = back.cutBox, f = bag.spec.extra
        let c = V2((b.minX + b.maxX) / 2, (b.minY + b.maxY) / 2), fb = front.cutBox, r = Reel(bag, size: max(b.w, b.h))
        r.look(-12, 54)
        r.wait(0.35)
        let turn = r.act(2.1), page = Curl.page(fb.h, turn)
        r.cloth(back.cut, cloth, ys: [f], Reel.up(c))
        // the front starts below the back and is turned up onto it: the bottom edges meet
        let top = r.cloth(front.cut, cloth) { q, t in
            let g = page.at(fb.maxY - q.y, t)
            return V3(c.x - q.x, g.y + 2 * turn(t), b.maxY - c.y + g.z)
        }
        let paths = Reel.seams(front, [.side, .bottom]), foot = V2((fb.minX + fb.maxX) / 2, Box2(front.stitch).maxY)
        let cutting = gap.map { Reel.opening(paths, at: foot, $0) }
        r.look(12, 50, at: turn.to - 0.2)
        r.wait(0.3)
        r.sew((cutting?.sewn ?? paths).map { (top, $0) }, side: -1, time: 3.4)
        if let left = cutting?.left {
            gapMarks(r, top, left, -1, from: r.clock - 0.5)
            r.zoom(-8, 40, (gap ?? 120) * 0.95, at: r.clock - 0.1) { _ in V3(0, 0, foot.y + f - c.y) }
            r.wait(0.8)
        }
        return r.finish(hold: 1.3, poster: turn.from + 1.2)
    }

    // MARK: Edges

    private static func sideVent(_ bag: BagPattern) -> Film {
        let p = bag.piece(.panel)!, b = p.cutBox, c = V2((b.minX + b.maxX) / 2, (b.minY + b.maxY) / 2), r = Reel(bag, size: max(b.w, b.h)), box = Box2(p.stitch), sa = r.sa
        let notch = Drafter.vent - Drafter.casing
        r.look(-12, 54)
        r.wait(0.35)
        let turn = r.act(2.1), page = Reel.over(c, top: b.minY, long: b.h, turn)
        let seam = r.act(3.4, after: 0.35), press = r.act(1.2, after: 0.5)
        /// Above the notch the open edges are pressed back onto the wrong side.
        func vent(_ v: V3, _ q: V2, _ t: Double, top: Bool) -> V3 {
            let share = 1 - Ease.smooth((q.y - notch + 12) / 12), a = press(t) * share
            let side: Double = v.x < 0 ? -1 : 1, edge = box.w / 2, s = abs(v.x) - edge
            if s <= 0 || a <= 0 { return v }
            let g = a * Double.pi
            return V3(side * (edge + s * cos(g)), v.y + (top ? 1 : -1) * (s * sin(g) + 1.2 * a), v.z)
        }
        let hosts = [r.cloth(p.cut, .outer, xs: [0, box.w], ys: [0, notch - 12, notch - 6, notch]) { q, t in vent(V3(q.x - c.x, 0, q.y - c.y), q, t, top: false) },
                     r.cloth(p.cut, .outer, xs: [0, box.w], ys: [0, notch - 12, notch - 6, notch]) { q, t in vent(page(q, t), q, t, top: true) }]
        // only below the notches
        let paths = Reel.seams(p, [.side, .bottom]).map { $0.map { V2($0.x, max($0.y, notch)) } }
        r.look(12, 50, at: turn.to - 0.2)
        r.sew(paths.map { (hosts[1], $0) }, side: -1, act: seam)
        r.before([(hosts[1], [V2(-sa, notch), V2(12, notch)]), (hosts[1], [V2(box.w + sa, notch), V2(box.w - 12, notch)])], side: -1, .chalk)
        r.zoom(-22, 40, 75, at: seam.to - 0.1) { _ in V3(-box.w / 2, 0, notch - c.y - 14) }
        r.sew([(hosts[1], [V2(box.w - 4.5, b.minY + 2), V2(box.w - 4.5, notch - 2)])], side: -1, time: 1.3)
        r.sew([(hosts[1], [V2(4.5, b.minY + 2), V2(4.5, notch - 2)])], side: -1, tool: .none, act: Act(from: r.clock - 1.0, to: r.clock))
        r.look(8, 52, at: r.clock + 0.2)
        return r.finish(hold: 2.0, poster: seam.from + 2.0)
    }

    // MARK: Behind the fabric

    private static func interface(_ bag: BagPattern) -> Film {
        let p = bag.piece(.panel)!, b = p.cutBox, c = V2((b.minX + b.maxX) / 2, (b.minY + b.maxY) / 2), r = Reel(bag, size: max(b.w, b.h)), box = Box2(p.stitch)
        r.look(-14, 52)
        r.wait(0.4)
        let fall = r.act(1.8)
        let host = r.cloth(p.cut, .outer, cell: r.size / 12, Reel.down(c))
        r.before([(host, p.stitch + [p.stitch[0]])], side: -1, .chalk)
        r.sheet(p.stitch, .stiff, .stiff, cell: r.size / 14, alpha: Reel.fadeIn(Act(from: fall.from, to: fall.from + 0.6))) { q, t in
            let e = Ease.smooth(fall.raw(t) * 1.6 - 0.6 * (q.y - box.minY) / box.h)
            return V3(c.x - q.x, 1.2 + (1 - e) * r.size * 0.5, q.y - c.y)
        }
        // pressed spot by spot: down, wait, up, on
        let spots = [V2(-0.27, -0.24), V2(0.27, -0.24), V2(0.27, 0.22), V2(-0.27, 0.22)], each = 1.15
        let start = r.clock + 0.1
        r.clock = start + each * Double(spots.count) + 0.5
        let end = r.clock
        r.prop(.iron, alpha: { Ease.smooth(($0 - start + 0.1) / 0.4) * (1 - Ease.smooth(($0 - end + 0.4) / 0.4)) }) { t in
            let x = max(0, (t - start) / each), i = min(Int(x), spots.count - 1), f = min(1, x - Double(i)), a = spots[i], n = spots[min(i + 1, spots.count - 1)]
            let go = Ease.smooth((f - 0.62) / 0.38), m = V2.lerp(a, n, go)
            let high: Double = i == 0 && f < 0.3 ? 60 * (1 - Ease.smooth(f / 0.3)) : (i == spots.count - 1 ? 70 * go : 34 * sin(Double.pi * go))
            return (V3(m.x * box.w, 2.5 + high, m.y * box.h), V3(0, 1, 0), V3(-0.35, 0, -1).unit)
        }
        r.look(14, 48, at: start)
        return r.finish(hold: 1.0, poster: start + 1.5)
    }

    private static func padding(_ bag: BagPattern) -> Film {
        let p = bag.piece(.panel) ?? bag.piece(.back)!, b = p.cutBox, c = V2((b.minX + b.maxX) / 2, (b.minY + b.maxY) / 2), r = Reel(bag, size: max(b.w, b.h)), box = Box2(p.cut)
        r.look(-14, 52)
        r.wait(0.4)
        let fall = r.act(1.8), trim = Act(from: fall.to + 4.0, to: fall.to + 5.4)
        r.cloth(p.cut, .outer, cell: r.size / 12, Reel.down(c))
        let inner = Geo.offset(p.stitch, Array(repeating: r.sa * 0.35, count: p.stitch.count))
        func land(_ q: V2, _ t: Double, _ h: Double) -> V3 {
            let e = Ease.smooth(fall.raw(t) * 1.6 - 0.6 * (q.y - box.minY) / box.h)
            return V3(c.x - q.x, h + (1 - e) * r.size * 0.5, q.y - c.y)
        }
        let seen = Reel.fadeIn(Act(from: fall.from, to: fall.from + 0.6))
        r.sheet(p.cut, .batting, .batting, cell: r.size / 14, alpha: { seen($0) * (1 - Ease.smooth(($0 - trim.from - 0.4) / 0.9)) }) { q, t in land(q, t, 5.2 + 22 * trim(t)) }
        let bat = r.sheet(inner, .batting, .batting, cell: r.size / 14, alpha: { $0 > fall.to ? 1 : 0 }) { q, t in land(q, t, 5) }
        let path = Geo.offset(p.stitch, Array(repeating: r.sa * 0.3, count: p.stitch.count))
        r.wait(0.3)
        r.sew([(bat, Lattice.thin(path + [path[0]], 6))], side: -1, .now, time: 3.3)
        r.look(14, 48, at: fall.to)
        r.clock = trim.to
        return r.finish(hold: 1.2, poster: fall.from + 1.15)
    }

    private static func layers(_ bag: BagPattern) -> Film {
        let p = bag.piece(.body)!, b = p.cutBox, c = V2((b.minX + b.maxX) / 2, (b.minY + b.maxY) / 2), r = Reel(bag, size: max(b.w, b.h))
        r.look(-14, 50)
        r.wait(0.35)
        let turn = r.act(2.2), page = Curl.page(b.h, turn)
        // lining right side down, outside right side up: wrong sides together
        r.cloth(p.cut, .lining, cell: r.size / 14, Reel.down(c))
        let top = r.cloth(p.cut, .outer) { q, t in let g = page.at(q.y - b.minY, t); return V3(q.x - c.x, g.y + 2 * turn(t), b.minY - c.y - g.z) }
        let path = Geo.offset(p.stitch, p.allow.map { $0 * 0.45 })
        r.look(12, 50, at: turn.to - 0.2)
        r.wait(0.3)
        r.sew([(top, path + [path[0]])], side: 1, .now, time: 3.6)
        return r.finish(hold: 1.2, poster: turn.from + 1.25)
    }

    private static func closure(_ bag: BagPattern, _ off: Double) -> Film {
        let flap = bag.piece(.flap) ?? bag.piece(.back)!, front = bag.piece(.flap) == nil ? bag.piece(.front)! : bag.piece(.panel)!
        let fb = flap.cutBox, pb = front.cutBox, gap = 24.0, all = fb.h + gap + pb.h, r = Reel(bag, size: max(all, max(fb.w, pb.w)) * 0.8)
        let sleeve = bag.piece(.flap) == nil
        // the lining side of the flap lies above, its loose edge towards the front it will close on
        let fc = V2((fb.minX + fb.maxX) / 2, 0), pc = V2((pb.minX + pb.maxX) / 2, 0)
        let far: Reel.Pose = sleeve ? { q, _ in V3(fc.x - q.x, 0, -all / 2 + fb.maxY - q.y) } : { q, _ in V3(q.x - fc.x, 0, q.y - fb.minY - all / 2) }
        r.look(-12, 54)
        r.wait(0.5)
        let a = r.cloth(flap.cut, .lining, cell: r.size / 12, far), b = r.cloth(front.cut, .outer, cell: r.size / 12) { q, _ in V3(q.x - pc.x, 0, q.y - pb.minY + all / 2 - pb.h) }
        let marks = [(a, flap), (b, front)].map { h, p in (h, p.marks.first { $0.kind == .cross }?.a ?? V2(0, 0)) }
        for (k, m) in marks.enumerated() {
            let l = r.size / 40
            r.before([(m.0, [m.1 - V2(l, 0), m.1 + V2(l, 0)]), (m.0, [m.1 - V2(0, l), m.1 + V2(0, l)])], side: 1, .chalk)
            let fall = r.act(1.5, after: k == 0 ? 0.6 : 0.5), sheet = r.film.sheets[m.0]
            r.prop(k == 0 ? .snapTop : .snapBase, alpha: Reel.fadeIn(Act(from: fall.from, to: fall.from + 0.4))) { t in
                let p = sheet.pose(m.1, t), e = fall(t)
                return (p + V3(0, 1 + (1 - e) * r.size * 0.3, 0), V3(0, 1, 0), V3(1, 0, 0))
            }
            r.zoom(k == 0 ? -16 : 12, 46, max(55, r.size * 0.16), at: fall.from - (k == 0 ? 0.6 : 0.4)) { t in sheet.pose(m.1, t) }
        }
        r.look(8, 54, at: r.clock + 0.5)
        return r.finish(hold: 2.4, poster: r.clock + 1.9)
    }

    // MARK: Flap

    private static func flapMake(_ bag: BagPattern) -> Film {
        let p = bag.piece(.flap)!, b = p.cutBox, box = Box2(p.stitch), r = Reel(bag, size: max(b.w, b.h) * 1.1), c = V2(box.w / 2, box.h / 2)
        r.look(-12, 52)
        r.wait(0.35)
        let turn = r.act(2.0), page = Reel.over(c, top: b.minY, long: b.h, turn), seam = r.act(3.0, after: 0.3), clip = r.act(0.9, after: 0.2), pull = r.act(3.2, after: 0.4)
        let fins = Reel.fadeOut(Act(from: clip.from + 0.3, to: clip.to))
        r.cloth(p.cut, .outer, alpha: fins, Reel.up(c))
        let top = r.cloth(p.cut, .lining, alpha: fins, page)
        r.sew([(top, Array(p.stitch[1...]) + [p.stitch[0]])], side: -1, act: seam)
        // turned through the straight edge: the tip travels back through the middle
        let sock = Sock(fold: { t in -24 + (box.h + 48) * pull(t) }, necks: [], round: 7)
        func made(_ q: V2, _ t: Double, _ way: Double) -> V3 {
            let e = box.h - q.y, u = min(1, max(0, q.x / box.w)), v = min(1, max(0, e / box.h))
            let g = pull(t), belly: Double = 16 * sin(Double.pi * g) * pow(max(0, 4 * u * (1 - u)), 0.5) * pow(v, 0.5)
            let x = q.x - c.x, s = sock(V3(x, e, way * (1.2 + belly)), t)
            // it comes out beyond the edge and is moved back to the middle
            return V3(s.x, 1.5 + belly * 1.1 + s.z, c.y - s.y + box.h * g)
        }
        let seen: Reel.Fade = { $0 > clip.from ? 1 : 0 }
        r.cloth(p.stitch, .outer, alpha: seen) { q, t in made(q, t, -1) }
        let lid = r.cloth(p.stitch, .lining, alpha: seen) { q, t in let m = made(V2(q.x, q.y), t, 1); return V3(-m.x, m.y, m.z) }
        r.look(16, 44, at: clip.from)
        let edge = Geo.offset(p.stitch, Array(repeating: -3, count: p.stitch.count))
        r.sew([(lid, Array(edge[1...]) + [edge[0]])], side: 1, time: 2.4)
        return r.finish(hold: 1.2, poster: pull.from + 1.6)
    }

    // MARK: Handles on the barrel

    private static func strapOn(_ bag: BagPattern) -> Film {
        let p = bag.piece(.body)!, s = bag.spec, b = p.cutBox, c = V2((b.minX + b.maxX) / 2, (b.minY + b.maxY) / 2), r = Reel(bag, size: max(b.w, b.h)), sw = Drafter.strapWidth(s.w)
        r.fine = 200
        let crosses = p.marks.filter { $0.kind == .cross }.map(\.a)
        r.look(-14, 54)
        r.wait(0.45)
        let body = r.cloth(p.cut, .outer, cell: r.size / 14, Reel.up(c))
        let k = r.size / 60
        r.before(crosses.flatMap { m in [(body, [m - V2(k, 0), m + V2(k, 0)]), (body, [m - V2(0, k), m + V2(0, k)])] }, side: 1, .chalk)
        for (i, pair) in [Array(crosses.prefix(2)), Array(crosses.dropFirst(2).prefix(2))].enumerated() where pair.count == 2 {
            // ends on the crosses, the loop towards the middle of the bag's side
            let away: Double = i == 0 ? -1 : 1, ends = 12.0
            var path = loop(V2(pair[0].x, 0), V2(pair[1].x, 0), min(s.extra, r.size * 0.95))
            path = path.map { V2($0.x, pair[0].y + away * ($0.y - ends)) }
            let total = Reel.long(path), fall = r.act(1.7, after: i == 0 ? 0 : 0.2)
            let host = r.sheet(Lattice.rect(V2(0, 0), V2(total, sw)), .strap, .strap, cell: sw / 2, alpha: Reel.fadeIn(Act(from: fall.from, to: fall.from + 0.4))) { q, t in
                let g = along(path, q.x), m = g.p + g.n * (q.y - sw / 2), e = Ease.smooth(fall.raw(t) * 1.4 - 0.4 * q.x / total)
                return V3(m.x - c.x, 3.5 + (1 - e) * r.size * 0.4, m.y - c.y)
            }
            let side: Double = r.film.sheets[host].up(V2(5, sw / 2), 1e4).y > 0 ? 1 : -1
            for flip in [false, true] {
                func q(_ x: Double, _ y: Double) -> V2 { V2(flip ? total - x : x, y) }
                if i == 0 {
                    r.zoom(flip ? 12 : -12, 52, 58, at: r.clock - 0.5) { t in r.film.sheets[host].pose(q(13, sw / 2), t) }
                    r.wait(flip ? 0.7 : 0.4)
                }
                r.sew([(host, [q(2, 2), q(24, 2), q(24, sw - 2), q(2, sw - 2), q(2, 2), q(24, sw - 2)]), (host, [q(24, 2), q(2, sw - 2)])], side: side, tool: i == 0 ? .needle : .none, time: i == 0 ? 1.9 : 0.7)
            }
            if i == 0 { r.look(10, 52, at: r.clock + 0.05); r.wait(0.5) }
        }
        return r.finish(hold: 1.4, poster: 3.4)
    }

    // MARK: Tabs

    private static func tabs(_ bag: BagPattern) -> Film {
        let gym = bag.spec.pattern == .gym, p = bag.piece(.tab)!, sw = p.stitch[2].y / 4, len = p.cutBox.w, target = gym ? bag.piece(.panel)! : bag.piece(.gusset)!
        let r = Reel(bag, size: len * 2.1)
        r.fine = 120
        r.look(-24, 46)
        r.wait(0.3)
        let a = [r.act(1.0), r.act(0.8, after: 0.2), r.act(1.0, after: 0.05), r.act(1.0, after: -0.4), r.act(1.2, after: 0.05)]
        let creases = folds(sw, a)
        let stitched = r.act(1.4, after: 0.1), loopUp = r.act(1.6, after: 0.4), go = r.act(1.9, after: 0.2)
        r.zoom(-22, 42, len * 0.62, at: a[4].from) { _ in V3(0, 4, 0) }
        let thick = 10.5, mid = -thick * Double.pi / 4     // both raw ends meet
        let round = Crease(at: V2(mid, 0), to: V2(1, 0), act: loopUp, gap: thick, soft: 14)
        let box = Box2(target.stitch)
        // where the raw ends of the loop go: the middle of the strip's end, or the notch near the bottom of the bag
        let spot = gym ? V2(box.maxX + r.sa, box.maxY - 30) : V2(-r.sa, box.maxY / 2)
        let into: Double = gym ? -1 : 1     // which way the loop points on the target
        let from = p.cutBox.minX
        let host = r.cloth(Lattice.rect(V2(from, 0), V2(from + len, sw * 4)), .outer, ys: [sw, 2 * sw, 3 * sw], cell: 4) { q, t in
            var v = V3(from + len / 2 - q.x, 0, q.y - 2 * sw)
            for k in creases { v = k(v, t) }
            v = round(V3(v.x, v.y, v.z + sw / 2 * a[4](t)), t)
            // the loop's fold is now at x = 0 and its raw ends at -len / 2: carry it over
            let e = go(t), turn: Double = into > 0 ? 0 : Double.pi * e, x = v.x + len / 2 * e
            return V3(x * cos(turn) + v.z * sin(turn), v.y + 40 * sin(Double.pi * e) + 1.5 * e, v.z * cos(turn) - x * sin(turn))
        }
        r.sew([(host, [V2(from + 1, 2 * sw + 6.8), V2(from + len - 1, 2 * sw + 6.8)])], side: 1, act: Act(from: stitched.from, to: stitched.from + 0.7))
        r.sew([(host, [V2(from + len - 1, 3 * sw - 2), V2(from + 1, 3 * sw - 2)])], side: 1, act: Act(from: stitched.from + 0.7, to: stitched.to))
        // the other face shows once it is folded over
        r.sew([(host, [V2(from + len - 1, sw + 2), V2(from + 1, sw + 2)]), (host, [V2(from + 1, 2 * sw - 6.8), V2(from + len - 1, 2 * sw - 6.8)])], side: 1, tool: .none, act: stitched)
        if !gym {
            r.prop(.ring(sw + 5), alpha: Reel.fadeIn(Act(from: loopUp.from - 0.5, to: loopUp.from - 0.1))) { t in
                // laid on the strap, then the strap is folded over its bar
                let e = go(t), slide = Ease.smooth((t - loopUp.from + 0.5) / 0.5), shut = loopUp(t)
                return (V3(mid + 1.5 + (1 - slide) * 45 + len / 2 * e, 6.4 - 1.1 * shut + 40 * sin(Double.pi * e) + 1.5 * e, 0), V3(0, 1, 0), V3(1, 0, 0))
            }
        }
        r.cloth(target.cut, .outer, cell: 12, alpha: Reel.fadeIn(Act(from: go.from - 0.2, to: go.from + 0.7))) { q, t in V3(q.x - spot.x, -1 - 26 * (1 - go(t)), q.y - spot.y) }
        r.zoom(-16, 44, gym ? 58 : 50, at: go.from) { _ in V3(into * 24, 0, 0) }
        r.wait(0.35)
        // basted through both ends of the loop
        r.sew([(host, [V2(from + 4, 2 * sw - 1), V2(from + 4, sw + 1)])], side: 1, time: 1.2)
        // the second one at the other end, or at the other side
        let other = gym ? V2(-r.sa, spot.y) : V2(box.maxX + r.sa, spot.y), way = -into, land = r.act(1.5, after: 0.9), long = len / 2
        r.look(-8, 54, at: land.from - 0.7)
        let twin = r.sheet(Lattice.rect(V2(0, -sw / 2), V2(long, sw / 2)), .strap, .strap, cell: 5, alpha: Reel.fadeIn(Act(from: land.from, to: land.from + 0.4))) { q, t in
            V3(other.x - spot.x + way * q.x, 5 + 50 * (1 - land(t)), (other.y - spot.y) + q.y)
        }
        if !gym {
            r.prop(.ring(sw + 5), alpha: Reel.fadeIn(Act(from: land.from, to: land.from + 0.4))) { t in
                (V3(other.x - spot.x + way * (long - 1), 5 + 50 * (1 - land(t)), other.y - spot.y), V3(0, 1, 0), V3(way, 0, 0))
            }
        }
        r.sew([(twin, [V2(4, -sw / 2 + 1), V2(4, sw / 2 - 1)])], side: r.film.sheets[twin].up(V2(8, 0), 1e4).y > 0 ? 1 : -1, time: 0.9)
        return r.finish(hold: 1.7, poster: loopUp.from + 0.9)
    }

    // MARK: Zips

    /// A layer pulled round from one side of the seam to the other, underneath: at `f` = 0 it hasn't started.
    static func tuck(_ s: Double, _ f: Double) -> (along: Double, low: Double) { (Ease.bend(s - f, min(5, max(f, 0) / 3 + 0.01)) - f, Ease.smooth((s - f) / 14 + 0.5)) }

    static let tape = 26.0
}
