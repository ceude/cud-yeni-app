import Foundation

/// Cutting: one piece shown closely, then everything that has to be cut, each piece as often as it is needed.
extension FilmMaker {
    struct Dealt { var piece: CutPiece, cloth: Cloth, copy: Int, turned: Bool, at: V2 }

    /// Every piece of every fabric in rows, true to scale. The first one is the piece that is cut in the film.
    static func dealt(_ bag: BagPattern, first: PieceID) -> [Dealt] {
        let gap = 24.0
        var groups: [[Dealt]] = []
        for cloth in Cloth.allCases {
            var g: [Dealt] = []
            for p in bag.pieces {
                let b = p.cutBox
                for i in 0..<(p.quantity[cloth] ?? 0) { g.append(Dealt(piece: p, cloth: cloth, copy: i, turned: b.h > b.w * 2.5, at: V2(0, 0))) }
            }
            func high(_ d: Dealt) -> Double { d.turned ? d.piece.cutBox.w : d.piece.cutBox.h }
            func lead(_ d: Dealt) -> Bool { cloth == .outer && d.piece.id == first }
            g.sort { a, b in lead(a) != lead(b) ? lead(a) : (high(a) != high(b) ? high(a) > high(b) : a.copy < b.copy) }
            if !g.isEmpty { groups.append(g) }
        }
        func size(_ d: Dealt) -> V2 { let b = d.piece.cutBox; return d.turned ? V2(b.h, b.w) : V2(b.w, b.h) }
        func pack(_ wide: Double) -> (all: [Dealt], size: V2) {
            var out: [Dealt] = [], y = 0.0, most = 0.0
            for g in groups {
                var x = 0.0, row = 0.0
                for d in g {
                    let s = size(d)
                    if x > 0, x + s.x > wide { x = 0; y += row + gap; row = 0 }
                    var e = d; e.at = V2(x + s.x / 2, y + s.y / 2); out.append(e)
                    x += s.x + gap; row = max(row, s.y); most = max(most, x - gap)
                }
                y += row + gap
            }
            return (out, V2(most, y - gap))
        }
        let widest = groups.flatMap { $0 }.map { size($0).x }.max() ?? 100
        var best = pack(widest), score = Double.infinity
        for k in 0...16 {
            let p = pack(widest * (1 + Double(k) * 0.2)), s = max(p.size.x, p.size.y * 0.86)
            if s < score - 1 { score = s; best = p }
        }
        return best.all
    }

    static func cut(_ bag: BagPattern, _ step: SewStep) -> Film {
        let p = step.show.compactMap { bag.piece($0) }.first { !$0.ruler && $0.id != .pocket } ?? bag.pieces[0]
        let b = p.cutBox, c = V2((b.minX + b.maxX) / 2, (b.minY + b.maxY) / 2), r = Reel(bag, size: max(b.w, b.h)), edge = 34.0
        r.look(-14, 56)
        r.wait(0.5)
        let cutting = r.act(3.8), lift = r.act(1.5, after: 0.25), gone = Act(from: lift.from + 0.1, to: lift.from + 1.1)
        r.cloth(Lattice.rect(V2(-b.w / 2 - edge, -b.h / 2 - edge), V2(b.w / 2 + edge, b.h / 2 + edge)), .outer, cell: r.size / 8, alpha: Reel.fadeOut(gone)) { q, t in V3(-q.x, -1 - 14 * gone(t), q.y) }
        let outline = p.cut, path = outline + [outline[0]]
        let host = r.cloth(outline, .outer) { q, t in V3(c.x - q.x, 0, q.y - c.y) }
        r.sew([(host, path)], side: -1, .line, tool: .none, act: cutting, alpha: Reel.fadeOut(lift))
        // the printed pattern lies on top and is taken away like a page
        let page = Curl.page(b.h, Act(from: lift.from, to: lift.to + 0.5), turn: 2.7, lead: 0.9)
        let paper = r.sheet(outline, .paper, .paper, alpha: Reel.fadeOut(Act(from: lift.from + 0.95, to: lift.from + 1.7))) { q, t in
            let g = page.at(b.maxY - q.y, t)
            return V3(q.x - c.x, 1.2 + g.y + 60 * Ease.smooth((t - lift.from - 0.7) / 1.2), b.maxY - c.y - g.z)
        }
        r.before([(paper, Array(path))], side: 1, .line, alpha: Reel.fadeOut(cutting))
        r.before([(paper, p.stitch + [p.stitch[0]])], side: 1, .chalk)
        r.sew([(paper, path)], side: 1, .line, tool: .cutter, act: cutting, alpha: { _ in 0 })
        // marks are copied to the wrong side
        if !p.marks.isEmpty {
            let marks = r.act(1.5, after: 0.35)
            for m in p.marks {
                var lines: [[V2]] = []
                switch m.kind {
                case .notch: let e = edgePoint(m, p); lines = [[e, e - m.b.unit * 9]]
                case .line, .fold: lines = [[clamp(m.a, b), clamp(m.b, b)]]
                case .cross: let k = r.size / 45; lines = [[m.a - V2(k, 0), m.a + V2(k, 0)], [m.a - V2(0, k), m.a + V2(0, k)]]
                }
                r.sew(lines.map { (host, $0) }, side: -1, .chalk, tool: .none, act: marks)
            }
        }
        r.look(10, 50, at: lift.from + 0.4)
        // everything else: the same shape again, in every fabric it is needed in, and the other pieces
        let all = dealt(bag, first: p.id), home = all.first.map(\.at) ?? V2(0, 0), rest = Array(all.dropFirst())
        guard !rest.isEmpty else { return r.finish(hold: 1.2, poster: 2.6) }
        let each = min(0.34, 3.2 / Double(rest.count)), start = r.clock + 0.45
        r.look(-6, 62, at: start - 0.35, room: 1.06)
        for (i, d) in rest.enumerated() {
            let q0 = d.piece.cutBox, m = V2((q0.minX + q0.maxX) / 2, (q0.minY + q0.maxY) / 2), go = Act(from: start + each * Double(i), to: start + each * Double(i) + 1.15), to = d.at - home, twin = d.piece.id == p.id
            let face: Film.Skin = d.cloth == .padding ? .batting : .cloth(d.cloth, wrong: false), back: Film.Skin = d.cloth == .padding ? .batting : .cloth(d.cloth, wrong: true)
            r.sheet(d.piece.cut, face, back, cell: max(16, r.size / 8), alpha: Reel.fadeIn(Act(from: go.from, to: go.from + 0.35))) { q, t in
                let v = d.turned ? V2(-(q.y - m.y), q.x - m.x) : q - m, e = go(t)
                let from = twin ? V2(0, 0) : to + V2(0, -30), at = V2.lerp(from, to, e)
                return V3(at.x + v.x, 1 + (twin ? 46 * sin(Double.pi * e) + 2 * (1 - e) : 60 * (1 - e)), at.y + v.y)
            }
        }
        r.clock = start + each * Double(rest.count - 1) + 1.15
        return r.finish(hold: 2.0, poster: cutting.from + 2.5)
    }

    private static func clamp(_ q: V2, _ b: Box2) -> V2 { V2(min(b.maxX, max(b.minX, q.x)), min(b.maxY, max(b.minY, q.y))) }
    /// Where a notch meets the raw edge.
    private static func edgePoint(_ m: Mark, _ p: CutPiece) -> V2 {
        var s = 0.0
        while s < 60, Geo.contains(p.cut, m.a + m.b.unit * (s + 1)) { s += 1 }
        return m.a + m.b.unit * s
    }
}
