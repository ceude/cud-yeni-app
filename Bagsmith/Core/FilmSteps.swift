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
        case "liningGap": return sideBottom(bag, .lining, gap: args.first ?? 120)
        case "boxCorners": return boxCorners(bag)
        case "neatenFirst": return neatenFirst(bag)
        case "sideVent": return sideVent(bag)
        case "casing": return hem(bag, first: 10, second: 25, straps: false)
        case "hemTop": return hem(bag, first: 10, second: 30, straps: true)
        case "strapCross": return strapCross(bag)
        case "interface": return interface(bag)
        case "padding": return padding(bag)
        case "layers": return layers(bag)
        case "closureFirst": return closure(bag, args.first ?? 25)
        case "flapSides": return flapSides(bag, .outer, gap: nil)
        case "flapMake": return flapMake(bag)
        case "strapOn": return strapOn(bag)
        case "zipSew": return zipSew(bag)
        case "zipAround", "zipAroundBox": return zipAround(bag, gap: args.count > 1 ? args[1] : 80, bottomOnly: false)
        case "tubeBottom": return zipAround(bag, gap: args.count > 1 ? args[1] : 100, bottomOnly: true)
        case "tubeEnds": return tubeEnds(bag)
        case "tabs": return tabs(bag)
        case "gymTabs": return tabs(bag)
        default: return FilmMaker.form(step, bag, args)
        }
    }

    // MARK: Cutting

    private static func cut(_ bag: BagPattern, _ step: SewStep) -> Film {
        var list = step.show.compactMap { bag.piece($0) }.filter { !$0.ruler && $0.id != .pocket }
        if list.isEmpty { list = [bag.pieces[0]] }
        list = Array(list.prefix(2))
        // side by side, or one above the other: whichever is closer to a square
        let boxes = list.map(\.cutBox), gap = 26.0
        let wideW = boxes.reduce(gap) { $0 + $1.w }, wideH = boxes.map(\.h).max()!, tallH = boxes.reduce(gap) { $0 + $1.h }, tallW = boxes.map(\.w).max()!
        let row = max(wideW / wideH, wideH / wideW) <= max(tallW / tallH, tallH / tallW)
        let all = list.count == 1 ? V2(boxes[0].w, boxes[0].h) : (row ? V2(wideW, wideH) : V2(tallW, tallH))
        let r = Reel(bag, size: max(all.x, all.y))
        var spots: [V2] = [], run = 0.0
        for b in boxes {
            // centre of the flat piece, so that it lands in its place
            let at = row ? V2(-all.x / 2 + run + b.w / 2, 0) : V2(0, -all.y / 2 + run + b.h / 2)
            spots.append(V2((b.minX + b.maxX) / 2 + at.x, (b.minY + b.maxY) / 2 - at.y))
            run += (row ? b.w : b.h) + gap
        }
        r.look(-14, 58)
        r.wait(0.5)
        let ready = r.clock, cutting = r.act(min(5.2, 2.6 + 1.4 * Double(list.count)))
        let lift = r.act(1.5, after: 0.25), gone = Act(from: lift.from + 0.1, to: lift.from + 1.1)
        let edge = 34.0
        r.cloth(Lattice.rect(V2(-all.x / 2 - edge, -all.y / 2 - edge), V2(all.x / 2 + edge, all.y / 2 + edge)), .outer, cell: r.size / 8, alpha: Reel.fadeOut(gone)) { q, t in
            V3(-q.x, -1 - 14 * gone(t), q.y)
        }
        let total = list.reduce(0) { $0 + Geo.perimeter($1.cut) }
        var from = ready, hosts: [Int] = []
        for (i, p) in list.enumerated() {
            let c = spots[i], outline = p.cut, len = Geo.perimeter(outline), path = outline + [outline[0]]
            let mine = Act(from: from, to: from + (cutting.to - ready) * len / total)
            from = mine.to
            let host = r.cloth(outline, .outer) { q, t in V3(c.x - q.x, 5 * lift(t), q.y - c.y) }
            hosts.append(host)
            r.sew([(host, path)], side: -1, .line, tool: .none, act: mine)
            // the printed pattern lies on top and is taken away like a page
            let b = p.cutBox, page = Curl.page(b.h, Act(from: lift.from, to: lift.to + 0.5), turn: 2.7, lead: 0.9)
            let paper = r.sheet(outline, .paper, .paper, alpha: Reel.fadeOut(Act(from: lift.from + 0.95, to: lift.from + 1.7))) { q, t in
                let g = page.at(b.maxY - q.y, t)
                return V3(q.x - c.x, 1.2 + g.y + 60 * Ease.smooth((t - lift.from - 0.7) / 1.2), b.maxY - c.y - g.z)
            }
            r.before([(paper, Array(path))], side: 1, .line, alpha: Reel.fadeOut(Act(from: mine.from, to: mine.to)))
            r.before([(paper, p.stitch + [p.stitch[0]])], side: 1, .chalk)
            r.sew([(paper, path)], side: 1, .line, tool: .cutter, act: mine, alpha: { _ in 0 })
        }
        // marks are copied to the wrong side
        let marks = r.act(1.5, after: 0.1)
        for (i, p) in list.enumerated() {
            let box = p.cutBox
            for m in p.marks {
                var lines: [[V2]] = []
                switch m.kind {
                case .notch: let e = edgePoint(m, p); lines = [[e, e - m.b.unit * 9]]
                case .line, .fold: lines = [[clamp(m.a, box), clamp(m.b, box)]]
                case .cross: let k = r.size / 45; lines = [[m.a - V2(k, 0), m.a + V2(k, 0)], [m.a - V2(0, k), m.a + V2(0, k)]]
                }
                r.sew(lines.map { (hosts[i], $0) }, side: -1, .chalk, tool: .none, act: marks)
            }
        }
        r.look(10, 50, at: lift.from + 0.4)
        return r.finish(hold: 1.2, poster: ready + (cutting.to - ready) * 0.62)
    }

    private static func clamp(_ q: V2, _ b: Box2) -> V2 { V2(min(b.maxX, max(b.minX, q.x)), min(b.maxY, max(b.minY, q.y))) }
    /// Where a notch meets the raw edge.
    private static func edgePoint(_ m: Mark, _ p: CutPiece) -> V2 {
        var s = 0.0
        while s < 60, Geo.contains(p.cut, m.a + m.b.unit * (s + 1)) { s += 1 }
        return m.a + m.b.unit * s
    }

    // MARK: Pocket

    private static func pocket(_ bag: BagPattern) -> Film {
        let p = bag.piece(.pocket)!, wall = bag.piece(.panel) ?? bag.piece(.side)!
        let b = Box2(p.stitch), pw = b.w, ph = b.h, whole = Box2(wall.stitch), below = 60.0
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
        // the panel lies with its top edge away from the viewer; the pocket lands 6 cm below that edge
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

    private static func gapMarks(_ r: Reel, _ host: Int, _ left: [V2], _ side: Double, from t: Double) {
        guard let a = left.first, let b = left.last, left.count > 1 else { return }
        let k = max(9, r.size / 40)
        for (p, q) in [(a, left[1]), (b, left[left.count - 2])] {
            let u = (q - p).unit, n = V2(-u.y, u.x)
            r.sew([(host, [p - n * k, p + n * k])], side: side, .now, tool: .none, act: Act(from: t, to: t + 0.5))
        }
    }

    private static func sideBottom(_ bag: BagPattern, _ cloth: Cloth, gap: Double?) -> Film {
        if bag.spec.pattern == .sleeve { return flapSides(bag, cloth, gap: gap) }
        let p = bag.piece(.panel)!, b = p.cutBox, c = V2((b.minX + b.maxX) / 2, (b.minY + b.maxY) / 2), s = bag.spec
        let r = Reel(bag, size: max(b.w, b.h)), body = BagBody(bag, gap: gap ?? 120), k = body.breaks(.panel), boxed = body.kind == .box
        r.look(-12, 54)
        r.wait(0.35)
        let turn = r.act(2.2)
        let straps = cloth == .outer && bag.steps.contains { $0.key == "strapBaste" }
        // later the two layers stand up and the corners close, so both are placed by the same rule
        let paths = Reel.seams(p, [.side, .bottom]), foot = V2((b.minX + b.maxX) / 2, Box2(p.stitch).maxY)
        let cutting = gap.map { Reel.opening(paths, at: foot, $0) }
        let seamTime = Act(from: turn.to + 0.35, to: turn.to + 0.35 + 3.4)
        r.clock = seamTime.to
        let boxing = gap != nil && boxed ? r.act(1.9, after: 0.3) : .never
        func place(_ copy: Int, _ q: V2, _ t: Double) -> V3 {
            let o = boxing(t)
            if o <= 0 { return copy == 0 ? V3(c.x - q.x, 2, q.y - c.y) : V3(q.x - c.x, 0, q.y - c.y) }
            let v = BagBody.inside(body.at(.panel, copy, q, o, slit: 9 * o))
            return V3(v.x, v.z + body.c * sin(o * .pi / 2) + (copy == 0 ? 2 : 0) * (1 - o), body.tall - c.y - v.y)
        }
        let low = r.cloth(p.cut, cloth, xs: k.xs, ys: k.ys) { q, t in place(1, q, t) }
        let page = Reel.over(c, top: b.minY, long: b.h, turn)
        let top = r.cloth(p.cut, cloth, xs: k.xs, ys: k.ys) { q, t in t < turn.to ? page(q, t) : place(0, q, t) }
        if straps {
            let sw = Drafter.strapWidth(s.w), h = half(bag), mid = s.w / 2 + s.d / 2, path = loop(V2(mid - h, -r.sa), V2(mid + h, -r.sa), s.extra + 2 * r.sa), total = Reel.long(path)
            for host in [low, top] {
                let sheet = r.film.sheets[host]
                r.sheet(Lattice.rect(V2(0, 0), V2(total, sw)), .strap, .strap, cell: sw / 2, alpha: host == low ? Reel.shown : Reel.fadeOut(Act(from: turn.to - 0.5, to: turn.to - 0.2))) { q, t in
                    let g = along(path, q.x), m = g.p + g.n * (q.y - sw / 2)
                    return sheet.pose(m, t) + sheet.up(m, t) * 0.9
                }
            }
        }
        r.sew((cutting?.sewn ?? paths).map { (top, $0) }, side: -1, act: seamTime)
        if let left = cutting?.left { gapMarks(r, top, left, -1, from: seamTime.to - 0.5) }
        r.look(14, 48, at: turn.to - 0.2)
        if boxing.from < 1e5 {
            r.look(-24, 34, at: boxing.from - 0.3)
            let y = body.tall + 0.6, w = s.w + 2 * body.c, e = body.c
            let corners = r.act(1.8, after: 0.1)
            r.sew([(top, [V2(e, y), V2(0, y)]), (low, [V2(w, y), V2(w - e, y)])], side: -1, act: corners)
            r.sew([(top, [V2(w - e, y), V2(w, y)]), (low, [V2(0, y), V2(e, y)])], side: -1, act: corners)
        } else if gap != nil, let left = cutting?.left, left.count > 1 {
            r.zoom(-8, 40, (gap ?? 120) * 0.95, at: seamTime.to - 0.1) { _ in V3(0, 0, foot.y - c.y) }
            r.wait(0.8)
        }
        return r.finish(hold: 1.3, poster: turn.from + 1.25)
    }

    private static func flapSides(_ bag: BagPattern, _ cloth: Cloth, gap: Double?) -> Film {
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

    private static func boxCorners(_ bag: BagPattern) -> Film {
        let p = bag.piece(.panel)!, b = p.cutBox, body = BagBody(bag), k = body.breaks(.panel), s = bag.spec
        let r = Reel(bag, size: max(b.w, b.h)), e = body.c, w = s.w + 2 * e, y = body.tall + 1.2
        r.look(-16, 46)
        r.wait(0.5)
        let open = r.act(2.6)
        func place(_ copy: Int, _ q: V2, _ t: Double) -> V3 {
            let o = open(t), v = BagBody.inside(body.at(.panel, copy, q, o))
            return V3(v.x, v.z + e * sin(o * .pi / 2) + (copy == 0 ? 2 : 0) * (1 - o), body.tall / 2 - v.y)
        }
        let hosts = [0, 1].map { copy in r.cloth(p.cut, .outer, xs: k.xs, ys: k.ys) { q, t in place(copy, q, t) } }
        r.before(Reel.seams(p, [.side, .bottom]).map { (hosts[0], $0) }, side: -1)
        let near = max(e * 2.1, 60)
        for left in [true, false] {
            // from the front edge of the base over the seams to the back edge
            let front = left ? [V2(w - e, y), V2(w, y)] : [V2(e, y), V2(0, y)], back = left ? [V2(0, y), V2(e, y)] : [V2(w, y), V2(w - e, y)]
            r.zoom(left ? -60 : 60, 32, near, at: r.clock - (left ? 1.4 : 0.1)) { t in place(0, V2(left ? w : 0, body.tall), t) }
            r.wait(left ? 0.2 : 1.2)
            r.sew([(hosts[0], front), (hosts[1], back)], side: -1, time: 1.7)
        }
        r.look(-22, 32, at: r.clock + 0.15)
        return r.finish(hold: 2.2, poster: open.from + 1.6)
    }

    // MARK: Edges

    private static func neatenFirst(_ bag: BagPattern) -> Film {
        let p = bag.piece(.panel)!, b = p.cutBox, c = V2((b.minX + b.maxX) / 2, (b.minY + b.maxY) / 2), r = Reel(bag, size: max(b.w, b.h) * 1.1)
        r.look(-12, 54)
        r.wait(0.5)
        let hosts = [1.0, 0.0].map { k in r.cloth(p.cut, .outer, cell: r.size / 12) { q, _ in V3(q.x - c.x + k * b.w * 0.36, k * -5, q.y - c.y - k * b.h * 0.3) } }
        let paths = Reel.beside(Reel.seams(p, [.side, .bottom]), p, r.sa * 0.55)
        r.zoom(-14, 46, r.size * 0.3, at: 1.0) { t in
            let run = min(1, max(0, (t - 0.9) / 3.6)), path = paths.flatMap { $0 }, g = along(path, Reel.long(path) * run).p
            return V3((g.x - c.x) * 0.7, 0, (g.y - c.y) * 0.7)
        }
        r.wait(0.4)
        r.sew(paths.map { (hosts[1], $0) }, side: 1, time: 3.6, zigzag: true)
        r.look(10, 52, at: r.clock - 0.3)
        r.sew(paths.map { (hosts[0], $0) }, side: 1, tool: .none, time: 1.6, zigzag: true)
        return r.finish(hold: 1.2, poster: 2.6)
    }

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

    /// The top edge folded twice to the inside. With `straps`, their ends are caught under the fold.
    private static func hem(_ bag: BagPattern, first: Double, second: Double, straps: Bool) -> Film {
        let p = bag.piece(.panel) ?? bag.piece(.side)!, full = Box2(p.stitch), s = bag.spec, round = p.id == .side
        // only the upper part is shown, so the folds are big enough to see
        let w = round && straps ? min(full.w, 420) : full.w, x0 = 0.0, deep = min(full.maxY * 0.55, max(150, w * 0.6)), all = first + second
        let r = Reel(bag, size: max(w * 0.95, deep * 1.3)), c = V2(w / 2, deep / 2 - all / 2)
        r.look(-16, 48)
        r.wait(0.4)
        let one = r.act(1.4), two = r.act(1.5, after: 0.05)
        let outline = [V2(x0 - (round ? 0 : r.sa), -all), V2(w + (round ? 0 : r.sa), -all), V2(w + (round ? 0 : r.sa), deep), V2(x0 - (round ? 0 : r.sa), deep)]
        func folded(_ v: V3, _ t: Double, down: Bool) -> V3 {
            let a = Crease(at: V2(0, -second - c.y), to: V2(0, -1), act: one, gap: 1.3, soft: 6), b = Crease(at: V2(0, -c.y), to: V2(0, -1), act: two, gap: straps ? 5.5 : 2.8, soft: 12)
            return b(a(v, t, base: down ? -2 : 0, down: down), t, base: down ? -2 : 0, down: down)
        }
        if !straps { r.cloth(outline, .outer, xs: [0, w], ys: [-second, 0], cell: 10) { q, t in folded(V3(q.x - c.x, -2, q.y - c.y), t, down: true) } }
        let host = r.cloth(outline, .outer, xs: [0, w], ys: [-second, 0], cell: 10) { q, t in folded(V3(c.x - q.x, 0, q.y - c.y), t, down: false) }
        r.before([(host, [V2(x0, 0), V2(w, 0)])], side: -1, .chalk, alpha: Reel.fadeOut(two))
        if straps {
            let slide = Act(from: two.from - 0.5, to: two.from + 0.9)
            hangingStrap(r, w: w, c: c, sw: Drafter.strapWidth(round ? max(s.w, 260) : s.w), slide: slide, lift: .never, room: deep)
        }
        r.zoom(-14, 42, min(w * 0.42, 150), at: two.to - 0.4) { t in V3((r.film.threads.last.map { 0.5 - $0.act.raw(t) } ?? 0) * w * 0.35, 0, second - c.y) }
        r.wait(0.3)
        r.sew([(host, [V2(w - 1, -second + 3), V2(1, -second + 3)])], side: 1, time: 2.6)
        r.look(12, 48, at: r.clock + 0.1)
        return r.finish(hold: 1.9, poster: two.from + 0.75)
    }

    /// Strap ends under the hem, loop hanging down; `lift` folds the strap up over the edge.
    private static func hangingStrap(_ r: Reel, w: Double, c: V2, sw: Double, slide: Act, lift: Act, room: Double) {
        let h = min(half(r.bag), w * 0.3), path = loop(V2(w / 2 - h, 0), V2(w / 2 + h, 0), min(r.bag.spec.extra + 60, room * 2.4)), total = Reel.long(path)
        let up = Crease(at: V2(0, Drafter.hem - 10 - c.y), to: V2(0, 1), act: lift, gap: 10, soft: 40)
        r.sheet(Lattice.rect(V2(0, 0), V2(total, sw)), .strap, .strap, cell: sw / 2, alpha: Reel.fadeIn(Act(from: slide.from, to: slide.from + 0.5))) { q, t in
            let g = along(path, q.x), m = g.p + g.n * (q.y - sw / 2), e = slide(t)
            let v = V3(m.x - c.x, 2.4, m.y - c.y + (1 - e) * room * 0.5)
            return lift.from < 1e5 ? up(V3(v.x, v.y + (m.y > Drafter.hem - 10 ? 5 : 0), v.z), t, base: 2.4) : v
        }
    }

    private static func strapCross(_ bag: BagPattern) -> Film {
        let p = bag.piece(.panel) ?? bag.piece(.side)!, full = Box2(p.stitch), s = bag.spec, round = p.id == .side, second = 30.0
        let w = round ? min(full.w, 420) : full.w, deep = min(full.maxY * 0.5, max(140, w * 0.5)), r = Reel(bag, size: max(w * 0.95, deep * 1.3)), c = V2(w / 2, 0.0)
        let sw = Drafter.strapWidth(round ? max(s.w, 260) : s.w)
        r.fine = 190
        r.look(-16, 46)
        r.wait(0.5)
        let lift = r.act(2.4)
        // the hem as it was sewn in the step before
        let fold = Crease(at: V2(0, -c.y), to: V2(0, -1), act: .done, gap: 5.5)
        let host = r.cloth([V2(0, -second), V2(w, -second), V2(w, deep), V2(0, deep)], .outer, ys: [0], cell: 10) { q, t in fold(V3(c.x - q.x, 0, q.y - c.y), t) }
        r.before([(host, [V2(w, -second + 3), V2(0, -second + 3)])], side: 1)
        hangingStrap(r, w: w, c: c, sw: sw, slide: .done, lift: lift, room: deep)
        let strap = r.film.sheets.count - 1, total = Box2(r.film.sheets[strap].flat).maxX
        // the strap crosses the hem between 30 and 60 mm from its end
        let a = 33.0, b = 57.0, u = 2.5, v = sw - 2.5
        for (k, flip) in [false, true].enumerated() {
            func q(_ x: Double, _ y: Double) -> V2 { V2(flip ? total - x : x, y) }
            r.zoom(k == 0 ? -14 : 14, 50, 62, at: r.clock - (k == 0 ? 0.6 : 0.2)) { t in r.film.sheets[strap].pose(q(45, sw / 2), t) }
            r.wait(k == 0 ? 0.4 : 0.9)
            r.sew([(strap, [q(a, u), q(b, u), q(b, v), q(a, v), q(a, u), q(b, v)]), (strap, [q(b, u), q(a, v)])], side: -1, time: 2.4)
        }
        r.look(10, 48, at: r.clock + 0.1)
        return r.finish(hold: 2.0, poster: lift.from + 1.1)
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
        let a = [Act.done, Act.done, r.act(1.0), r.act(1.0, after: -0.4), r.act(1.2, after: 0.05)]
        let creases = folds(sw, [Act.never, Act.never, a[2], a[3], a[4]])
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
                let e = go(t), slide = Ease.smooth((t - loopUp.from + 0.5) / 0.7)
                return (V3(mid + thick * 0.8 + (1 - slide) * 45 + len / 2 * e, 4 + 40 * sin(Double.pi * e), 0), V3(0, 1, 0), V3(1, 0, 0))
            }
        }
        let show = min(gym ? 190 : 170, gym ? box.w : box.w)
        let part = gym ? [V2(box.maxX + r.sa - show, box.maxY - 150), V2(box.maxX + r.sa, box.maxY - 150), V2(box.maxX + r.sa, box.maxY + r.sa), V2(box.maxX + r.sa - show, box.maxY + r.sa)]
            : [V2(-r.sa, -r.sa), V2(show, -r.sa), V2(show, box.maxY + r.sa), V2(-r.sa, box.maxY + r.sa)]
        r.cloth(part, .outer, cell: 12, alpha: Reel.fadeIn(Act(from: go.from - 0.2, to: go.from + 0.7))) { q, t in V3(q.x - spot.x, -1 - 26 * (1 - go(t)), q.y - spot.y) }
        r.zoom(-16, 44, gym ? 58 : 50, at: go.from) { _ in V3(into * 24, 0, 0) }
        r.wait(0.35)
        // basted through both ends of the loop
        r.sew([(host, [V2(from + 4, 2 * sw - 1), V2(from + 4, sw + 1)])], side: 1, time: 1.2)
        return r.finish(hold: 1.5, poster: loopUp.from + 0.9)
    }

    // MARK: Zips

    /// A layer pulled round from one side of the seam to the other, underneath: at `f` = 0 it hasn't started.
    static func tuck(_ s: Double, _ f: Double) -> (along: Double, low: Double) { (Ease.bend(s - f, min(5, max(f, 0) / 3 + 0.01)) - f, Ease.smooth((s - f) / 14 + 0.5)) }

    static let tape = 26.0

    /// Zip, outside and lining in one seam, then turned to their places.
    private static func zipSew(_ bag: BagPattern) -> Film {
        let p = bag.piece(.panel)!, box = Box2(p.stitch), sz = -p.cutBox.minY, w = box.w, h = box.h, cx = w / 2, r = Reel(bag, size: max(w, h * 1.25))
        r.look(-14, 50)
        r.wait(0.3)
        let zipIn = r.act(1.5), lin = r.act(1.9, after: 0.15), seam = r.act(2.4, after: 0.35), swing = r.act(2.0, after: 0.45), tuck = r.act(1.8, after: -0.1), topA = r.act(1.9, after: 0.3), join = r.act(1.8, after: 0.3), topB = r.act(1.4, after: 0.1)
        let lift = 7.0, c = V2(cx, 0), outline = p.cut
        // z = 0 is the seam; the outside lies towards the viewer
        let under = Crease(at: V2(0, 0), to: V2(0, -1), act: swing, gap: 1.2, soft: 2)
        let shift: (Double) -> Double = { t in -h / 2 * (1 - join(t)) + 6 * join(t) }
        let o1 = r.cloth(outline, .outer, ys: [0]) { q, t in let v = under(V3(q.x - c.x, lift, q.y), t, base: lift, down: true); return V3(v.x, v.y, v.z + shift(t)) }
        let zipLen = w + 2 * r.sa, half = tape / 2, seen = Reel.fadeIn(Act(from: zipIn.from, to: zipIn.from + 0.5))
        let zipTurn = Curl.page(tape + 12, swing, lead: 0), sheetTurn = Curl.page(h, swing, lead: 0.35), page = Curl.page(h + sz, lin)
        r.sheet(Lattice.rect(V2(-zipLen / 2, -half), V2(zipLen / 2, half)), .zip, .zip, cell: 14, alpha: seen) { q, t in
            // face down on the outside, its edge level with the fabric edge
            let e = Ease.smooth(zipIn.raw(t) * 1.5 - 0.5 * (q.x + zipLen / 2) / zipLen), s = -sz + half + q.y, g = zipTurn.at(max(s, 0), t)
            let z: Double = s < 0 ? (swing(t) < 0.5 ? s : -s * 0.3) : g.z
            return V3(-q.x, lift + 1.6 - 3.0 * swing(t) + g.y + (1 - e) * r.size * 0.4, z + shift(t))
        }
        let l1 = r.cloth(outline, .lining, ys: [0]) { q, t in
            let gone = Act(from: tuck.from, to: tuck.from + 0.001)(t) > 0.5
            if t < swing.from {
                let g = page.at(q.y + sz, t)
                return V3(cx - q.x, lift + 3 * lin(t) + g.y, -sz - g.z + shift(t))
            }
            if !gone {
                let g = sheetTurn.at(max(q.y, 0), t), s = min(q.y, 0)
                return V3(cx - q.x, lift + 3 * (1 - swing(t)) + g.y + 0.6 * swing(t), g.z + s * (1 - 2 * swing(t)) + shift(t))
            }
            // then folded back underneath, wrong sides together
            let g = FilmMaker.tuck(max(q.y, 0), (h + 14) * (1 - tuck(t)))
            return V3(cx - q.x, lift + 0.6 - 4 * g.low, g.along + shift(t))
        }
        r.sew([(l1, [V2(w, 0), V2(0, 0)])], side: -1, act: seam, alpha: Reel.fadeOut(Act(from: tuck.from, to: tuck.to)))
        r.look(14, 40, at: swing.from - 0.3)
        r.look(-10, 50, at: topA.from - 0.6)
        r.sew([(o1, [V2(1, 3), V2(w - 1, 3)])], side: 1, act: topA)
        // the other half was made the same way
        let clean = Lattice.clip(outline, V2(0, 0), V2(0, 1)), far: (Double) -> Double = { t in -2 * (half - sz) - (1 - join(t)) * h * 0.9 + shift(t) }, come = Reel.fadeIn(Act(from: join.from, to: join.from + 0.7))
        let o2 = r.cloth(clean, .outer, alpha: come) { q, t in V3(cx - q.x, lift + 0.2, far(t) - q.y) }
        r.cloth(clean, .lining, alpha: come) { q, t in V3(q.x - cx, lift - 3, far(t) - q.y) }
        r.sew([(o2, [V2(1, 3), V2(w - 1, 3)])], side: 1, act: topB)
        r.look(8, 54, at: join.from - 0.2)
        return r.finish(hold: 1.2, poster: swing.from + 1.05)
    }

    /// Outside on outside and lining on lining, the zip in the middle.
    private static func zipAround(_ bag: BagPattern, gap: Double, bottomOnly: Bool) -> Film {
        let p = bag.piece(.panel)!, box = Box2(p.stitch), w = box.w, h = p.cutBox.maxY, cx = w / 2, r = Reel(bag, size: max(w, h * 1.7)), z0 = 6.0, lift = 9.0
        let outline = Lattice.clip(p.cut, V2(0, 0), V2(0, 1)), k = BagBody(bag).breaks(.panel)
        r.look(-14, 52)
        r.wait(0.3)
        let unzip = r.act(1.3), turn = r.act(2.3, after: 0.2), slide = Act(from: turn.from + 0.2, to: turn.to + 0.3)
        r.clock = slide.to
        let page = Curl.page(h, turn), tags: [SeamTag] = bottomOnly ? [.bottom] : [.side, .bottom]
        let seam = r.act(bottomOnly ? 2.6 : 4.2, after: 0.35), puff = bottomOnly ? r.act(1.6, after: 0.3) : .never
        func arch(_ q: V2, _ t: Double) -> Double { bottomOnly ? puff(t) * min(h * 0.22, 40) * sin(Double.pi * min(1, max(0, q.y / box.h))) : 0 }
        let hosts = [
            r.cloth(outline, .outer, xs: k.xs, ys: k.ys) { q, _ in V3(q.x - cx, lift, z0 + q.y) },
            r.cloth(outline, .lining, xs: k.xs, ys: k.ys) { q, t in
                let g = tuck(q.y, (h + 14) * slide(t))
                return V3(cx - q.x, lift - 5 - 3 * g.low, z0 + g.along - 2 * z0 * slide(t))
            },
            r.cloth(outline, .lining, xs: k.xs, ys: k.ys) { q, t in V3(q.x - cx, lift - 2.5 + arch(q, t), -z0 - q.y) },
            r.cloth(outline, .outer, xs: k.xs, ys: k.ys) { q, t in
                let g = page.at(q.y, t)
                return V3(cx - q.x, lift + 2.5 * turn(t) + g.y + arch(q, t), -z0 - g.z + 2 * z0 * turn(t))
            }]
        let zl = w + 2 * r.sa, fold = Crease(at: V2(0, 0), to: V2(0, -1), act: turn, gap: 1.6, soft: 3)
        r.sheet(Lattice.rect(V2(-zl / 2, -tape / 2), V2(zl / 2, tape / 2)), .zip, .zip, ys: [0], cell: 12) { q, t in fold(V3(q.x, lift - 1, q.y), t, base: lift - 1) }
        r.prop(.pull) { t in (V3(-w / 2 + 14 + (w / 2 - 14) * unzip(t), lift + 1 - 3 * turn(t), 0), V3(0, 1, 0), V3(1, 0, 0)) }
        let paths = Reel.seams(p, tags).map { $0.map { V2($0.x, max($0.y, 0)) } }, open = Reel.opening(paths, at: V2(cx, box.maxY), gap)
        r.look(12, 50, at: turn.to - 0.3)
        // starts and ends at the opening in the lining, once around
        if bottomOnly {
            r.sew(paths.map { (hosts[3], $0) }, side: -1, act: Act(from: seam.from, to: seam.from + 1.2))
            r.sew(open.sewn.map { (hosts[2], $0) }, side: -1, act: Act(from: seam.from + 1.3, to: seam.to))
            r.look(-34, 24, at: puff.from - 0.4)
        } else {
            let mid = (seam.from + seam.to) / 2
            r.sew(paths.map { (hosts[3], $0) }, side: -1, act: Act(from: seam.from, to: mid))
            r.sew(open.sewn.map { (hosts[2], $0) }, side: -1, act: Act(from: mid, to: seam.to))
        }
        gapMarks(r, hosts[2], open.left, -1, from: seam.to - 0.4)
        if !bottomOnly { r.zoom(-8, 44, gap * 1.1, at: seam.to) { _ in V3(0, 0, -z0 - box.maxY) }; r.wait(0.9) }
        return r.finish(hold: 1.4, poster: turn.from + 1.2)
    }

    /// The tube is rolled until the zip lies over the bottom seam, then both ends are sewn.
    private static func tubeEnds(_ bag: BagPattern) -> Film {
        let p = bag.piece(.panel)!, s = bag.spec, box = Box2(p.stitch), w = box.w, round = 2 * (s.h + s.d), r = Reel(bag, size: max(w, round / 2) * 1.1), z0 = Drafter.zipGap / 2, rad = 7.0
        r.look(-30, 36)
        r.wait(0.5)
        let roll = r.act(2.6), k = BagBody(bag).breaks(.panel)
        /// Position on the flattened tube: `u` runs once around it, 0 in the middle of the top layer.
        func ring(_ u: Double) -> (z: Double, y: Double) {
            let bend = Double.pi * rad, side = round / 2 - bend
            var x = u.truncatingRemainder(dividingBy: round); if x < 0 { x += round }
            if x > round / 2 { let m = ring(round - x); return (-m.z, m.y) }
            if x <= side / 2 { return (x, rad) }
            if x <= side / 2 + bend { let a = (x - side / 2) / rad; return (side / 2 + sin(a) * rad, cos(a) * rad) }
            return (side - (x - bend), -rad)
        }
        func place(_ x: Double, _ around: Double, _ t: Double) -> V3 {
            let g = ring(around - round / 4 * (1 - roll(t)))
            // both ends are pressed together
            let flat = 1 - 0.75 * Ease.smooth((abs(x) - w / 2 + 40) / 40)
            return V3(x, rad + g.y * flat, g.z)
        }
        // wrong side out: x runs the other way
        let outline = Lattice.clip(Lattice.clip(p.cut, V2(0, 0), V2(0, 1)), V2(0, box.maxY), V2(0, -1))
        let a = r.cloth(outline, .outer, xs: k.xs, ys: k.ys, cell: 9) { q, t in place(w / 2 - q.x, z0 + q.y, t) }
        let b = r.cloth(outline, .outer, xs: k.xs, ys: k.ys, cell: 9) { q, t in place(q.x - w / 2, -(z0 + q.y), t) }
        r.sheet(Lattice.rect(V2(-w / 2 - r.sa, -tape / 2), V2(w / 2 + r.sa, tape / 2)), .zip, .zip, cell: 9) { q, t in let v = place(-q.x, q.y, t); return V3(v.x, v.y - 0.8, v.z) }
        r.before([(a, [V2(0, 3), V2(w, 3)]), (b, [V2(0, 3), V2(w, 3)])], side: -1)
        r.look(-16, 50, at: roll.to - 0.7)
        let half = k.ys[1]
        r.wait(0.4)
        for left in [true, false] {
            let xa = left ? w - 0.5 : 0.5, xb = left ? 0.5 : w - 0.5
            r.sew([(b, [V2(xb, half), V2(xb, 0)]), (a, [V2(xa, 0), V2(xa, half)])], side: -1, time: 1.9)
            r.wait(0.2)
        }
        return r.finish(hold: 1.3, poster: roll.from + 1.5)
    }
}
