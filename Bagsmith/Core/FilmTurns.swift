import Foundation

/// The steps where the bag is already three-dimensional: joining, turning, round seams, cords.
extension FilmMaker {
    static func form(_ step: SewStep, _ bag: BagPattern, _ args: [Double]) -> Film? {
        switch step.key {
        case "boxCornersBoth": return boxBoth(bag)
        case "boxAll": return boxAll(bag)
        case "joinTop": return joinTop(bag)
        case "turnClose": return turning(bag, nested: true)
        case "zipTurn": return turning(bag, nested: false)
        case "cuff": return cuff(bag)
        case "cords", "gymCords": return cords(bag)
        case "gusset": return gusset(bag, .outer, gap: nil)
        case "gussetLining": return gusset(bag, .lining, gap: bag.opening)
        case "flapBaste": return rimBaste(bag)
        case "strapBasteRound": return rimBaste(bag)
        case "flapJoin": return flapJoin(bag)
        case "strapLong": return strapLong(bag)
        case "tube": return tube(bag, .outer, gap: nil)
        case "circleSet": return circleSet(bag)
        case "circleLining": return tube(bag, .lining, gap: bag.opening)
        case "zipTube": return zipTube(bag)
        case "circleEnds": return circleEnds(bag)
        case "bindSeams": return bindSeams(bag)
        case "neaten": return neaten(bag)
        case "turnOut": return turnOut(bag)
        default: return nil
        }
    }

    enum Outline { case cut, stitch, rim }

    /// The outline of a piece: with all allowances, with none, or only with the one at the top edge.
    static func outline(_ p: CutPiece, _ o: Outline) -> [V2] {
        switch o {
        case .cut: return p.cut
        case .stitch: return p.stitch
        case .rim:
            if p.id == .back {
                // the flap keeps its allowance: that is where it gets sewn
                let b = Box2(p.stitch), f = p.marks.first { $0.kind == .fold }?.a.y ?? 0, sa = p.allow[0]
                return p.cut.filter { $0.y < f - 1 } + [V2(b.maxX + sa, f), V2(b.maxX, f), V2(b.maxX, b.maxY), V2(0, b.maxY), V2(0, f), V2(-sa, f)]
            }
            let a = p.id == .gusset ? p.allow[1] : p.allow[0], end = Box2(p.stitch).maxX
            return p.stitch.map { q in
                if p.id == .gusset { return V2(q.x < 0.01 ? -a : (q.x > end - 0.01 ? end + a : q.x), q.y) }
                return p.id == .base ? q : V2(q.x, q.y < 0.01 ? -a : q.y)
            }
        }
    }

    /// All pieces of one layer of a bag, placed by `world`. Returns the sheets in the order of `body.parts`.
    static func layer(_ r: Reel, _ body: BagBody, _ cloth: Cloth, _ o: Outline, inside: Bool, open: @escaping (Double) -> Double = { _ in 1 }, slit: @escaping (Double) -> Double = { _ in 0 },
                      cell: Double? = nil, alpha: @escaping Reel.Fade = Reel.shown, _ world: @escaping (V3, Double) -> V3) -> [Int] {
        var body = body
        if o != .cut { body.apart = 0 }
        let form = body
        return form.parts.map { part in
            let p = r.piece(part.id), k = form.breaks(part.id)
            return r.cloth(outline(p, o), cloth, xs: k.xs, ys: k.ys, cell: cell, splits: k.splits, alpha: alpha) { q, t in
                let v = form.at(part.id, part.copy, q, open(t), slit: slit(t))
                return world(inside ? BagBody.inside(v) : v, t)
            }
        }
    }

    /// The top edge once around, as runs on the sheets of one layer.
    static func rim(_ body: BagBody, _ hosts: [Int], _ y: Double) -> [(host: Int, path: [V2])] {
        let bag = body.bag
        func wide(_ id: PieceID) -> Double { Box2(bag.piece(id)!.stitch).maxX }
        switch body.kind {
        case .satchel:
            let run = wide(.gusset), d = bag.spec.d
            return [(hosts[0], [V2(0, y), V2(wide(.panel), y)]), (hosts[2], [V2(run - y, 0), V2(run - y, d)]), (hosts[1], [V2(0, y), V2(wide(.panel), y)]), (hosts[2], [V2(y, d), V2(y, 0)])]
        case .drum:
            return body.parts.enumerated().filter { $0.element.id == .side }.map { (hosts[$0.offset], [V2(0, y), V2(wide(.side), y)]) }
        default:
            return [(hosts[0], [V2(0, y), V2(wide(body.parts[0].id), y)]), (hosts[1], [V2(0, y), V2(wide(body.parts[1].id), y)])]
        }
    }

    private static func rolled(_ p: V3, _ a: Double, about y: Double) -> V3 {
        let c = cos(a), s = sin(a), dy = p.y - y
        return V3(p.x * c - dy * s, y + p.x * s + dy * c, p.z)
    }

    // MARK: Corners

    /// The zip of the boxy pouch: lies on the outside of the wrong-side-out body, over the top and down both ends.
    static func ridge(_ body: BagBody, _ q: V2, _ open: Double, _ off: Double) -> V3 {
        let half = Box2(body.bag.piece(.panel)!.stitch).w / 2, a = body.at(.panel, 0, V2(q.x + half - 1, 0), open), b = body.at(.panel, 0, V2(q.x + half + 1, 0), open)
        let n = V3.cross(V3(0, 0, 1), b - a).unit, m = (a + b) * 0.5
        return V3(-m.x - n.x * off, m.y + n.y * off, q.y)
    }

    // MARK: Joining the outside and the lining

    private static func joinTop(_ bag: BagPattern) -> Film {
        let body = BagBody(bag), h = body.tall, r = Reel(bag, size: max(body.wide + bag.spec.d, h)), back = body.kind == .satchel
        r.look(back ? 158 : -22, 24)
        r.wait(0.4)
        let fall = r.act(2.8)
        let lin = layer(r, body, .lining, .cut, inside: true) { v, _ in V3(v.x, v.y + 2, v.z) }
        let out = layer(r, body, .outer, .rim, inside: false) { v, t in let m = body.shrink(v, 6); return V3(m.x, m.y + 6 + (1 - fall(t)) * h * 1.12, m.z) }
        // the rings disappear behind the edge of the lining
        hangers(r, body, out, lift: .never, free: { t in Ease.smooth(((1 - fall(t)) * h * 1.12 - 34) / 14) })
        r.before(Reel.seams(r.piece(body.parts[0].id), [.side, .bottom, .curve]).map { (lin[0], $0) }, side: -1)
        let seam = Act(from: fall.to + 0.95, to: fall.to + 6.2)
        r.look(back ? 214 : 40, 42, at: fall.to - 0.6, room: 1.06, spin: { t in -340 * seam.steady(t) })
        let runs = rim(body, lin, 0), all = joints(body, lin)
        r.pins(all.map { ($0.host, V2($0.q.x, $0.q.y - r.sa * $0.into.y), $0.into) }, side: -1, from: fall.to - 0.1) { i in seam.from + (seam.to - seam.from) * max(0.03, meets(runs, all[i].host, all[i].q) - 0.02) }
        r.clock = seam.to
        r.sew(runs, side: -1, act: seam)
        return r.finish(hold: 1.1, poster: fall.from + 1.5)
    }

    /// Where the seams of outside and lining have to meet at the top edge: a point on a sheet and the direction into the bag.
    private static func joints(_ body: BagBody, _ hosts: [Int]) -> [(host: Int, q: V2, into: V2)] {
        let bag = body.bag
        switch body.kind {
        case .satchel:
            let run = Box2(bag.piece(.gusset)!.stitch).maxX, d = bag.spec.d, w = Box2(bag.piece(.panel)!.stitch).maxX
            return [(hosts[2], V2(0, d / 2), V2(1, 0)), (hosts[2], V2(run, d / 2), V2(-1, 0)), (hosts[0], V2(w / 2, 0), V2(0, 1)), (hosts[1], V2(w / 2, 0), V2(0, 1))]
        case .drum:
            let len = Box2(bag.piece(.side)!.stitch).maxX
            return body.parts.count == 3 ? [(hosts[0], V2(2, 0), V2(0, 1)), (hosts[1], V2(2, 0), V2(0, 1))] : [(hosts[0], V2(2, 0), V2(0, 1)), (hosts[0], V2(len / 2, 0), V2(0, 1))]
        default: return [(hosts[0], V2(2, 0), V2(0, 1)), (hosts[1], V2(2, 0), V2(0, 1))]
        }
    }
    /// Where along the seams a point lies, 0...1.
    private static func meets(_ runs: [(host: Int, path: [V2])], _ host: Int, _ q: V2) -> Double {
        let total = runs.reduce(0) { $0 + Reel.long($1.path) }
        var before = 0.0, best = (d: Double.infinity, s: 0.0)
        for r in runs {
            let l = Reel.long(r.path)
            if r.host == host { let s = share(of: q, in: [r.path]), d = (along(r.path, s * l).p - q).length; if d < best.d { best = (d, (before + s * l) / total) } }
            before += l
        }
        return best.s
    }

    /// Straps, or the flap, that already hang from the top edge. `lift` puts them in their final place.
    private static func hangers(_ r: Reel, _ body: BagBody, _ out: [Int], lift: Act, close: Act? = nil, alpha: @escaping Reel.Fade = Reel.shown, free: @escaping Reel.Fade = Reel.shown) {
        let bag = body.bag, s = bag.spec, sa = r.sa
        switch body.kind {
        case .box, .pillow:
            guard s.pattern == .tote else { return }
            let sw = Drafter.strapWidth(s.w), h = half(bag), mid = s.w / 2 + s.d / 2, path = loop(V2(mid - h, -sa), V2(mid + h, -sa), s.extra + 2 * sa), total = Reel.long(path)
            for copy in 0...1 {
                let host = r.film.sheets[out[copy]], way: Double = copy == 0 ? 1 : -1
                r.sheet(Lattice.rect(V2(0, 0), V2(total, sw)), .strap, .strap, cell: sw / 2, alpha: alpha) { q, t in
                    let g = along(path, q.x), m = g.p + g.n * (q.y - sw / 2), hang = host.pose(m, t) + host.up(m, t) * 2.4, e = lift(t)
                    if e <= 0 { return hang }
                    // swings outwards and up around the top edge
                    let edge = host.pose(V2(m.x, 0), t), a = Double.pi * e, d = max(0, m.y)
                    let swung = edge + V3(0, -cos(a) * d, way * (sin(a) * d + 2.4 * (1 - e))), rest = edge + V3(0, -d, way * 2.4)
                    return swung + (hang - rest) * (1 - e)
                }
            }
        case .satchel, .sleeve:
            if body.kind == .satchel { ringTabs(r, body, out, lift: lift, alpha: alpha, free: free) }
            let sleeve = body.kind == .sleeve, shape = sleeve ? flapShape(body) : outline(bag.piece(.flap)!, .stitch), fw = Box2(shape).maxX + Box2(shape).minX, long = Box2(shape).maxY
            let d = sleeve ? s.d + 10 : s.d, back = r.film.sheets[out[1]], w = sleeve ? body.wide : s.w, top = sleeve ? s.extra : 0
            let curl = Curl(long) { u, t in
                func bend(_ a: Act) -> Double { Ease.smooth(a.raw(t) * 1.35 - 0.35 * (1 - u)) }
                let over = Ease.smooth((u * long - d + 9) / 18), shut = -0.5 * Double.pi * over
                guard let close else { return Ease.mix(1.5 * Double.pi, shut, bend(lift)) }
                return Ease.mix(Ease.mix(1.5 * Double.pi, 0.5 * Double.pi, bend(lift)), shut, bend(close))
            }
            r.sheet(shape, .cloth(.outer, wrong: false), .cloth(.lining, wrong: false), cell: 9, alpha: alpha) { q, t in
                let m = V2(w / 2 - (q.x - fw / 2), top + q.y)
                if lift(t) <= 0 {
                    // a flap longer than the bag is folded up at the bottom, between itself and the bag
                    let low = body.tall - 16, over = m.y - low
                    if sleeve || over < -8 { return back.pose(m, t) + back.up(m, t) * 2.6 }
                    let v = V2(m.x, low - Ease.bend(over, 6))
                    return back.pose(v, t) + back.up(v, t) * (3.4 - 2.2 * Ease.smooth(over / 16 + 0.5))
                }
                let edge = back.pose(V2(m.x, top), t), g = curl.at(q.y, t), e = lift(t)
                // a pouch is thinner at its sides
                let thick = sleeve ? min(1, (2 * abs(edge.z) + 6) / d) : 1
                return V3(edge.x, edge.y + g.y + (sleeve ? 0 : 3 * e), edge.z + g.z * thick - 2.6 + (sleeve ? 2.6 : 1.5) * e)
            }
        case .drum:
            sling(r, body, lift: lift, alpha: alpha) { v, t in
                // follows the outside piece it is sewn to
                let len = Box2(bag.piece(.side)!.stitch).maxX, host = r.film.sheets[out[0]], n = body.parts.count == 3 ? len : len / 2, m = V2(min(n - 1, max(1, v.x)), v.y)
                return host.pose(m, t) + host.up(m, t) * 2.4
            }
        default: return
        }
    }

    /// The two loops with their rings, basted to the ends of the side strip.
    private static func ringTabs(_ r: Reel, _ body: BagBody, _ out: [Int], lift: Act, alpha: @escaping Reel.Fade, free: @escaping Reel.Fade = Reel.shown) {
        let bag = body.bag, d = bag.spec.d, sa = r.sa, tab = bag.piece(.tab)!, sw = tab.stitch[2].y / 4, long = tab.cutBox.w / 2, run = Box2(bag.piece(.gusset)!.stitch).maxX, host = r.film.sheets[out[2]]
        for left in [true, false] {
            let x0: Double = left ? -sa : run + sa, dir: Double = left ? 1 : -1, rim: Double = left ? 0 : run
            func place(_ q: V2, _ t: Double) -> V3 {
                let m = V2(x0 + dir * q.x, d / 2 + q.y), hang = host.pose(m, t) + host.up(m, t) * 2.8, e = lift(t)
                if e <= 0 { return hang }
                let edge = host.pose(V2(rim, m.y), t), way: Double = edge.x < 0 ? -1 : 1, a = Double.pi * e, u = max(0, q.x - sa)
                let swung = edge + V3(way * (sin(a) * u + 2.8 * (1 - e)), -cos(a) * u, 0), rest = edge + V3(way * 2.8, -u, 0)
                return swung + (hang - rest) * (1 - e)
            }
            let sheet = r.film.sheets[r.sheet(Lattice.rect(V2(0, -sw / 2), V2(long, sw / 2)), .strap, .strap, cell: 5, alpha: alpha, place)]
            r.prop(.ring(sw + 5), alpha: { t in alpha(t) * free(t) }) { t in
                let a = sheet.pose(V2(long - 1, 0), t), b = sheet.pose(V2(long, 0), t)
                return (a, sheet.up(V2(long - 4, 0), t), (b - a).unit)
            }
        }
    }

    /// The flap of the sleeve on its own, measured from the edge it hangs from.
    private static func flapShape(_ body: BagBody) -> [V2] {
        let f = body.bag.spec.extra
        return Lattice.clip(body.bag.piece(.back)!.stitch, V2(0, f), V2(0, -1)).map { V2(body.wide - $0.x, f - $0.y) }
    }

    /// The bucket's strap: hanging down in front, both ends at the sides; `lift` raises it into an arch.
    private static func sling(_ r: Reel, _ body: BagBody, lift: Act, alpha: @escaping Reel.Fade, _ hang: @escaping (V2, Double) -> V3) {
        let s = body.bag.spec, rad = s.w / 2, l2 = Double.pi * rad, sa = r.sa, sw = Drafter.strapWidth(max(s.w, 260))
        let path = loop(V2(0, -sa), V2(l2, -sa), min(s.extra, l2 * 0.75 + s.h * 1.15) + 2 * sa), total = Reel.long(path), h = body.tall
        r.sheet(Lattice.rect(V2(0, 0), V2(total, sw)), .strap, .strap, cell: sw / 2, alpha: alpha) { q, t in
            let g = along(path, q.x), m = g.p + g.n * (q.y - sw / 2), a = hang(m, t), e = lift(t)
            if e <= 0 { return a }
            let u = q.x / total, c = cos(Double.pi * u), x = -(c < 0 ? -pow(-c, 0.75) : pow(c, 0.75)) * rad, top = (total - rad * 1.6) * 0.42
            let up = V3(x, h + top * pow(max(0, sin(Double.pi * u)), 0.8), q.y - sw / 2)
            // out and up, around the line between the two ends
            let bump = sin(Double.pi * e) * sin(Double.pi * u)
            return V3.lerp(a, up, e) + V3(0, 0, bump * rad * 1.1)
        }
    }

    // MARK: Turning right side out

    /// `nested`: the outside already sits right side out inside the lining. Otherwise both lie in a row, joined at the zip.
    private static func turning(_ bag: BagPattern, nested: Bool) -> Film {
        let gap = bag.opening
        var made = BagBody(bag)
        made.apart = 0
        let body = made, s = bag.spec, r = Reel(bag, size: max(body.wide + s.d, body.tall * 1.2)), sleeve = body.kind == .sleeve
        let mouth = V2(Box2(r.piece(body.parts[0].id).stitch).w / 2, 0), h = body.at(body.parts[0].id, 0, mouth, 1).y
        r.look(-20, 22)
        r.wait(0.6)
        let pull = r.act(nested ? 4.6 : 5.6), over = r.act(1.7, after: 0.25), close = r.act(2.0, after: 1.0), push = r.act(2.6, after: 0.6)
        let f0 = nested ? h : -24.0, f1 = 2 * h + 24
        let fold: (Double) -> Double = { t in f0 + (f1 - f0) * pull(t) }
        let squeeze: (Double) -> Double = { t in let f = fold(t); return Ease.smooth((f - (nested ? h * 1.01 : h * 0.25)) / (h * 0.22)) * (1 - Ease.smooth((f - h * 1.86) / (h * 0.14))) }
        let side = body.kind == .satchel ? s.d / 2 : 0, thick: Double = sleeve ? s.d / 2 + 4 : min(s.w, body.tall) * 0.13   // a flat bag bunches up in the opening
        var necks: [(y: Double, kx: Double, kz: Double, reach: Double, z: Double, when: (Double) -> Double)] = [
            (y: 2 * h, kx: min(0.8, gap / body.wide), kz: body.kind == .pillow || sleeve ? min(2, 1 + 8 / thick) : 0.42, reach: h * 0.34, z: -side, when: squeeze)]
        if !nested { necks.append((y: h, kx: 0.72, kz: 0.3, reach: h * 0.3, z: 0, when: { t in let f = fold(t); return Ease.smooth(f / (h * 0.3)) * (1 - Ease.smooth((f - h * 0.8) / (h * 0.2))) })) }
        /// Half the depth of one layer, `d` millimetres away from its top edge.
        func deep(_ x: Double, _ d: Double) -> Double {
            if body.kind == .wedge { return s.d / 2 * min(1, max(0, d) / h) }
            let id = body.parts[0].id, wide = Box2(r.piece(id).stitch).maxX
            return abs(body.at(id, 0, V2(min(wide, max(0, x + wide / 2)), min(body.tall, max(0, d))), 1).z)
        }
        let inner: (V3) -> V3 = { body.shrink($0, body.kind == .drum ? 7 : 4) }, flat = sleeve || body.kind == .pillow
        let sock = Sock(fold: fold, necks: necks, shrink: inner, clear: body.kind == .drum ? 9 : 4, swell: flat ? (gap, 26) : nil,
                        room: flat || body.kind == .wedge ? { x, y in deep(x, nested ? y - h : abs(y - h)) } : nil)
        // the zip stands open while the lining goes in
        let brick = body.kind == .brick, agape: Double = brick ? s.d * 0.22 : min(14, s.w * 0.06), half = body.wide * 0.46
        let hold: (Double) -> Double = { t in Ease.smooth(push.raw(t) * 6) * (1 - Ease.smooth((push.raw(t) - 0.78) / 0.2)) }
        func slot(_ x: Double, _ t: Double) -> Double { agape * hold(t) * max(0, 1 - pow(x / half, 2)) }
        func parted(_ v: V3, _ side: Double, _ t: Double, _ share: Double = 1) -> V3 {
            let d: Double = (v.y - h) / (brick ? 12 : h * 0.22), a: Double = slot(v.x, t) * exp(-d * d) * share
            let near: Double = brick ? max(0, 1 - abs(v.z) / (s.d / 2)) : 1
            return a <= 0 ? v : V3(v.x, v.y, v.z + side * a * near)
        }
        var sink = Sock(fold: { t in 2 * h + 24 - (h + 21) * push(t) }, necks: nested ? [] : [(y: h, kx: body.kind == .wedge ? 0.66 : 0.8, kz: 0.34, reach: h * 0.3, z: 0, when: hold)], round: 5, pushed: true, shrink: inner, clear: flat ? 7 : 4)
        if !nested && (flat || body.kind == .wedge) {
            // the outside got a little smaller when it was turned
            sink.room = { x, y in deep(x, abs(y - h - 5)) - 6 }
            sink.free = false
        }
        /// From the row (outside below, lining above, both wrong side out) to where it is at time `t`.
        func place(_ p: V3, _ t: Double) -> V3 {
            let v = sock(p, t), f = fold(t)
            let y = v.y - f - 25 * Ease.smooth((f - (2 * h - 20)) / 44)
            return rolled(V3(v.x, y, v.z), Double.pi * over(t), about: h)
        }
        /// On which side of the zip a place of the cloth lies.
        func bank(_ id: PieceID, _ copy: Int, lining: Bool) -> Double {
            let z = BagBody.inside(body.at(id, copy, V2(body.wide / 2, body.tall * 0.4), 1)).z
            return (z < 0) == lining ? 1 : -1
        }
        /// Without the flap: that part of the sleeve is shown on its own.
        func shape(_ p: CutPiece) -> [V2] { p.id == .back ? Lattice.clip(p.stitch, V2(0, s.extra), V2(0, 1)) : p.stitch }
        let out = body.parts.map { part -> Int in
            let k = body.breaks(part.id), away = nested ? 0 : bank(part.id, part.copy, lining: false)
            return r.cloth(shape(r.piece(part.id)), .outer, xs: k.xs, ys: k.ys, splits: k.splits) { q, t in
                let v = place(BagBody.inside(body.at(part.id, part.copy, q, 1)), t)
                return nested || push(t) <= 0 ? v : parted(v, away, t)
            }
        }
        let shift = body.kind == .drum ? bagShift(body) : nil
        let lin = body.parts.map { part -> Int in
            let p = r.piece(part.id), k = body.breaks(part.id), away = nested ? 0 : bank(part.id, part.copy, lining: true)
            return r.cloth(shape(p), .lining, xs: k.xs, ys: k.ys, cell: body.kind == .drum ? 8 : nil, splits: k.splits) { q, t in
                var v = BagBody.inside(shift.map { $0(part.id, part.copy, q, push(t), 8 * (1 - close(t))) } ?? body.at(part.id, part.copy, q, 1, slit: 8 * (1 - close(t))))
                v = V3(v.x, 2 * h - v.y, -v.z)
                if push(t) <= 0 { return place(v, t) }
                // now it stands above the outside, right way up, and is pushed down into it
                let g = place(v, push.from)
                let down = Ease.smooth((g.y - (2 * h + 24 - (h + 21) * push(t))) / 10 + 0.5)
                return parted(sink(g, t), away, t, 1 - 0.4 * down)
            }
        }
        if !nested {
            let z = Box2(r.piece(.panel).stitch).w
            for k in [-1.0, 1.0] {
                r.sheet(Lattice.rect(V2(-z / 2, min(0, 5 * k)), V2(z / 2, max(0, 5 * k))), .zip, .zipBack, xs: [-s.w / 2, s.w / 2], cell: 10) { q, t in
                    if brick { return parted(place(ridge(body, q, 1, 0.8), t), k, t) }
                    return parted(place(V3(-q.x, h, q.y * min(1, (z / 2 - abs(q.x)) / 30)), t), k, t)
                }
            }
        }
        let lift = nested ? r.act(1.7, after: -0.7) : .never
        var hem = Act.never, shut = Act.never
        if sleeve {
            // at first the flap hangs from the edge, still wrong side out; it follows the edge through the bag
            let away: (Double) -> Bool = { t in fold(t) > h + min(s.extra + 10, h * 0.45) }, f = s.extra
            let tip = Lattice.clip(r.piece(.back).stitch, V2(0, f), V2(0, -1)).map { V2($0.x, f - $0.y) }
            r.sheet(tip, .cloth(.outer, wrong: true), .cloth(.lining, wrong: true), cell: 9, alpha: { away($0) ? 0 : 1 }) { q, t in
                let e = place(BagBody.inside(body.at(.back, 1, V2(q.x, f), 1)), t)
                return V3(e.x, e.y - q.y, e.z - 1.5 * min(1, q.y / 10))
            }
            hem = r.act(2.6, after: 0.2); shut = r.act(1.9, after: 0.3)
            hangers(r, body, out, lift: lift, close: shut, alpha: { away($0) ? 1 : 0 })
            let flap = r.film.sheets.count - 1
            let shape = r.piece(.back).stitch.filter { $0.y < f - 1 }, inset = Reel.beside([shape], r.piece(.back), -3)[0]
            let turn = hem.from + (hem.to - hem.from) * 0.7
            r.sew([(flap, inset.map { V2(body.wide - $0.x, f - $0.y) })], side: -1, act: Act(from: hem.from, to: turn))
            r.sew([(out[0], [V2(2, 3), V2(body.wide - 2, 3)])], side: 1, act: Act(from: turn, to: hem.to))
        } else {
            // the rings come out last, with the top edge
            hangers(r, body, out, lift: lift, free: { t in Ease.smooth((2 * fold(t) + 34 - 3 * h) / 14) })
        }
        // the opening is sewn shut
        let host = body.kind == .drum ? 0 : (sleeve ? 1 : 0), home = r.piece(body.parts[host].id), foot = Box2(home.stitch)
        let paths = body.kind == .drum ? [[V2(0, 0), V2(0, foot.maxY)]] : Reel.seams(home, [.bottom, .curve])
        let left = Reel.opening(paths, at: body.kind == .drum ? V2(0, foot.maxY * 0.5) : V2(foot.w / 2, foot.maxY), gap).left
        r.look(18, 26, at: over.from + 0.2)
        r.zoom(-14, 52, gap * 0.95, at: close.from - 1.2) { t in r.film.sheets[lin[host]].pose(V2.lerp(left.first ?? V2(0, 0), left.last ?? V2(0, 0), 0.5), min(t, push.from)) }
        r.sew([(lin[host], left)], side: 1, act: close, alpha: Reel.fadeOut(Act(from: push.from + 0.5, to: push.from + 1.2)))
        r.look(-24, 30, at: push.from - 0.2)
        if nested && !sleeve {
            r.wait(0.2)
            let top = r.act(3.6)
            let all = rim(body, out, 3.5)
            r.sew(all, side: 1, act: top)
            r.look(-24, 26, at: lift.from, spin: { t in 330 * top.steady(t) })
        } else if sleeve {
            r.look(16, 34, at: lift.from)
            r.look(20, 26, at: shut.from - 0.2)
            r.clock = shut.to
        }
        return r.finish(hold: 1.6, poster: pull.from + (nested ? 2.3 : 3.2))
    }
    /// The bucket's opening is in the side seam. While it is turned, the cloth slides so that the opening lies on top.
    private static func bagShift(_ body: BagBody) -> (PieceID, Int, V2, Double, Double) -> V3 {
        let s = body.bag.spec, rad = s.w / 2, h = body.tall, all = rad + h, two = body.parts.count == 3, len = Box2(body.bag.piece(.side)!.stitch).maxX, gx = -(rad + h * 0.5) / all
        return { id, copy, q, back, slit in
            // every point as distance from the middle of the base and direction
            var x: Double, y: Double
            if id == .base { let v = body.at(.base, 0, q, 1); x = v.x / all; y = v.z / all } else {
                let share: Double = two ? (Double(copy) + q.x / len) / 2 : q.x / len, d = (rad + h - q.y) / all
                // the edges of the opening stand apart
                let near: Double = min(share, 1 - share) * 2 * Double.pi * rad, k: Double = 1 - pow(2 * (q.y - h / 2) / body.gap, 2)
                let give: Double = k > 0 ? slit * k * Ease.smooth(1 - near / 26) / max(d * all, 1) : 0
                let a: Double = share * 2 * Double.pi - Double.pi / 2 + (share < 0.5 ? give : -give)
                x = sin(a) * d; y = cos(a) * d
            }
            let g = gx * (1 - back), nx = x - g, ny = y, dx = 1 - g * x, dy = -g * y, n = dx * dx + dy * dy
            let ux = (nx * dx + ny * dy) / n, uy = (ny * dx - nx * dy) / n
            let far = (ux * ux + uy * uy).squareRoot() * all, k = far > 1e-6 ? 1 / far : 0
            // rounded edge between base and wall
            let soft = 10.0, over = far - rad, up = over <= -soft ? 0 : (over >= soft ? over : (over + soft) * (over + soft) / (4 * soft)), out = far - up
            return V3(ux * all * k * out, up, uy * all * k * out)
        }
    }

    // MARK: Cuff

    private static func cuff(_ bag: BagPattern) -> Film {
        let body = BagBody(bag), h = body.tall, c = bag.spec.extra, r = Reel(bag, size: max(body.wide + bag.spec.d, h))
        r.look(-26, 26)
        r.wait(0.6)
        let turn = r.act(3.4)
        func roll(_ v: V3, _ t: Double, _ grow: Double) -> V3 {
            let f = h + 14 - (c + 14) * turn(t), u = v.y - f, y = f - Ease.bend(u, 5), out = Ease.smooth(u / 10 + 0.5)
            if out <= 0 { return v }
            let k = 1 + (grow - 1) * out
            return V3(v.x * k, u < -14 ? v.y : y, v.z * k)
        }
        let wide = body.wide / 2
        _ = layer(r, body, .outer, .stitch, inside: false, cell: 9) { v, t in roll(v, t, 1 + 3.0 / wide) }
        _ = layer(r, body, .lining, .stitch, inside: true, cell: 9) { v, t in
            let k = 0.975
            return roll(V3(v.x * k, v.y + 2.5 * (1 - v.y / h), v.z * k), t, (1 + 7.0 / wide) / k)
        }
        r.look(24, 24, at: turn.to - 0.6)
        return r.finish(hold: 2.2, poster: turn.from + 1.9)
    }

    // MARK: Cords

    private static func cords(_ bag: BagPattern) -> Film {
        let body = BagBody(bag), s = bag.spec, h = body.tall, gym = s.pattern == .gym, r = Reel(bag, size: max(body.wide + s.d, h)), low = 25.0, w = Box2(r.piece(.panel).stitch).w
        r.look(-20, 24, room: 1.05)
        r.wait(0.5)
        let first = r.act(3.0), second = r.act(3.0, after: 0.25), knot = r.act(0.8, after: 0.1), pull = r.act(2.2, after: 0.3)
        let size = V3(s.w, h, max(s.d, 30))
        func place(_ v: V3, _ t: Double) -> V3 {
            let e = pull(t)
            return e <= 0 ? v : V3.lerp(v, ClothSim.gather(v, Pinch(y: h - low, amount: 0.62), size), e)
        }
        let p = r.piece(.panel), k = body.breaks(.panel), whole = Lattice.clip(p.stitch, V2(0, low), V2(0, 1))
        let glass: Reel.Fade = { 0.42 + 0.58 * Ease.smooth(($0 - second.to) / 0.8) }
        var hosts: [Int] = []
        for copy in 0...1 {
            let pose: Reel.Pose = { q, t in place(body.at(.panel, copy, q, 1), t) }
            hosts.append(r.cloth(whole, .outer, xs: k.xs, ys: k.ys, pose))
            r.cloth(Lattice.rect(V2(0, 0), V2(w, low)), .outer, xs: k.xs, cell: 8, alpha: glass, pose)
        }
        r.before(hosts.map { ($0, [V2(1, low), V2(w - 1, low)]) }, side: 1)
        for (i, a) in [first, second].enumerated() {
            let left = i == 0, way: Double = left ? -1 : 1, drop = min(h * 0.5, 150)
            /// Out of the opening, once around through both channels, and out again next to the start.
            func path(_ t: Double) -> [V3] {
                var ring: [V3] = []
                for copy in left ? [0, 1] : [1, 0] {
                    for j in 0...18 {
                        let u = Double(j) / 18, x = left ? u * w : (1 - u) * w
                        // right side cord starts at the back and comes round the front
                        let m = place(body.shrink(body.at(.panel, copy, V2(left ? x : w - x, low / 2 + (left ? 3 : -3)), 1), 4), t), k = 1 - 0.22 * pull(t)
                        ring.append(V3(m.x * k, m.y, m.z * k))
                    }
                }
                let gate = ring[0], end = ring[ring.count - 1], e = pull(t)
                func tail(_ g: V3, _ n: Double) -> [V3] {
                    (1...12).map { j in
                        let u = Double(j) / 12
                        let foot = V3(way * (s.w / 2 + 9), 36, 0), bow = sin(Double.pi * u)
                        let loose: V3 = gym ? V3.lerp(g, foot, u) + V3(way * (26 + n * 14) * bow, 0, -30 * bow + n * 8 * bow)
                            : g + V3(way * (12 + 42 * u + n * 14 * u), 10 * sin(Double.pi * min(1, u * 1.6)) - drop * u * u * (n > 0 ? 0.86 : 1), 14 * u * n + 6 * u)
                        if e <= 0 { return loose }
                        // pulled tight the bag has shoulders; the cord hangs over them
                        let end = gym ? foot : V3(way * (s.w / 2 + 26 + n * 14), h - drop * (n > 0 ? 1.0 : 1.14), 6 + 14 * n), over = V3(way * (s.w / 2 + (gym ? 34 : 22) + n * 10), h + 6, 10 * n)
                        let a = V3.lerp(g, over, u), b = V3.lerp(over, end, u)
                        return V3.lerp(loose, V3.lerp(a, b, u), e)
                    }
                }
                return tail(gate, 0).reversed() + ring + tail(end, 1)
            }
            r.rope(gym ? 3 : 2.5) { t in
                let all = path(t), g = a.steady(t)
                return g >= 1 ? all : clipped(all, g)
            }
            r.prop(.pin, alpha: { a.raw($0) > 0 && a.raw($0) < 1 ? 1 : 0 }) { t in
                let c = clipped(path(t), max(a.steady(t), 0.02)), n = c.count
                let q = c[n - 1], d = n > 1 ? (q - c[n - 2]).unit : V3(1, 0, 0)
                return (q + d * 8, V3(0, 1, 0), d)
            }
            r.prop(.knot, alpha: Reel.fadeIn(knot)) { t in let c = path(t); return (c[c.count - 1], V3(0, 1, 0), V3(1, 0, 0)) }
            if !gym { r.prop(.knot, alpha: Reel.fadeIn(knot)) { t in (path(t)[0], V3(0, 1, 0), V3(1, 0, 0)) } }
        }
        if gym {
            for way in [-1.0, 1.0] {
                r.sheet(Lattice.rect(V2(0, 0), V2(44, 20)), .cloth(.outer, wrong: false), .cloth(.outer, wrong: false), cell: 5) { q, _ in
                    let a = q.x / 44 * Double.pi * 2
                    return V3(way * (s.w / 2 + 6.5 - cos(a) * 9), 26 + q.y, sin(a) * 4)
                }
            }
        }
        r.look(18, 34, at: second.from, room: 1.05)
        r.look(-16, 18, at: pull.from - 0.3)
        return r.finish(hold: 1.6, poster: first.from + 1.9)
    }

    /// The first part of a path in space, `share` of its length.
    static func clipped(_ p: [V3], _ share: Double) -> [V3] {
        let total = zip(p, p.dropFirst()).reduce(0) { $0 + ($1.1 - $1.0).length }, goal = total * min(1, max(0, share))
        var out = [p[0]], run = 0.0
        for (a, b) in zip(p, p.dropFirst()) {
            let l = (b - a).length
            if run + l >= goal { out.append(V3.lerp(a, b, (goal - run) / max(l, 1e-9))); return out }
            out.append(b); run += l
        }
        return out
    }

    // MARK: Side strip

    private static func gusset(_ bag: BagPattern, _ cloth: Cloth, gap: Double?) -> Film {
        let p = bag.piece(.panel)!, g = bag.piece(.gusset)!, s = bag.spec, w = s.w, h = s.h, d = s.d, rad = min(w, h) * 0.22, run = Box2(g.stitch).maxX, sa = s.seam
        let r = Reel(bag, size: max(w, h) * 1.25), c = V2(w / 2, h / 2), b = p.cutBox
        r.look(-22, 44)
        r.wait(0.4)
        let come = r.act(1.4), wrap = r.act(2.6, after: 0.1), one = r.act(2.8, after: 0.3), lid = r.act(2.0, after: 0.3), two = r.act(2.8, after: 0.3)
        r.cloth(p.cut, cloth, Reel.up(c))
        let strip = r.cloth([V2(-sa, -sa), V2(run + sa, -sa), V2(run + sa, d + sa), V2(-sa, d + sa)], cloth, xs: [0, run], ys: [0, d], cell: 9, alpha: Reel.fadeIn(Act(from: come.from, to: come.from + 0.6))) { q, t in
            // wrapped from the middle of the bottom towards both ends
            let mid = run / 2, reach = (w / 2 - rad) * 0.6 + (mid - (w / 2 - rad) * 0.6) * wrap(t), off = q.x - mid, k: Double = off < 0 ? -1 : 1
            let e = BagBody.edge(mid + k * min(abs(off), reach), w: w, h: h, r: rad), tangent = V2(e.n.y, -e.n.x) * k, far = max(0, abs(off) - reach)
            let out = max(0, -q.y, q.y - d) + 0.6, up = min(d, max(0, q.y))
            // the near seam allowance is still flat against the strip where it hasn't been laid on yet
            let flat = Ease.smooth(1 - far / 40), at = e.p + tangent * far + e.n * (out * flat)
            let low = up + (1 - flat) * (q.y < 0 ? q.y : max(0, q.y - d))
            return V3(at.x - c.x, 1.2 + max(0, low) + (1 - come(t)) * h * 0.35, at.y - c.y)
        }
        let path = [stride(from: 0.0, through: 1.0, by: 1.0 / 90).map { V2(run * $0, -0.8) }]
        // small cuts in the seam allowance, only where the edge bends
        let bend = Double.pi * rad / 2, straight = h - rad
        let snips = [straight, run - straight - bend].flatMap { a in (1...6).map { a + bend * Double($0) / 7 } }
        r.sew(snips.flatMap { x in [(strip, [V2(x, -sa), V2(x, -2.5)]), (strip, [V2(x, d + sa), V2(x, d + 2.5)])] }, side: -1, .line, tool: .none, act: Act(from: wrap.from + 0.3, to: wrap.to))
        r.before([(strip, [V2(run / 2, -sa), V2(run / 2, -1)]), (strip, [V2(run / 2, d + sa), V2(run / 2, d + 1)])], side: -1, .chalk)
        let holds = [0.5, 0.36, 0.64, 0.2, 0.8, 0.06, 0.94]
        r.pins(holds.map { (strip, V2(run * $0, -sa), V2(0, 1)) }, side: -1, long: 26, from: come.to) { i in one.from + (one.to - one.from) * max(0.02, holds[i] - 0.02) }
        r.sew(path.map { (strip, $0) }, side: -1, act: one)
        let page = Curl.page(b.h, lid)
        let top = r.cloth(p.cut, cloth, alpha: Reel.fadeIn(Act(from: lid.from, to: lid.from + 0.5))) { q, t in
            let m = page.at(q.y - b.minY, t)
            return V3(c.x - q.x, d + 1 + m.y + 1.6 * lid(t), b.minY - c.y - m.z)
        }
        let edge = [Array(p.stitch[1...]) + [p.stitch[0]]]
        let open = gap.map { Reel.opening(edge, at: V2(w / 2, h), $0) }
        r.look(20, 40, at: one.from - 0.4)
        r.look(-18, 42, at: lid.from)
        let marks = [V2(w / 2, h), V2(w, h * 0.45), V2(0, h * 0.45), V2(w - 6, 0), V2(6, 0)], round = open?.sewn ?? edge
        r.pins(marks.map { q in (top, q + (q.y >= h ? V2(0, sa) : (q.x > w - 1 ? V2(sa, 0) : (q.x < 1 ? V2(-sa, 0) : V2(0, -sa)))), q.y >= h ? V2(0, -1) : (q.x > w - 1 ? V2(-1, 0) : (q.x < 1 ? V2(1, 0) : V2(0, 1)))) }, side: -1, long: 26, from: lid.to - 0.15) { i in
            two.from + (two.to - two.from) * max(0.03, min(0.99, share(of: marks[i], in: round)) - 0.02)
        }
        r.sew(round.map { (top, $0) }, side: -1, act: two)
        if let left = open?.left {
            for q in [left.first!, left.last!] { r.sew([(top, [q + V2(0, -10), q + V2(0, 10)])], side: -1, tool: .none, act: Act(from: two.to - 0.4, to: two.to)) }
            r.zoom(-10, 30, 95, at: two.to - 0.1) { _ in V3(0, d, h - c.y) }
            r.wait(0.8)
        }
        return r.finish(hold: 1.4, poster: wrap.from + 1.4)
    }

    // MARK: Turned out through the top, then flap or strap

    private static func rimBaste(_ bag: BagPattern) -> Film {
        let body = BagBody(bag), h = body.tall, s = bag.spec, r = Reel(bag, size: max(body.wide + s.d, h * 1.1)), drum = body.kind == .drum
        r.look(-24, 26)
        r.wait(0.4)
        let pull = r.act(3.0), over = r.act(1.7, after: 0.1), come = r.act(1.8, after: 0.3)
        let sock = Sock(fold: { t in -24 + (h + 48) * pull(t) }, necks: [], shrink: { body.shrink($0, 5) }, clear: 4)
        let shell = layer(r, body, .outer, .stitch, inside: true) { v, t in
            let g = sock(v, t), f = -24 + (h + 48) * pull(t)
            return rolled(V3(g.x, g.y - f - 25 * Ease.smooth((f - h + 20) / 44), g.z), Double.pi * over(t), about: h / 2)
        }
        if drum {
            let seen = Reel.fadeIn(Act(from: come.from, to: come.from + 0.6))
            sling(r, body, lift: .never, alpha: seen) { q, t in
                let a = q.x / (Double.pi * s.w / 2) * Double.pi - Double.pi / 2, k = s.w / 2 + 2.6
                return V3(sin(a) * k, h - q.y + (1 - come(t)) * h * 0.5, cos(a) * k + (1 - come(t)) * 60)
            }
            let strap = r.film.sheets.count - 1, sw = Box2(r.film.sheets[strap].flat).maxY, end = Box2(r.film.sheets[strap].flat).maxX
            for left in [true, false] {
                r.zoom(left ? -62 : 62, 24, 60, at: r.clock - (left ? 0.5 : 0)) { _ in V3((left ? -1 : 1) * s.w / 2, h - 8, 0) }
                r.wait(left ? 0.8 : 1.3)
                let x = left ? 13.0 : end - 13
                r.sew([(strap, [V2(x, 1), V2(x, sw - 1)])], side: r.film.sheets[strap].up(V2(20, sw / 2), 1e4).x < 0 ? 1 : -1, time: 1.0)
            }
            r.look(-20, 26, at: r.clock + 0.2)
            return r.finish(hold: 2.0, poster: pull.from + 1.5)
        }
        ringTabs(r, body, shell, lift: .never, alpha: Reel.fadeIn(Act(from: over.from, to: over.from + 0.1)))
        let p = bag.piece(.flap)!, fw = Box2(p.stitch).w, z = -s.d / 2 - 3
        let flap = r.sheet(p.stitch.map { V2($0.x, $0.y < 0.01 ? -r.sa : $0.y) }, .cloth(.outer, wrong: false), .cloth(.lining, wrong: false), ys: [0], cell: 10, alpha: Reel.fadeIn(Act(from: come.from, to: come.from + 0.6))) { q, t in
            let e = 1 - Ease.smooth(come.raw(t) * 1.3 - 0.3 * q.y / Box2(p.stitch).maxY)
            return V3(q.x - fw / 2, h - q.y + e * h * 0.45, z - e * 90)
        }
        // seen from behind
        r.look(158, 26, at: over.from + 0.4)
        r.zoom(166, 34, fw * 0.62, at: come.to - 0.2) { _ in V3(0, h - 20, z) }
        r.wait(0.5)
        r.sew([(flap, [V2(fw - 2, -r.sa * 0.4), V2(2, -r.sa * 0.4)])], side: -1, time: 2.4)
        r.look(200, 26, at: r.clock + 0.2)
        return r.finish(hold: 2.0, poster: come.from + 1.0)
    }

    private static func flapJoin(_ bag: BagPattern) -> Film {
        let body = BagBody(bag), s = bag.spec, f = s.extra, h = body.tall, w = body.wide, r = Reel(bag, size: max(w, h + f)), mid = (h - f) / 2
        r.look(-14, 50)
        r.wait(0.5)
        let slide = r.act(3.0)
        // the lining lies wrong side out, its opening away from the viewer; it gives a little while the outside goes in
        func give(_ t: Double) -> Double { 0.25 + 1.1 * sin(Double.pi * slide.raw(t)) }
        let lin = layer(r, body, .lining, .cut, inside: true, open: give) { v, t in V3(v.x, v.z * 1.2 + (v.z < 0 ? 0 : 5) + 14 * give(t) * 0.5 + 6, h / 2 - v.y + mid) }
        _ = layer(r, body, .outer, .rim, inside: false, open: { _ in 0.15 }) { v, t in
            // lies on its front: the two right sides of the flap face each other
            V3(v.x * 0.985, v.z * 0.6 + 14 * give(t) * 0.5 + 8.6 + (1 - slide(t)) * 6, h / 2 - v.y + mid - (1 - slide(t)) * (h + f * 0.4) + 1)
        }
        r.look(12, 52, at: slide.to - 0.4)
        r.wait(0.4)
        let back = r.piece(.back)
        let run = r.act(4.2), curve = Reel.seams(back, [.curve]), flapHost = r.film.sheets.count - 1
        // around the flap, then along the front edge
        let flapLen = curve.reduce(0) { $0 + Reel.long($1) }, share = flapLen / (flapLen + w)
        r.sew(curve.map { (flapHost, $0) }, side: -1, act: Act(from: run.from, to: run.from + (run.to - run.from) * share))
        r.sew([(lin[0], [V2(0, 0), V2(w, 0)])], side: -1, act: Act(from: run.from + (run.to - run.from) * share, to: run.to))
        return r.finish(hold: 1.4, poster: slide.from + 1.6)
    }

    // MARK: Long strap

    private static func strapLong(_ bag: BagPattern) -> Film {
        let sw = 25.0, r = Reel(bag, size: 240)
        r.fine = 170
        r.wait(0.3)
        let run = r.act(4.6), one = r.act(1.1, after: 0.3), turn = r.act(1.7, after: 1.0), two = r.act(1.1, after: 0.2), show = r.act(1.7, after: 0.9)
        // the camera steps back first, so the bag is seen whole from the first moment
        let loose = Reel.fadeOut(Act(from: show.from + 0.3, to: show.from + 0.9)), done = Reel.fadeIn(Act(from: show.from + 0.9, to: show.to))
        // from the right through the slider, around the ring, back to the slider's middle bar and around it
        let key = [V2(150, 6), V2(60, 6), V2(30, 5), V2(16, 3), V2(10.5, 3.4), V2(8, 6.5), V2(5, 11), V2(0, 13.2), V2(-4.6, 11.2), V2(-8.4, 5.6), V2(-12, 2.8), V2(-26, 4), V2(-70, 5), V2(-112, 5), V2(-121, 2),
                   V2(-121, -4), V2(-112, -7), V2(-60, -7), V2(-26, -6), V2(-10, -4), V2(0, -1.6), V2(3.6, 1.6), V2(4.6, 5.6), V2(3, 8.8), V2(-1, 9.8), V2(-4.6, 6.6), V2(-7.4, 1.4), V2(-12, -0.6), V2(-26, -1.6), V2(-52, -2.4)]
        let path = smooth(key), all = Reel.long(path), far = 250.0, base = 14.0, tail = 62.0
        let bow = Curl(tail) { u, t in -Double.pi * Ease.smooth(u * tail / 17) * Ease.smooth(turn.raw(t) * 1.3 - 0.3 * (1 - u)) }
        let ribbon = r.sheet(Lattice.rect(V2(0, 0), V2(all + 40 + far - 150 + tail, sw)), .strap, .strap, cell: 6, alpha: loose) { q, t in
            // `q.x` is measured from the leading end
            let lead = 95 + (all - 95) * run.steady(t), at = lead - q.x
            if at >= 0 { let g = along(path, at); return V3(g.p.x, base + g.p.y, q.y - sw / 2) }
            let x = 150 - at, end = 150 + (all + 40 + far - 150 + tail) - lead - tail
            if x <= end { return V3(x, base + 6, q.y - sw / 2) }
            let g = bow.at(x - end, t)
            return V3(end + g.z, base + 6 + g.y, q.y - sw / 2)
        }
        let last = 150 + 40 + far - 150 + 0.0
        // each ring hangs in a loop of the bag by its straight bar; the strap goes round the bow
        let bow2 = (sw + 5) * 0.625
        func ring(_ x: Double, _ way: Double, _ alpha: @escaping Reel.Fade) {
            let bar = x + way * bow2
            r.prop(.ring(sw + 5), alpha: alpha) { _ in (V3(bar, base - 1, 0), V3(0, 1, 0), V3(-way, 0, 0)) }
            let u = [V2(34, -4.4), V2(4, -4.4), V2(-1.5, -3.4), V2(-3.6, 0), V2(-1.5, 3.4), V2(4, 4.4), V2(34, 4.4)], path = smooth(u), long = Reel.long(path)
            r.sheet(Lattice.rect(V2(0, 0), V2(long, sw)), .strap, .strap, cell: 4, alpha: alpha) { q, _ in let g = along(path, q.x); return V3(bar + way * g.p.x, base - 1 + g.p.y, q.y - sw / 2) }
        }
        ring(-117, -1, loose)
        r.prop(.slider(sw + 5), alpha: loose) { _ in (V3(0, base + 6, 0), V3(0, 1, 0), V3(1, 0, 0)) }
        let late = Reel.fadeIn(Act(from: one.to, to: one.to + 0.8))
        ring(last + 2, 1) { late($0) * loose($0) }
        r.zoom(-24, 34, 118, at: 0) { _ in V3(-20, base, 0) }
        r.zoom(-20, 38, 62, at: run.to - 0.5) { _ in V3(-30, base, 0) }
        r.sew([(ribbon, [V2(12, 2), V2(12, sw - 2)])], side: r.film.sheets[ribbon].up(V2(12, 12), 1e4).y > 0 ? 1 : -1, act: one)
        r.zoom(24, 34, 95, at: one.to + 0.1) { _ in V3(last - 30, base, 0) }
        let end = Box2(r.film.sheets[ribbon].flat).maxX - tail
        r.sew([(ribbon, [V2(end - 40, 2), V2(end - 40, sw - 2)])], side: r.film.sheets[ribbon].up(V2(end - 40, 12), 1e4).y > 0 ? 1 : -1, act: two)
        // on the finished bag
        var form = BagBody(bag); form.apart = 0
        let body = form, out = layer(r, body, .outer, .stitch, inside: false, alpha: done) { v, _ in v }, s = bag.spec
        _ = layer(r, body, .lining, .stitch, inside: false, alpha: done) { v, _ in body.shrink(v, 2) }
        hangers(r, body, out, lift: .done, close: .done, alpha: done)
        let top = body.tall + bag.piece(.tab)!.cutBox.w / 2 - r.sa + bow2, x0 = s.w / 2 + 2.8, arch = loop(V2(-x0, 0), V2(x0, 0), 3.0 * max(s.h, s.w)), total = Reel.long(arch)
        r.sheet(Lattice.rect(V2(0, 0), V2(total, sw)), .strap, .strap, cell: 10, alpha: done) { q, _ in let g = along(arch, q.x); return V3(g.p.x, top + g.p.y, sw / 2 - q.y) }
        r.prop(.slider(sw + 5), alpha: done) { _ in let g = along(arch, total * 0.16); return (V3(g.p.x - 1.5, top + g.p.y, 0), V3(-1, 0, 0), V3(0, 1, 0)) }
        r.look(-24, 18, at: show.from - 0.3)
        return r.finish(hold: 2.0, poster: run.from + 3.6)
    }

    /// A rounded path through the given points.
    private static func smooth(_ k: [V2]) -> [V2] {
        var out: [V2] = []
        for i in 0..<(k.count - 1) {
            let a = k[max(i - 1, 0)], b = k[i], c = k[i + 1], d = k[min(i + 2, k.count - 1)]
            for j in 0..<6 {
                let t = Double(j) / 6, t2 = t * t, t3 = t2 * t
                func f(_ p: Double, _ q: Double, _ m: Double, _ n: Double) -> Double {
                    let x: Double = 2 * q + (m - p) * t, y: Double = (2 * p - 5 * q + 4 * m - n) * t2, z: Double = (3 * q - p - 3 * m + n) * t3
                    return 0.5 * (x + y + z)
                }
                out.append(V2(f(a.x, b.x, c.x, d.x), f(a.y, b.y, c.y, d.y)))
            }
        }
        return out + [k[k.count - 1]]
    }

    // MARK: Round base

    /// The side sewn to a tube; with a gap and the base for the lining.
    private static func tube(_ bag: BagPattern, _ cloth: Cloth, gap: Double?) -> Film {
        let body = BagBody(bag), p = bag.piece(.side)!, b = p.cutBox, len = Box2(p.stitch).maxX, two = body.parts.count == 3, l2 = two ? len : len / 2, h = body.tall, rad = bag.spec.w / 2
        let r = Reel(bag, size: max(l2, h)), sa = r.sa
        r.look(-12, 52)
        r.wait(0.35)
        let turn = r.act(2.1), seam = r.act(2.6, after: 0.35), open = r.act(2.4, after: 0.4), pressing = gap == nil, iron = pressing ? r.act(2.6, after: 0.25) : .never
        /// Lying on its side; the outside is rolled until its seam lies on top.
        func lie(_ v: V3, _ t: Double) -> V3 {
            let a: Double = pressing ? quarter * open(t) : 0, x: Double = v.x * cos(a) - v.z * sin(a), y: Double = v.x * sin(a) + v.z * cos(a)
            return V3(x, y + (rad + 2) * Ease.smooth(open(t)) + (l2 / 2 - rad) * sin(a) * (1 - open(t)), h / 2 - v.y)
        }
        // the iron comes from the top edge, the allowances open just ahead of it
        func at(_ t: Double) -> Double { -25 + (h - 20) * iron.steady(t) }
        func made(_ copy: Int, _ q: V2, _ t: Double) -> V3 {
            let spread: Double = pressing && t > iron.from ? Ease.smooth((at(t) + 95 - q.y) / 60) : 0
            return lie(BagBody.inside(body.at(.side, copy, q, open(t), spread: max(spread, pressing && t > iron.from ? 1e-6 : 0))), t)
        }
        var hosts: [Int]
        if two {
            let page = Reel.over(V2(len / 2, h / 2), top: b.minY, long: b.h, turn)
            hosts = [r.cloth(p.cut, cloth, xs: [0, len], ys: [0, h], cell: 11) { q, t in t < turn.to ? page(q, t) : made(0, q, t) }, r.cloth(p.cut, cloth, xs: [0, len], ys: [0, h], cell: 11) { q, t in made(1, q, t) }]
        } else {
            let fold = Crease(at: V2(-l2 / 2, 0), to: V2(-1, 0), act: turn, gap: 2, soft: 60)
            hosts = [r.cloth(p.cut, cloth, xs: [0, l2 - 4, l2, l2 + 4, len], ys: [0, h], cell: 11) { q, t in
                if t < turn.to { return fold(V3(q.x - l2 * 1.5, 0, q.y - h / 2), t) }
                return made(0, q, t)
            }]
        }
        r.look(12, 48, at: turn.to - 0.2)
        let right = [V2(0, -sa + 1), V2(0, h + sa - 1)], mid = V2(0, h * 0.5)
        let cut = gap.map { Reel.opening([right], at: mid, $0) }
        r.sew((cut?.sewn ?? [right]).map { (hosts[0], $0) } + (two ? [(hosts[0], [V2(len, h + sa - 1), V2(len, -sa + 1)])] : []), side: -1, act: seam)
        if let left = cut?.left { gapTicks(r, hosts[0], left, seam.to) }
        r.look(-28, 26, at: open.from - 0.2)
        guard gap != nil else {
            let sheet = r.film.sheets[hosts[0]]
            r.look(-34, 38, at: iron.from - 0.1)
            r.prop(.iron, alpha: { Ease.smooth(($0 - iron.from + 0.25) / 0.4) * (1 - Ease.smooth(($0 - iron.to + 0.1) / 0.5)) }) { t in
                let v = sheet.pose(V2(0, at(t)), t), high = 70 * (1 - Ease.smooth((t - iron.from + 0.25) / 0.7)) + 80 * Ease.smooth((t - iron.to + 0.25) / 0.7)
                return (V3(v.x, v.y + 2.4 + high, v.z), V3(0, 1, 0), V3(0, 0, 1))
            }
            return r.finish(hold: 1.5, poster: turn.from + 1.2)
        }
        // the base closes the end that faces the viewer
        let come = r.act(1.8, after: 0.1), base = bag.piece(.base)!
        let disc = r.cloth(base.cut, cloth, alpha: Reel.fadeIn(Act(from: come.from, to: come.from + 0.5))) { q, t in
            let v = lie(BagBody.inside(body.at(.base, 0, q, 1)), t)
            return V3(v.x, v.y + (1 - come(t)) * 40, v.z + 1.5 + (1 - come(t)) * h * 0.9)
        }
        r.look(-20, 24, at: come.to - 0.6)
        r.wait(0.3)
        r.sew([(disc, base.stitch + [base.stitch[0]])], side: -1, time: 3.4)
        return r.finish(hold: 1.4, poster: come.from + 1.1)
    }

    private static func gapTicks(_ r: Reel, _ host: Int, _ left: [V2], _ t: Double) {
        for q in [left.first!, left.last!] { r.sew([(host, [q + V2(-9, 0), q + V2(9, 0)])], side: -1, tool: .none, act: Act(from: t - 0.4, to: t)) }
    }

    private static func circleSet(_ bag: BagPattern) -> Film {
        let body = BagBody(bag), p = bag.piece(.side)!, base = bag.piece(.base)!, h = body.tall, rad = bag.spec.w / 2, r = Reel(bag, size: rad * 2.6), sa = r.sa, len = Box2(p.stitch).maxX
        r.look(-20, 34)
        r.wait(0.5)
        // upside down and wrong side out: the lower edge is on top
        func stand(_ v: V3) -> V3 { V3(v.x, h - v.y, -v.z) }
        let sides = body.parts.enumerated().filter { $0.element.id == .side }.map { e in
            r.cloth(outline(p, .cut), .outer, xs: [0, len / 2, len], ys: [0, h], cell: 9) { q, _ in stand(BagBody.inside(body.at(.side, e.element.copy, q, 1))) }
        }
        r.before(sides.map { ($0, [V2(0, 0), V2(0, h)]) }, side: -1)
        let snip = r.act(1.8), come = r.act(2.0, after: 0.2)
        let n = max(8, Int(len / 16))
        r.sew(sides.flatMap { s in (1..<n).map { (s, [V2(len * Double($0) / Double(n), h + sa), V2(len * Double($0) / Double(n), h + 2)]) } }, side: -1, .line, tool: .none, act: snip)
        let disc = r.cloth(base.cut, .outer, cell: 9, alpha: Reel.fadeIn(Act(from: come.from, to: come.from + 0.5))) { q, t in
            let v = stand(BagBody.inside(body.at(.base, 0, q, 1))), e = Ease.smooth(come.raw(t) * 1.25 - 0.25 * (q.x / (2 * rad)))
            return V3(v.x, v.y + 1.4 + (1 - e) * rad * 1.3, v.z)
        }
        // four marks on each: they have to meet
        r.before(base.marks.map { m in (disc, [m.a + m.b * (sa - 1), m.a - m.b * 6]) }, side: -1, .chalk)
        let ring = Act(from: come.to + 0.6, to: come.to + 5.0)
        r.zoom(-16, 44, rad * 1.35, at: snip.from - 0.4) { _ in V3(0, h - rad * 0.15, 0) }
        r.zoom(30, 46, rad * 1.22, at: come.to - 0.5, spin: { t in -200 * ring.steady(t) }) { _ in V3(0, h - rad * 0.12, 0) }
        r.clock = ring.to
        quarterPins(r, disc, base, ring, from: come.to - 0.1)
        r.sew([(disc, base.stitch + [base.stitch[0]])], side: -1, act: ring)
        r.look(-20, 30, at: r.clock + 0.1)
        return r.finish(hold: 2.0, poster: come.from + 1.15)
    }

    /// One pin at each of the four marks of a circle, taken out as the needle comes.
    private static func quarterPins(_ r: Reel, _ host: Int, _ p: CutPiece, _ seam: Act, from: Double) {
        let circle = [p.stitch + [p.stitch[0]]], at = p.marks.filter { $0.kind == .notch }
        r.pins(at.map { m in (host, m.a + m.b * (r.sa - 0.5), m.b * -1) }, side: -1, long: 28, from: from) { i in
            let s = share(of: at[i].a, in: circle)
            return seam.from + (seam.to - seam.from) * max(0.02, min(0.97, s - 0.015))
        }
    }

    // MARK: Barrel

    private static func handles(_ r: Reel, _ body: Int, alpha: @escaping Reel.Fade = Reel.shown) {
        let bag = r.bag, s = bag.spec, sw = Drafter.strapWidth(s.w), marks = bag.piece(.body)!.marks.filter { $0.kind == .cross }.map(\.a), host = r.film.sheets[body]
        for (i, pair) in [Array(marks.prefix(2)), Array(marks.dropFirst(2).prefix(2))].enumerated() where pair.count == 2 {
            let away: Double = i == 0 ? -1 : 1
            let path = loop(V2(pair[0].x, 0), V2(pair[1].x, 0), min(s.extra, s.w * 1.1)).map { V2($0.x, pair[0].y - away * ($0.y - 12)) }, total = Reel.long(path)
            r.sheet(Lattice.rect(V2(0, 0), V2(total, sw)), .strap, .strap, cell: sw / 2, alpha: alpha) { q, t in
                let g = along(path, q.x), m = g.p + g.n * (q.y - sw / 2)
                return host.pose(m, t) + host.up(m, t) * 3
            }
        }
    }

    private static func zipTube(_ bag: BagPattern) -> Film {
        let p = bag.piece(.body)!, s = bag.spec, box = Box2(p.stitch), w = box.w, long = box.maxY, sz = -p.cutBox.minY, rad = s.h / 2, r = Reel(bag, size: max(w, long) * 0.9)
        r.look(-14, 50)
        r.wait(0.35)
        let zipIn = r.act(1.5), seam = r.act(2.2, after: 0.35), press = r.act(1.2, after: 0.35), curl = r.act(2.6, after: 0.3), spin = r.act(1.8, after: -0.5), shut = r.act(1.0, after: 0.0), last = r.act(2.4, after: 0.6)
        let mid = long / 2
        /// `y` along the piece, `n` height above its right side.
        func place(_ x: Double, _ y: Double, _ n: Double, _ t: Double) -> V3 {
            let k = max(1e-5, (0.86 * curl(t) + 0.14 * shut(t)) / rad), a = (y - mid) * k, span = min(Double.pi, mid * k)
            let low = (1 - cos(span)) / k
            let z = sin(a) / k + n * sin(a), h = (cos(a) - 1) / k + n * cos(a) + low
            let turn = Double.pi * spin(t)
            if turn <= 0 { return V3(x, h + 3, z) }
            let c = low - 1 / k, dy = h - c
            return V3(x, c + dy * cos(turn) - z * sin(turn) + 3, dy * sin(turn) + z * cos(turn))
        }
        let outline = [V2(-r.sa, 0), V2(w + r.sa, 0), V2(w + r.sa, long), V2(-r.sa, long)]
        let body = r.cloth(outline, .outer, xs: [0, w], cell: 11) { q, t in place(q.x - w / 2, q.y, 0, t) }
        if s.lined { r.cloth(outline, .lining, xs: [0, w], cell: 11) { q, t in place(w / 2 - q.x, q.y, -1.2, t) } }
        handles(r, body)
        let half = tape / 2, flip = Curl.page(tape + 10, press, lead: 0), seen = Reel.fadeIn(Act(from: zipIn.from, to: zipIn.from + 0.5))
        r.sheet(Lattice.rect(V2(-w / 2 - r.sa, -half), V2(w / 2 + r.sa, half)), .zip, .zipBack, cell: 13, alpha: seen) { q, t in
            let e = Ease.smooth(zipIn.raw(t) * 1.5 - 0.5 * (q.x + w / 2) / w), m = -sz + half + q.y
            if press(t) >= 1 { return place(-q.x, -(m - 0), -0.8, t) }
            let g = flip.at(max(m, 0), t), s0 = min(m, 0)
            return place(-q.x, g.z + s0, 0, t) + V3(0, 1.8 * (1 - press(t)) + g.y + (1 - e) * r.size * 0.4, 0)
        }
        r.sew([(body, [V2(w, 1), V2(0, 1)])], side: 1, act: seam, alpha: Reel.fadeOut(press))
        r.look(-24, 34, at: curl.from - 0.3)
        r.sew([(body, [V2(1, 3.5), V2(w - 1, 3.5)])], side: 1, .before, tool: .none, act: Act(from: press.to - 0.4, to: press.to + 0.2))
        r.zoom(-16, 46, w * 0.62, at: shut.from) { _ in V3(0, rad * 2 - 6, 0) }
        r.sew([(body, [V2(1, long - 3.5), V2(w - 1, long - 3.5)])], side: 1, act: last)
        r.look(-28, 26, at: last.to + 0.1)
        return r.finish(hold: 1.9, poster: curl.from + 1.7)
    }

    private static func barrelInside(_ r: Reel, _ body: BagBody, apart: @escaping (Double) -> Double, alpha: @escaping Reel.Fade = Reel.shown) -> [Int] {
        let s = r.bag.spec
        let hosts = body.parts.map { part -> Int in
            let p = r.piece(part.id), side: Double = part.copy == 0 ? -1 : 1
            return r.sheet(p.cut, .cloth(.outer, wrong: false), s.lined ? .cloth(.lining, wrong: false) : .cloth(.outer, wrong: true), xs: part.id == .body ? [0, s.w] : [], cell: 9, alpha: alpha) { q, t in
                let v = BagBody.inside(body.at(part.id, part.copy, q, 1))
                return part.id == .body ? v + V3(0, 6, 0) : v + V3(side * (1.2 + apart(t)), 6, 0)
            }
        }
        r.sheet(Lattice.rect(V2(-s.w / 2, -6.5), V2(s.w / 2, 6.5)), .zip, .zipBack, cell: 12, alpha: alpha) { q, _ in
            let a = q.y / (s.h / 2), k = s.h / 2 - 0.8
            return V3(-q.x, 6 + s.h / 2 + cos(a) * k, sin(a) * k)
        }
        return hosts
    }

    private static func circleEnds(_ bag: BagPattern) -> Film {
        let body = BagBody(bag), s = bag.spec, p = bag.piece(.body)!, e = bag.piece(.end)!, rad = s.h / 2, r = Reel(bag, size: rad * 2.6), around = Box2(p.stitch).maxY
        r.look(-34, 24)
        r.wait(0.4)
        let snip = r.act(1.7), come = r.act(2.0, after: 0.2)
        let hosts = barrelInside(r, body, apart: { (1 - come($0)) * s.w * 0.34 })
        let n = max(10, Int(around / 16))
        r.sew((1..<n).flatMap { i -> [(host: Int, path: [V2])] in let y = around * Double(i) / Double(n); return [(hosts[0], [V2(-r.sa, y), V2(-2, y)]), (hosts[0], [V2(s.w + r.sa, y), V2(s.w + 2, y)])] }, side: -1, .line, tool: .none, act: snip)
        for h in hosts.dropFirst() { r.before(e.marks.map { m in (h, [m.a + m.b * (r.sa - 1), m.a - m.b * 6]) }, side: -1, .chalk) }
        // the end on the left of the picture first
        let ring = Act(from: come.to + 0.7, to: come.to + 4.9)
        r.zoom(-64, 18, rad * 1.3, at: come.to - 0.4) { _ in V3(-s.w / 2, rad + 6, 0) }
        r.clock = ring.to
        let circle = e.stitch + [e.stitch[0]]
        quarterPins(r, hosts[1], e, ring, from: come.to - 0.1)
        r.sew([(hosts[1], circle)], side: -1, act: ring)
        r.look(34, 24, at: ring.to + 0.1)
        r.wait(0.8)
        r.sew([(hosts[2], circle)], side: -1, time: 2.2)
        return r.finish(hold: 1.2, poster: come.from + 1.1)
    }

    private static func bindSeams(_ bag: BagPattern) -> Film {
        let body = BagBody(bag), s = bag.spec, e = bag.piece(.end)!, rad = s.h / 2, r = Reel(bag, size: rad * 2.4), y0 = 6 + rad
        r.look(-34, 24)
        r.wait(0.4)
        let hosts = barrelInside(r, body, apart: { _ in 0 })
        r.before([(hosts[1], e.stitch + [e.stitch[0]]), (hosts[2], e.stitch + [e.stitch[0]])], side: -1)
        let wind = r.act(5.0)
        r.zoom(-58, 20, rad * 1.35, at: 0.4) { _ in V3(-s.w / 2, y0, 0) }
        for side in [-1.0, 1.0] {
            let tip = rad + r.sa + 1.5, around = 2 * Double.pi * tip, wide = 11.0
            let tape = r.sheet(Lattice.rect(V2(0, -wide), V2(around, wide)), .bias, .bias, ys: [-1.6, 0, 1.6], cell: 6, alpha: Reel.fadeIn(Act(from: wind.from - 0.4, to: wind.from + 0.3))) { q, t in
                let a = q.x / tip, front = (2 * Double.pi + 0.9) * wind.steady(t), on = Ease.smooth((front - a) / 0.8), d = side * (s.w / 2 + 0.6)
                // folded over the seam allowance; where it hasn't arrived yet it is still open and away from the edge
                let out: Double = tip - abs(q.y) * on + (1 - on) * 26, x: Double = d + q.y * (1 - on) + (q.y < 0 ? -2.4 : 2.4) * on * min(1, abs(q.y) / 1.6)
                return V3(x, y0 + cos(a) * out, sin(a) * out)
            }
            let rim = stride(from: 0.0, through: 1.0, by: 1.0 / 120).map { V2(around * $0, side * (wide - 3.5)) }
            let show: Double = r.film.sheets[tape].up(V2(around / 2, side * 7), 1e4).x * side > 0 ? 1 : -1
            r.sew([(tape, rim)], side: show, tool: side < 0 ? .needle : .none, act: Act(from: wind.from + 0.5, to: wind.to + 0.5))
        }
        r.wait(0.5)
        r.look(30, 24, at: r.clock + 0.1)
        return r.finish(hold: 2.0, poster: wind.from + 2.6)
    }

    // MARK: Raw edges

    private static func neaten(_ bag: BagPattern) -> Film {
        let body = BagBody(bag), s = bag.spec, r = Reel(bag, size: max(body.wide + s.d, body.tall))
        r.look(-24, 36)
        r.wait(0.5)
        switch body.kind {
        case .roll:
            let hosts = barrelInside(r, body, apart: { _ in 0 }), e = bag.piece(.end)!, c = e.stitch + [e.stitch[0]], edge = Reel.beside([c], e, r.sa * 0.55)[0]
            r.before([(hosts[1], c), (hosts[2], c)], side: -1)
            r.zoom(-60, 20, s.h * 0.66, at: 0.6) { _ in V3(-s.w / 2, s.h / 2 + 6, 0) }
            r.wait(0.6)
            r.sew([(hosts[1], edge)], side: -1, time: 4.0, zigzag: true)
            r.look(34, 24, at: r.clock)
            r.wait(0.7)
            r.sew([(hosts[2], edge)], side: -1, tool: .none, time: 1.8, zigzag: true)
        case .drum:
            let h = body.tall, base = bag.piece(.base)!, rad = s.w / 2, c = base.stitch + [base.stitch[0]], side = bag.piece(.side)!, len = Box2(side.stitch).maxX, two = body.parts.count == 3
            let walls = body.parts.filter { $0.id == .side }.map { part in
                r.cloth(outline(side, .cut), .outer, xs: [0, len], ys: [0, h], cell: 9) { q, _ in
                    let v = BagBody.inside(body.at(.side, part.copy, q, 1, spread: 1)); return V3(v.x, h - v.y, -v.z)
                }
            }
            let disc = r.cloth(base.cut, .outer, cell: 9) { q, _ in let v = BagBody.inside(body.at(.base, 0, q, 1)); return V3(v.x, h - v.y + 1.4, -v.z) }
            r.before([(disc, c)], side: -1)
            // the side seam first: both allowances, one after the other
            let off = r.sa * 0.55, a = [V2(-off, h - 4), V2(-off, -side.allow[0])], b = [V2(len + off, -side.allow[0]), V2(len + off, h - 4)], up = r.act(1.9, after: 0.5), down = r.act(1.9, after: 0.35)
            r.zoom(68, 16, max(h * 0.42, 70), at: 0.5, on: follow(r, walls[0], a, up, keep: 0.6))
            r.sew([(walls[0], a)], side: 1, act: up, zigzag: true)
            r.sew([(walls[two ? 1 : 0], b)], side: 1, act: down, zigzag: true)
            if two { r.sew([(walls[1], a), (walls[0], b)], side: 1, tool: .none, act: down, zigzag: true) }
            r.clock += 0.8
            let ring = r.act(4.2)
            r.zoom(20, 44, rad * 1.25, at: ring.from - 0.8, spin: { t in -150 * ring.steady(t) }) { _ in V3(0, h - rad * 0.12, 0) }
            r.sew([(disc, Reel.beside([c], base, off)[0])], side: -1, act: ring, zigzag: true)
        default:
            let p = r.piece(.panel), h = body.tall, boxed = body.kind == .box, k = body.breaks(.panel), seams = sideSeams(p, bag), edge = Reel.beside(seams, p, r.sa * 0.55), all = edge.flatMap { $0 }
            // lying on its back, seams pressed open; every allowance gets its own row
            let hosts = [0, 1].map { copy in
                r.cloth(p.cut, .outer, xs: k.xs, ys: k.ys, splits: k.splits) { q, _ in
                    let v = BagBody.inside(body.at(.panel, copy, q, boxed ? 1 : 0, spread: boxed ? 1 : 0)); return V3(v.x, v.z + body.c + 2, h / 2 - v.y)
                }
            }
            r.before(seams.map { (hosts[0], $0) } + seams.map { (hosts[1], $0) }, side: -1)
            let first = r.act(4.4, after: 0.6), face: Double = boxed ? 1 : -1
            r.zoom(-46, 34, max(r.size * 0.3, 75), at: 0.5, spin: { t in 92 * Ease.smooth((first.raw(t) - 0.25) * 1.6) }, on: follow(r, hosts[0], all, first, keep: 0.96))
            r.sew(edge.map { (hosts[0], $0) }, side: face, act: first, zigzag: true)
            r.sew(edge.map { (hosts[1], $0) }, side: face, tool: .none, act: boxed ? Act(from: first.from + 0.25, to: first.to + 0.25) : first, zigzag: true)
            if boxed {
                // then the short seams at the corners, both layers together
                for right in [true, false] { r.before(boxSeam(body, hosts, right: right, at: 0), side: -1) }
                let fin = r.act(1.9, after: 0.9), other = r.act(1.0, after: 0.1)
                r.zoom(52, 30, max(s.d * 0.85, 60), at: fin.from - 0.8) { t in boxPoint(r, body, hosts, right: false, t) }
                r.sew(boxSeam(body, hosts, right: false, at: r.sa * 0.5), side: -1, act: fin, zigzag: true)
                r.sew(boxSeam(body, hosts, right: true, at: r.sa * 0.5), side: -1, tool: .none, act: other, zigzag: true)
            }
        }
        r.look(-20, 34, at: r.clock + 0.1)
        return r.finish(hold: 1.8, poster: 3.2)
    }

    /// The barrel comes out through its own zip.
    private static func turnOut(_ bag: BagPattern) -> Film {
        let body = BagBody(bag), s = bag.spec, d = s.h, r = Reel(bag, size: max(s.w, d * 1.5))
        r.look(-26, 26)
        r.wait(0.5)
        let pull = r.act(4.4), over = r.act(1.8, after: 0.15)
        let fold: (Double) -> Double = { t in -24 + (d + 48) * pull(t) }
        let sock = Sock(fold: fold, necks: [(y: d, kx: 0.62, kz: 0.34, reach: d * 0.36, z: 0, when: { t in let f = fold(t) / d; return Ease.smooth(f / 0.25) * (1 - Ease.smooth((f - 0.82) / 0.2)) })])
        func world(_ v: V3, _ t: Double) -> V3 {
            let g = sock(BagBody.inside(v), t), f = fold(t), y = g.y - max(0, f) - 25 * Ease.smooth((f - d + 20) / 44)
            return rolled(V3(g.x, y, g.z), Double.pi * over(t), about: d / 2)
        }
        var first = 0
        for (i, part) in body.parts.enumerated() {
            let host = r.sheet(outline(r.piece(part.id), .stitch), .cloth(.outer, wrong: false), s.lined ? .cloth(.lining, wrong: false) : .cloth(.outer, wrong: true), cell: 9) { q, t in world(body.at(part.id, part.copy, q, 1), t) }
            if i == 0 { first = host }
        }
        r.sheet(Lattice.rect(V2(-s.w / 2, -5), V2(s.w / 2, 5)), .zip, .zipBack, cell: 12) { q, t in world(V3(q.x, d, q.y), t) }
        handles(r, first)
        r.look(24, 26, at: over.from)
        return r.finish(hold: 1.8, poster: pull.from + 2.3)
    }
}
