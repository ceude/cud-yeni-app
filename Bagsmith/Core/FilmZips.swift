import Foundation

/// Zips: between two layers, around the edge, across the ends.
extension FilmMaker {
    /// A camera that goes along with the needle: a point on a sheet, `share` of the way through `act`.
    static func follow(_ r: Reel, _ host: Int, _ path: [V2], _ act: Act, keep: Double = 0.8) -> (Double) -> V3 {
        let sheet = r.film.sheets[host], total = Reel.long(path)
        return { t in
            let u = 0.5 + (act.steady(t) - 0.5) * keep
            return sheet.pose(along(path, total * u).p, t)
        }
    }

    /// Zip, outside and lining in one seam, opened and stitched beside the teeth; then the same on the other side of the zip.
    static func zipSew(_ bag: BagPattern) -> Film {
        let p = bag.piece(.panel)!, box = Box2(p.stitch), sz = -p.cutBox.minY, w = box.w, h = box.h, cx = w / 2, r = Reel(bag, size: max(w, h * 1.25))
        r.fine = min(r.size, 260)
        r.look(-14, 48)
        r.wait(0.25)
        let bring = r.act(1.1), flip = r.act(1.2, after: 0.3), lin = r.act(1.7, after: 0.25), pinA = r.clock
        r.wait(0.55)
        let seamA = r.act(2.1), swing = r.act(1.8, after: 0.3), tuckA = r.act(1.5, after: -0.1), topA = r.act(1.5, after: 0.3)
        let under = r.act(1.5, after: 0.6), over = r.act(1.7, after: 0.05), pinB = r.clock
        r.wait(0.55)
        let seamB = r.act(2.0), openB = r.act(2.0, after: 0.3), topB = r.act(1.5, after: 0.3)
        let lift = 10.0, outline = p.cut, half = tape / 2, zipLen = w + 2 * r.sa
        // z = 0 is the first seam, `far` the second one; the first outside panel lies towards the viewer
        let far = -(tape - 2 * sz), edge = far - sz
        let fold = Crease(at: V2(0, 0), to: V2(0, -1), act: swing, gap: 1.2, soft: 2)
        let o1 = r.cloth(outline, .outer, ys: [0]) { q, t in fold(V3(q.x - cx, lift, q.y), t, base: lift, down: true) }
        // the zip comes with its teeth up and is turned over: face down on the right side of the outside
        let zipTurn = Curl.page(tape + 12, swing, lead: 0)
        let zip = r.sheet(Lattice.rect(V2(-zipLen / 2, -half), V2(zipLen / 2, half)), .zip, .zipBack, cell: 14, alpha: Reel.fadeIn(Act(from: bring.from, to: bring.from + 0.5))) { q, t in
            let s = -sz + half + q.y
            if t < swing.from {
                let a = Double.pi * (1 - flip(t)), high = 30 * (1 - Ease.smooth((flip.raw(t) - 0.35) / 0.65))
                return V3(-q.x, lift + 1.6 + q.y * sin(a) + high + (1 - bring(t)) * 40, -sz + half + q.y * cos(a) - (1 - bring(t)) * 70)
            }
            let g = zipTurn.at(max(s, 0), t)
            let z: Double = s < 0 ? (swing(t) < 0.5 ? s : -s * 0.3) : g.z
            return V3(-q.x, lift + 1.6 - 3.0 * swing(t) + g.y, z)
        }
        pull(r, zip, at: zipLen / 2 - r.sa - 16, alpha: Reel.fadeIn(Act(from: bring.from, to: bring.from + 0.5)))
        let sheetTurn = Curl.page(h, swing, lead: 0.35), page = Curl.page(h + sz, lin)
        let l1 = r.cloth(outline, .lining, ys: [0]) { q, t in
            if t < swing.from {
                let g = page.at(q.y + sz, t)
                return V3(cx - q.x, lift + 3 * lin(t) + g.y, -sz - g.z)
            }
            if t < tuckA.from {
                let g = sheetTurn.at(max(q.y, 0), t), s = min(q.y, 0)
                return V3(cx - q.x, lift + 3 * (1 - swing(t)) + g.y + 0.6 * swing(t), g.z + s * (1 - 2 * swing(t)))
            }
            // then folded back underneath, wrong sides together
            let g = FilmMaker.tuck(max(q.y, 0), (h + 14) * (1 - tuckA(t)))
            return V3(cx - q.x, lift + 0.6 - 4 * g.low, g.along)
        }
        // the other side: lining underneath with its right side up, outside on top with its right side down
        let l2 = r.cloth(outline, .lining, ys: [0], alpha: Reel.fadeIn(Act(from: under.from, to: under.from + 0.5))) { q, t in
            let settle = 4.4 * Ease.smooth((openB.raw(t) - 0.75) / 0.25)
            if t < openB.from || q.y < 0 { return V3(q.x - cx, lift - 5 + settle, far + q.y + (1 - under(t)) * (h * 0.9 + 60)) }
            let g = FilmMaker.tuck(q.y, (h + 14) * (1 - openB(t)))
            return V3(q.x - cx, lift - 5 - 3 * g.low + settle, far - g.along)
        }
        let cover = Curl.page(h + sz, over), uncover = Curl.page(h, openB, lead: 0.35)
        let o2 = r.cloth(outline, .outer, ys: [0], alpha: Reel.fadeIn(Act(from: under.from + 0.4, to: under.from + 1.1))) { q, t in
            if t < openB.from { let g = cover.at(q.y + sz, t); return V3(cx - q.x, lift + 3 * over(t) + g.y, edge - g.z) }
            let g = uncover.at(max(q.y, 0), t), e = openB(t)
            return V3(cx - q.x, lift + 3 * (1 - e) + (q.y < 0 ? -0.8 : 0.4) * e + g.y, far + g.z + min(q.y, 0))
        }
        let seam = [V2(w, 0), V2(0, 0)], stops = [0.86, 0.5, 0.14]
        r.pins(stops.map { (l1, V2(w * $0, -sz), V2(0, 1)) }, side: -1, long: 26, from: pinA) { i in seamA.from + (seamA.to - seamA.from) * max(0.05, 1 - stops[i] - 0.05) }
        r.sew([(l1, seam)], side: -1, act: seamA, alpha: Reel.fadeOut(Act(from: tuckA.from, to: tuckA.to)))
        r.sew([(o1, [V2(1, 3), V2(w - 1, 3)])], side: 1, act: topA)
        r.pins(stops.map { (o2, V2(w * $0, -sz), V2(0, 1)) }, side: -1, long: 26, from: pinB) { i in seamB.from + (seamB.to - seamB.from) * max(0.05, 1 - stops[i] - 0.05) }
        r.sew([(o2, seam)], side: -1, act: seamB)
        r.sew([(o2, [V2(1, 3), V2(w - 1, 3)])], side: 1, act: topB)
        _ = l2
        let near = max(58, min(w * 0.3, 90))
        r.zoom(-24, 38, near * 1.25, at: bring.from) { _ in V3(-w * 0.24, lift, 4) }
        r.look(-10, 48, at: lin.from - 0.15)
        r.zoom(-32, 34, near, at: seamA.from - 0.75, on: follow(r, l1, seam, seamA))
        r.look(14, 42, at: swing.from - 0.1)
        r.zoom(-20, 44, near, at: topA.from - 0.55, on: follow(r, o1, [V2(0, 0), V2(w, 0)], topA))
        r.look(-12, 48, at: topA.to - 0.05)
        r.zoom(-32, 34, near, at: seamB.from - 0.75, on: follow(r, o2, seam, seamB))
        r.look(12, 46, at: openB.from - 0.1)
        return r.finish(hold: 1.3, poster: lin.from + 1.0)
    }

    /// The slider of a zip, on its front, `x` along it.
    static func pull(_ r: Reel, _ zip: Int, at x: Double, alpha: @escaping Reel.Fade = Reel.shown) {
        let sheet = r.film.sheets[zip]
        r.prop(.pull, alpha: alpha) { t in
            let up = sheet.up(V2(x, 0), t), a = sheet.pose(V2(x, 0), t), b = sheet.pose(V2(x - 4, 0), t)
            return (a + up * 1.4, up, (b - a).unit)
        }
    }

    /// Outside on outside and lining on lining, the zip in the middle.
    static func zipAround(_ bag: BagPattern, gap: Double, bottomOnly: Bool) -> Film {
        let p = bag.piece(.panel)!, box = Box2(p.stitch), w = box.w, h = p.cutBox.maxY, cx = w / 2, r = Reel(bag, size: max(w, h * 1.7)), z0 = 6.0, lift = 9.0
        let outline = Lattice.clip(p.cut, V2(0, 0), V2(0, 1)), k = BagBody(bag).breaks(.panel), clipped = bag.spec.pattern == .pouch
        r.look(-14, 52)
        r.wait(0.3)
        let unzip = r.act(1.3), turn = r.act(2.3, after: 0.2), slide = Act(from: turn.from + 0.2, to: turn.to + 0.3)
        r.clock = slide.to
        let page = Curl.page(h, turn), tags: [SeamTag] = bottomOnly ? [.bottom] : [.side, .bottom], pinned = r.clock
        r.wait(0.3)
        let seam = r.act(bottomOnly ? 2.6 : 4.2, after: 0.35), puff = bottomOnly ? r.act(1.6, after: 0.3) : .never, snip = clipped ? r.act(1.5, after: 0.7) : .never
        func arch(_ q: V2, _ t: Double) -> Double { bottomOnly ? puff(t) * min(h * 0.22, 40) * sin(Double.pi * min(1, max(0, q.y / box.h))) : 0 }
        let poses: [Reel.Pose] = [
            { q, _ in V3(q.x - cx, lift, z0 + q.y) },
            { q, t in
                let g = tuck(q.y, (h + 14) * slide(t))
                return V3(cx - q.x, lift - 5 - 3 * g.low, z0 + g.along - 2 * z0 * slide(t))
            },
            { q, t in V3(q.x - cx, lift - 2.5 + arch(q, t), -z0 - q.y) },
            { q, t in
                let g = page.at(q.y, t)
                return V3(cx - q.x, lift + 2.5 * turn(t) + g.y + arch(q, t), -z0 - g.z + 2 * z0 * turn(t))
            }]
        // the corners that are cut off at the end are pieces of their own
        let cb = p.cutBox, tips: [(at: V2, n: V2)] = clipped ? [(V2(box.minX, box.maxY), V2(-1, 1).unit), (V2(box.maxX, box.maxY), V2(1, 1).unit)] : []
        let main = tips.reduce(outline) { Lattice.clip($0, $1.at + $1.n * 3.2, $1.n * -1) }
        let hosts = poses.enumerated().map { i, pose in r.cloth(main, i == 0 || i == 3 ? .outer : .lining, xs: k.xs, ys: k.ys, pose) }
        for (i, pose) in poses.enumerated() {
            for (n, c) in tips.enumerated() {
                let gone = Act(from: snip.from + 0.35 * Double(n) + 0.35, to: snip.from + 0.35 * Double(n) + 1.15), tip = V2(c.n.x < 0 ? cb.minX : cb.maxX, cb.maxY)
                r.cloth(Lattice.clip(outline, c.at + c.n * 3.2, c.n), i == 0 || i == 3 ? .outer : .lining, cell: 6, alpha: Reel.fadeOut(Act(from: gone.from + 0.3, to: gone.to))) { q, t in
                    let e = gone(t)
                    return pose(q, t) + (e > 0 ? (pose(tip, t) - pose(c.at, t)).unit * (16 * e) : V3(0, 0, 0))
                }
            }
        }
        let zl = w + 2 * r.sa, fold = Crease(at: V2(0, 0), to: V2(0, -1), act: turn, gap: 1.6, soft: 3)
        r.sheet(Lattice.rect(V2(-zl / 2, -tape / 2), V2(zl / 2, tape / 2)), .zip, .zipBack, ys: [0], cell: 12) { q, t in fold(V3(q.x, lift - 1, q.y), t, base: lift - 1) }
        r.prop(.pull) { t in (V3(-w / 2 + 14 + (w / 2 - 14) * unzip(t), lift + 1 - 3 * turn(t), 0), V3(0, 1, 0), V3(1, 0, 0)) }
        let paths = Reel.seams(p, tags).map { $0.map { V2($0.x, max($0.y, 0)) } }, open = Reel.opening(paths, at: V2(cx, box.maxY), gap)
        r.look(12, 50, at: turn.to - 0.3)
        // starts and ends at the opening in the lining, once around
        let first = bottomOnly ? Act(from: seam.from, to: seam.from + 1.2) : Act(from: seam.from, to: (seam.from + seam.to) / 2)
        let second = bottomOnly ? Act(from: seam.from + 1.3, to: seam.to) : Act(from: first.to, to: seam.to)
        let holds: [V2] = bottomOnly ? [V2(w * 0.25, cb.maxY), V2(w * 0.75, cb.maxY)] : [V2(cb.maxX, box.h * 0.5), V2(cb.minX, box.h * 0.5)]
        for (host, runs, act) in [(hosts[3], paths, first), (hosts[2], open.sewn, second)] {
            r.pins(holds.map { q in (host, q, bottomOnly ? V2(0, -1) : V2(q.x > cx ? -1 : 1, 0)) }, side: -1, from: pinned) { i in
                act.from + (act.to - act.from) * max(0.04, share(of: holds[i], in: runs) - 0.03)
            }
            r.sew(runs.map { (host, $0) }, side: -1, act: act)
        }
        if bottomOnly { r.look(-34, 24, at: puff.from - 0.4) }
        gapMarks(r, hosts[2], open.left, -1, from: seam.to - 0.4)
        if !bottomOnly { r.zoom(-8, 44, gap * 1.1, at: seam.to) { _ in V3(0, 0, -z0 - box.maxY) }; if !clipped { r.wait(0.9) } }
        for (i, c) in tips.enumerated() {
            let a = Act(from: snip.from + 0.35 * Double(i), to: snip.from + 0.35 * Double(i) + 0.35), u = V2(c.n.y, -c.n.x) * (r.sa * 1.5), m = c.at + c.n * 3.2
            for h in [hosts[3], hosts[2]] { r.sew([(h, [m - u, m + u])], side: -1, .line, tool: h == hosts[3] ? .cutter : .none, act: a, alpha: { t in t > a.to + 0.1 ? 0 : 1 }) }
        }
        if clipped {
            r.zoom(-26, 40, 44, at: snip.from - 0.65) { t in poses[3](V2(box.maxX, box.maxY), t) }
            r.look(10, 48, at: snip.to + 0.1)
            r.wait(0.7)
        }
        return r.finish(hold: 1.4, poster: turn.from + 1.2)
    }

    /// The outside is a flat tube with the zip on top, over the bottom seam; the lining hangs on the same zip and is kept out of the way. Then the lining on its own.
    static func tubeEnds(_ bag: BagPattern) -> Film {
        let p = bag.piece(.panel)!, s = bag.spec, box = Box2(p.stitch), w = box.w, round = 2 * (s.h + s.d), r = Reel(bag, size: max(w, round / 2) * 1.1), z0 = Drafter.zipGap / 2, rad = 7.0
        r.fine = min(r.size, 260)
        r.look(-30, 34)
        r.wait(0.4)
        let roll = r.act(2.6), away = r.act(1.4, after: 0.2), pinned = r.clock
        r.wait(0.7)
        let one = r.act(2.2), two = r.act(1.5, after: 0.8), down = r.act(1.2, after: 0.2), three = r.act(1.8, after: 0.5), four = r.act(1.3, after: 0.6), rest = r.act(1.0, after: 0.2)
        let k = BagBody(bag).breaks(.panel)
        /// Position on the flattened tube: `u` runs once around it, 0 in the middle of the top layer.
        func ring(_ u: Double) -> (z: Double, y: Double) {
            let bend = Double.pi * rad, side = round / 2 - bend
            var x = u.truncatingRemainder(dividingBy: round); if x < 0 { x += round }
            if x > round / 2 { let m = ring(round - x); return (-m.z, m.y) }
            if x <= side / 2 { return (x, rad) }
            if x <= side / 2 + bend { let a = (x - side / 2) / rad; return (side / 2 + sin(a) * rad, cos(a) * rad) }
            return (side - (x - bend), -rad)
        }
        /// Both ends are pressed together.
        func press(_ x: Double) -> Double { 1 - 0.75 * Ease.smooth((abs(x) - w / 2 + 40) / 40) }
        func outer(_ x: Double, _ around: Double, _ t: Double) -> V3 {
            let g = ring(around - round / 4 * (1 - roll(t)))
            return V3(x, rad + g.y * press(x), g.z)
        }
        // the lining is the mirror image above: it rolls along on the zip
        let reach = min(w * 0.3, 80)
        func lifted(_ t: Double) -> Double { 2.35 * away(t) - 1.95 * down(t) - 0.4 * rest(t) }
        func lining(_ x: Double, _ around: Double, _ t: Double) -> V3 {
            let turn = round / 4 * (1 - roll(t)), g = ring(around + turn), at = ring(turn), zip = outer(0, 0, t)
            let v = V3(x, zip.y + 2.5 + at.y * 1 - g.y * press(x), zip.z + g.z - at.z), a = lifted(t)
            if a < 0.002 { return v }
            let side: Double = x < 0 ? -1 : 1
            return Crease(at: V2(side * (w / 2 - reach), 0), to: V2(side, 0), act: .done, gap: 20, turn: a, soft: 0)(v, t, base: zip.y + 2.5)
        }
        // wrong side out: x runs the other way
        let outline = Lattice.clip(Lattice.clip(p.cut, V2(0, 0), V2(0, 1)), V2(0, box.maxY), V2(0, -1)), half = k.ys[1], bends = [w / 2 - reach, w / 2 + reach, reach, w - reach]
        func tube(_ c: Cloth, _ place: @escaping (Double, Double, Double) -> V3, _ way: Double) -> [Int] {
            [r.cloth(outline, c, xs: k.xs + bends, ys: k.ys, cell: 9) { q, t in place(way * (w / 2 - q.x), z0 + q.y, t) },
             r.cloth(outline, c, xs: k.xs + bends, ys: k.ys, cell: 9) { q, t in place(way * (q.x - w / 2), -(z0 + q.y), t) }]
        }
        let out = tube(.outer, outer, 1)
        let zip = r.sheet(Lattice.rect(V2(-w / 2 - r.sa, -tape / 2), V2(w / 2 + r.sa, tape / 2)), .zip, .zipBack, cell: 9) { q, t in let v = outer(-q.x, q.y, t); return V3(v.x, v.y - 0.8, v.z) }
        let lin = tube(.lining, lining, -1)
        for h in out { r.before([(h, [V2(0, 3), V2(w, 3)]), (h, [V2(1, box.maxY - 1), V2(w - 1, box.maxY - 1)])], side: -1) }
        // the zip lies exactly over the seam underneath
        for (i, a) in [one, two].enumerated() {
            let x: Double = i == 0 ? w / 2 + r.sa : -w / 2 - r.sa
            r.pins([(zip, V2(x, 0), V2(x > 0 ? -1 : 1, 0))], side: -1, long: 30, from: i == 0 ? pinned : one.to + 0.3) { _ in a.from + (a.to - a.from) * 0.42 }
        }
        func across(_ hosts: [Int], left: Bool, _ act: Act, zipped: Bool) {
            // `left` in the picture; the two pieces of a tube are mirrored
            let lining = hosts == lin, xa = left != lining ? w - 0.5 : 0.5, xb = w - xa
            var runs: [(host: Int, path: [V2])] = [(hosts[1], [V2(xb, half), V2(xb, 0)])]
            if zipped { let x: Double = left ? w / 2 - 0.5 : -w / 2 + 0.5; runs.append((zip, [V2(x, -z0), V2(x, z0)])) }
            runs.append((hosts[0], [V2(xa, 0), V2(xa, half)]))
            // the same stitches on the other face of the tube, where the bottom seam runs: that is the one seen on the lining
            let rear: [(host: Int, path: [V2])] = [(hosts[1], [V2(xb, half + s.h), V2(xb, box.maxY)]), (hosts[0], [V2(xa, box.maxY), V2(xa, half + s.h)])]
            r.sew(runs, side: -1, tool: zipped ? .needle : .none, act: act)
            r.sew(rear, side: -1, tool: zipped ? .none : .needle, act: act)
        }
        let foot = Reel.opening([[V2(1, box.maxY - 1), V2(w - 1, box.maxY - 1)]], at: V2(w / 2, box.maxY), bag.opening)
        for h in lin { r.before(foot.sewn.map { (h, $0) }, side: -1) }
        gapMarks(r, lin[1], foot.left, -1, from: -3)
        across(out, left: true, one, zipped: true)
        across(out, left: false, two, zipped: true)
        across(lin, left: true, three, zipped: false)
        across(lin, left: false, four, zipped: false)
        let near = (s.h + s.d) * 0.62
        func end(_ way: Double, _ high: Double) -> (Double) -> V3 { { _ in V3(way * w / 2, high, 0) } }
        r.look(-24, 36, at: away.from - 0.2)
        r.zoom(-42, 46, near, at: pinned - 0.4, on: end(-1, 8))
        r.zoom(42, 46, near, at: one.to + 0.05, on: end(1, 8))
        r.zoom(-46, 32, near * 1.1, at: down.from + 0.3, on: end(-1, 26))
        r.zoom(46, 32, near * 1.1, at: three.to + 0.05, on: end(1, 26))
        r.look(-28, 34, at: four.to + 0.1)
        return r.finish(hold: 1.3, poster: one.from + 1.4)
    }
}
