import Foundation

/// Words and measures for the printed pattern, supplied by the app in the user's language.
struct BookVoice {
    var units: Units
    var comma: Bool
    /// Localized string for a key, with arguments filled in.
    var say: (String, [String]) -> String
    /// Height of a wrapped block: text, size in mm, bold, width.
    var height: (String, Double, Bool, Double) -> Double
    func len(_ mm: Double) -> String { units.text(mm, comma: comma) }
    func args(_ a: [StepArg]) -> [String] { a.map { switch $0 { case .len(let v): return len(v); case .num(let n): return String(n) } } }
}

struct BookColors { var outer: Ink, lining: Ink, accent: Ink }

enum PatternBook {
    // MARK: Pieces

    static func title(_ p: CutPiece, _ v: BookVoice) -> String { v.say("piece." + p.id.rawValue, []) }

    static func cutLines(_ p: CutPiece, _ v: BookVoice) -> [String] {
        Cloth.allCases.compactMap { c in p.quantity[c].map { v.say("cut." + c.rawValue, [String($0)]) } }
    }

    static func clothName(_ c: Cloth, _ bag: BagPattern, _ v: BookVoice) -> String {
        if c == .padding, let k = bag.padding { return v.say("notion." + k.rawValue, []) }
        return v.say("cloth." + c.rawValue, [])
    }

    /// Seam allowances in words.
    static func seamText(_ bag: BagPattern, _ v: BookVoice) -> String {
        v.say("book.seam", [v.len(bag.spec.seam)]) + (bag.zipSeam.map { " " + v.say("book.zipseam", [v.len($0)]) } ?? "")
    }

    /// Size to cut, seam allowance included.
    static func sizeText(_ p: CutPiece, _ v: BookVoice) -> String {
        let b = p.cutBox
        if p.id == .base || p.id == .end { return "Ø " + v.len(b.w) }
        return v.units.text(b.w, comma: v.comma, unit: false) + " × " + v.len(b.h)
    }

    /// A piece at full size. `detail` adds lettering for the printed sheet.
    static func draw(_ p: CutPiece, _ v: BookVoice?, bag: String = "", at o: V2, turned: Bool = false, tile: (w: Double, h: Double)? = nil) -> [InkItem] {
        let box = p.cutBox
        func T(_ q: V2) -> V2 { turned ? V2(o.x + (box.maxY - q.y), o.y + (q.x - box.minX)) : V2(o.x + q.x - box.minX, o.y + q.y - box.minY) }
        func D(_ q: V2) -> V2 { turned ? V2(-q.y, q.x) : q }
        var out: [InkItem] = []
        let cut = p.cut
        out.append(.path(p.stitch.map(T), closed: true, fill: nil, stroke: .grey, width: 0.25, dash: [2.5, 1.5]))
        for m in p.marks {
            switch m.kind {
            case .fold: out.append(.line(T(m.a), T(m.b), .blue, 0.3, dash: [6, 1.5, 1, 1.5]))
            case .line: out.append(.line(T(m.a), T(m.b), .black, 0.35))
            case .cross:
                let c = T(m.a)
                out += [.line(c + V2(-4, 0), c + V2(4, 0), .black, 0.35), .line(c + V2(0, -4), c + V2(0, 4), .black, 0.35), .path(Geo.circle(2.5, steps: 24).map { $0 + c }, closed: true, fill: nil, stroke: .black, width: 0.35, dash: [])]
            case .notch:
                let d = D(m.b).unit, s = V2(-d.y, d.x), a = T(m.a)
                // sits on the cut line, pointing into the seam allowance
                let depth = p.stitch.indices.map { i -> Double in
                    let q = T(cut[i]), r = T(cut[(i + 1) % cut.count]), e = r - q, l = e.length
                    guard l > 1e-6 else { return .infinity }
                    let nrm = V2(e.y / l, -e.x / l), t = (q - a).x * nrm.x + (q - a).y * nrm.y, k = d.x * nrm.x + d.y * nrm.y
                    guard k > 0.7 else { return .infinity }
                    let hit = a + d * (t / k), along = ((hit - q).x * e.x + (hit - q).y * e.y) / l
                    return along >= -0.5 && along <= l + 0.5 && t > 0 ? t / k : .infinity
                }.min() ?? .infinity
                if depth < 80 { let e = a + d * depth; out.append(.path([e + s * 2.4, e - s * 2.4, e - d * 4.5], closed: true, fill: .black, stroke: nil, width: 0, dash: [])) }
            }
        }
        out.append(.path(cut.map(T), closed: true, fill: nil, stroke: .black, width: 0.5, dash: []))
        guard let v else { return out }
        // lettering in the middle, or along the strip if it's narrow
        let tb = Box2(cut.map(T)), narrow = tb.h < 46, mid = V2((tb.minX + tb.maxX) / 2, (tb.minY + tb.maxY) / 2)
        var lines: [(String, Double, Bool)] = [(title(p, v), narrow ? 4.2 : 6, true)]
        lines += cutLines(p, v).map { ($0, narrow ? 3 : 4, false) }
        lines.append((sizeText(p, v), narrow ? 3 : 4, false))
        if !bag.isEmpty && !narrow { lines.append((bag, 2.8, false)) }
        let total: Double = lines.reduce(0) { $0 + $1.1 * 1.35 }
        let wide: Double = lines.map { l -> Double in
            let ems: Double = l.0.unicodeScalars.reduce(0) { $0 + ($1.value > 0x2E80 ? 1.05 : (l.2 ? 0.62 : 0.56)) }
            return ems * l.1
        }.max() ?? 0
        let ideal = V2(mid.x + (tb.w > 90 && !narrow ? 12 : 0), mid.y)
        let c0 = place(wide, total, near: ideal, in: tb, cut: cut.map(T), marks: p.marks.flatMap { m -> [V2] in
            let a = T(m.a), b = T(m.b)
            switch m.kind {
            case .cross: return [V2(-4, 0), V2(4, 0), V2(0, 0), V2(0, -4), V2(0, 4)].map { a + $0 }
            case .fold, .line: let n = max(2, Int((b - a).length / 2)); return (0...n).map { a + (b - a) * (Double($0) / Double(n)) }
            case .notch: return []
            }
        }, grain: tb.w > 90 && !narrow ? (turned ? Box2(tb.minX, tb.maxY - tb.h * 0.16 - 3, tb.maxX, tb.maxY) : Box2(tb.minX, tb.minY, tb.minX + tb.w * 0.2 + 3, tb.maxY)) : nil, tile: tile)
        var y = c0.y - total / 2
        for (s, size, bold) in lines { out.append(.label(s, V2(c0.x, y), size, bold: bold, bold ? .black : Ink(0x4A4F60), .center)); y += size * 1.35 }
        if tb.w > 90 && !narrow {
            let gl = min(tb.h * 0.5, 120), dir = turned ? V2(1, 0) : V2(0, 1), c = V2(turned ? mid.x : tb.minX + tb.w * 0.2, turned ? tb.maxY - tb.h * 0.16 : mid.y), half = turned ? min(tb.w * 0.3, 60) : gl / 2
            let a = c - dir * half, b = c + dir * half, s = V2(-dir.y, dir.x)
            out += [.line(a, b, .black, 0.35), .path([a, a + dir * 5 + s * 1.8, a + dir * 5 - s * 1.8], closed: true, fill: .black, stroke: nil, width: 0, dash: []),
                    .path([b, b - dir * 5 + s * 1.8, b - dir * 5 - s * 1.8], closed: true, fill: .black, stroke: nil, width: 0, dash: [])]
        }
        return out
    }

    /// The best middle for a block of lettering: inside the piece, on one page, clear of marks and grain line.
    static func place(_ w: Double, _ h: Double, near ideal: V2, in tb: Box2, cut: [V2], marks: [V2], grain: Box2?, tile: (w: Double, h: Double)?) -> V2 {
        func cost(_ c: V2) -> Double {
            let b = Box2(c.x - w / 2, c.y - h / 2, c.x + w / 2, c.y + h / 2)
            var sum: Double = (c - ideal).length
            let corners = [V2(b.minX, b.minY), V2(b.maxX, b.minY), V2(b.maxX, b.maxY), V2(b.minX, b.maxY)]
            if !corners.allSatisfy({ Geo.contains(cut, $0) }) { sum += 100_000 }
            if let t = tile {
                // page edges carry the joining diamonds, so keep clear of those as well
                let pad = 6.0
                if !Nesting.inOneTile(b.minX - pad, b.maxX + pad, t.w) || !Nesting.inOneTile(b.minY - pad, b.maxY + pad, t.h) { sum += 10_000 }
            }
            if marks.contains(where: { $0.x > b.minX - 2 && $0.x < b.maxX + 2 && $0.y > b.minY - 2 && $0.y < b.maxY + 2 }) { sum += 1_000 }
            if let g = grain, g.intersects(b) { sum += 1_000 }
            return sum
        }
        var best = ideal, least = cost(ideal)
        if least == 0 { return best }
        let nx = max(1, Int(min(60, tb.w / 4))), ny = max(1, Int(min(60, tb.h / 4)))
        for i in 0...nx { for j in 0...ny {
            let c = V2(tb.minX + tb.w * Double(i) / Double(nx), tb.minY + tb.h * Double(j) / Double(ny))
            if (c - ideal).length >= least { continue }
            let k = cost(c)
            if k < least { least = k; best = c }
        } }
        return best
    }

    // MARK: Step pictures

    /// The pieces of a step with the seams to sew picked out in red.
    static func picture(_ step: SewStep, _ bag: BagPattern, _ colors: BookColors, in area: Box2) -> [InkItem] {
        let list = step.show.compactMap { bag.piece($0) }
        guard !list.isEmpty else { return [] }
        var out: [InkItem] = []
        let gap = 5.0, stacked = list.contains { $0.ruler } && list.count > 1
        let n = Double(list.count)
        let cells: [Box2] = list.indices.map { i in
            let d = Double(i)
            if stacked { let h = (area.h - gap * (n - 1)) / n; return Box2(area.minX, area.minY + d * (h + gap), area.maxX, area.minY + d * (h + gap) + h) }
            let w = (area.w - gap * (n - 1)) / n
            return Box2(area.minX + d * (w + gap), area.minY, area.minX + d * (w + gap) + w, area.maxY)
        }
        for (p, cell) in zip(list, cells) {
            let b = p.cutBox, over = step.doubled ? 3.0 : 0
            var k = min((cell.w - over - 1) / b.w, (cell.h - over - 1) / b.h)
            var squash = 1.0
            if p.ruler, b.h * k < 7 { squash = min(7 / (b.h * k), 4) }   // long straps would be hairlines
            k = max(k, 0.001)
            let w = b.w * k, h = b.h * k * squash
            let o = V2((cell.minX + cell.maxX - w + over) / 2 - over / 2, (cell.minY + cell.maxY - h - over) / 2 + over / 2)
            func T(_ q: V2) -> V2 { V2(o.x + (q.x - b.minX) * k, o.y + (q.y - b.minY) * k * squash) }
            let base = step.cloth == .lining && (p.quantity[.lining] ?? 0) > 0 ? colors.lining : colors.outer
            let wrong = Ink.mix(base, .white, 0.62)
            if step.doubled { out.append(.path(p.cut.map { T($0) + V2(over, -over) }, closed: true, fill: base, stroke: .black, width: 0.25, dash: [])) }
            out.append(.path(p.cut.map(T), closed: true, fill: step.doubled ? wrong : Ink.mix(base, .white, 0.18), stroke: .black, width: 0.3, dash: []))
            for m in p.marks where m.kind == .fold { out.append(.line(T(m.a), T(m.b), Ink(0x20243A, 0.45), 0.25, dash: [1.6, 1])) }
            for i in p.stitch.indices where step.sew.contains(p.tags[i]) {
                let a = T(p.stitch[i]), c = T(p.stitch[(i + 1) % p.stitch.count])
                if step.gap, p.tags[i] == .bottom || (p.tags[i] == .side && !p.tags.contains(.bottom)), (c - a).length > 8 {
                    let m0 = V2.lerp(a, c, 0.36), m1 = V2.lerp(a, c, 0.64)
                    out += [.line(a, m0, .red, 0.7, dash: [2, 1]), .line(m1, c, .red, 0.7, dash: [2, 1]),
                            .path(Geo.circle(0.9, steps: 16).map { $0 + m0 }, closed: true, fill: .red, stroke: nil, width: 0, dash: []), .path(Geo.circle(0.9, steps: 16).map { $0 + m1 }, closed: true, fill: .red, stroke: nil, width: 0, dash: [])]
                } else { out.append(.line(a, c, .red, 0.7, dash: [2, 1])) }
            }
            if step.sew.contains(.fold) { for m in p.marks where m.kind == .fold && abs(m.a.x) < 1 { out.append(.line(T(m.a), T(m.b), .red, 0.7, dash: [2, 1])) } }
        }
        return out
    }

    // MARK: Fabric plan drawing

    static func drawPlan(_ plan: FabricPlan, _ colors: BookColors, in area: Box2) -> (items: [InkItem], scale: Double) {
        let k = min(area.w / plan.width, area.h / max(plan.length, 1))
        let w = plan.width * k, h = plan.length * k, o = V2(area.minX, area.minY)
        let base = plan.cloth == .lining ? colors.lining : (plan.cloth == .padding ? Ink(0xD9DCD3) : colors.outer)
        var out: [InkItem] = [.box(Box2(o.x, o.y, o.x + w, o.y + h), fill: Ink.mix(base, .white, 0.72), stroke: .black, width: 0.3)]
        for (p, s) in plan.slots {
            let b = p.cutBox
            let pts = p.cut.map { q -> V2 in
                let l = s.turned ? V2(b.maxY - q.y, q.x - b.minX) : V2(q.x - b.minX, q.y - b.minY)
                return V2(o.x + (l.x + s.x + 10) * k, o.y + (l.y + s.y + 10) * k)
            }
            out.append(.path(pts, closed: true, fill: base, stroke: .black, width: 0.25, dash: []))
        }
        return (out, k)
    }

    // MARK: Pages

    static func finished(_ s: BagSpec, _ v: BookVoice) -> String {
        Catalog.info(s.pattern).dims.filter { $0.kind != .strap && $0.kind != .flap && $0.kind != .cuff }.map { v.units.text(s[$0.field], comma: v.comma, unit: false) }.joined(separator: " × ") + (v.units == .cm ? " cm" : "″")
    }

    static func notionText(_ n: Notion, _ v: BookVoice) -> String {
        let l = n.length.map { v.len($0) } ?? ""
        return v.say("notion." + n.kind.rawValue, n.count > 1 ? [String(n.count), l] : [l])
    }

    static func book(_ bag: BagPattern, name: String, paper: Paper, fabricWidth: Double, strips: Bool, _ v: BookVoice, _ colors: BookColors) -> [InkPage] {
        let sheet: Paper = paper == .roll ? (v.units == .cm ? .a4 : .letter) : (paper == .a3 ? .a4 : paper)
        let W = sheet.size.w, H = sheet.size.h, M = 14.0, inner = W - 2 * M
        let plan = bag.printPlan(paper, strips: strips)
        var pages: [InkPage] = []
        let info = Catalog.info(bag.spec.pattern), number = String(format: "%02d", info.number)
        let size = finished(bag.spec, v)

        // Cover
        var c: [InkItem] = [.box(Box2(0, 0, W, 46), fill: colors.accent), .label(v.say("pattern." + bag.spec.pattern.rawValue, []), V2(M, 11), 11, .white, display: true),
                            .label(name == "" ? size : name + "  ·  " + size, V2(M, 30), 5, .white), .label("Nº " + number, V2(W - M, 11), 11, .white, .right, display: true)]
        c.append(.image("bag", Box2(W - M - 78, 54, W - M, 54 + 78)))
        var y = 56.0
        let left = inner - 84
        c.append(.label(v.say("book.need", []), V2(M, y), 5.2, bold: true)); y += 9
        let plans = Cloth.allCases.compactMap { bag.fabricPlan($0, width: fabricWidth) }
        for f in plans {
            let t = clothName(f.cloth, bag, v) + ": " + v.say("book.buy", [v.units.fabric(f.length, comma: v.comma), v.units == .cm ? "\(Int(fabricWidth / 10)) cm" : v.units.text(fabricWidth)])
            c.append(.label("• " + t, V2(M, y), 3.7, width: left)); y += v.height("• " + t, 3.7, false, left) + 1.6
        }
        for n in bag.notions where n.kind != bag.padding { let t = "• " + notionText(n, v); c.append(.label(t, V2(M, y), 3.7, width: left)); y += v.height(t, 3.7, false, left) + 1.6 }
        let wash = v.say("book.wash", [])
        c.append(.label(wash, V2(M, y + 1.5), 3.2, .grey, width: left)); y += 1.5 + v.height(wash, 3.2, false, left)
        y = max(y + 6, 142)
        c.append(.label(v.say("book.cutlist", []), V2(M, y), 5.2, bold: true)); y += 9.5
        for p in bag.pieces {
            c.append(.label(title(p, v), V2(M, y), 3.8, bold: true))
            c.append(.label(sizeText(p, v), V2(M + inner * 0.34, y), 3.8))
            c.append(.label(cutLines(p, v).joined(separator: ", "), V2(M + inner * 0.6, y), 3.5, width: inner * 0.4))
            y += max(6, v.height(cutLines(p, v).joined(separator: ", "), 3.5, false, inner * 0.4) + 1.6)
            if p.corner > 0 { let t = v.say("book.corner", [v.len(p.corner)]); c.append(.label(t, V2(M + inner * 0.34, y - 0.8), 3.2, .grey, width: inner * 0.64)); y += v.height(t, 3.2, false, inner * 0.64) + 1.2 }
            c.append(.line(V2(M, y), V2(W - M, y), .light, 0.25)); y += 2.6
        }
        let sa = seamText(bag, v)
        c.append(.label(sa, V2(M, y + 1), 3.5, Ink(0x4A4F60), width: inner)); y += v.height(sa, 3.5, false, inner) + 8
        c.append(.label(v.say("book.print", []), V2(M, y), 5.2, bold: true)); y += 9
        for k in ["book.print1", "book.print2", "book.print3"] {
            if k == "book.print3" && plan.pages.count < 2 { continue }
            let t = v.say(k, [v.units == .cm ? "5 cm" : "2″", String(plan.pages.count)])
            c.append(.label(t, V2(M, y), 3.7, width: inner)); y += v.height(t, 3.7, false, inner) + 1.8
        }
        c.append(.label("Bagsmith", V2(W - M, H - 14), 3.6, .grey, .right, display: true))
        pages.append(InkPage(w: W, h: H, items: c))

        // Fabric layout and page map
        var l: [InkItem] = [.label(v.say("book.layout", []), V2(M, 14), 7, display: true)]
        y = 28
        let eachH = (H - 40 - (plan.pages.count > 1 ? 80 : 0)) / Double(max(plans.count, 1)) - 14
        for f in plans where !f.slots.isEmpty {
            l.append(.label(clothName(f.cloth, bag, v) + "  ·  " + v.units.fabric(f.length, comma: v.comma) + " × " + (v.units == .cm ? "\(Int(fabricWidth / 10)) cm" : v.units.text(fabricWidth)), V2(M, y), 4.2, bold: true)); y += 7.5
            let d = drawPlan(f, colors, in: Box2(M, y, W - M, y + eachH))
            l += d.items; y += f.length * d.scale + 9
        }
        if plan.pages.count > 1 {
            l.append(.label(v.say("book.map", [String(plan.pages.count)]), V2(M, y), 4.2, bold: true)); y += 7.5
            let k = min(inner / (Double(plan.cols) * plan.tileW), min(90, H - y - 14) / (Double(plan.rows) * plan.tileH))
            l += map(plan, at: V2(M, y), scale: k)
        }
        pages.append(InkPage(w: W, h: H, items: l))

        // Steps
        var s: [InkItem] = [.label(v.say("book.steps", []), V2(M, 14), 7, display: true)]
        y = 29
        let picW = 50.0, picH = 34.0
        for (i, st) in bag.steps.enumerated() {
            let head = v.say("step.\(st.key).t", []), body = v.say("step.\(st.key).b", v.args(st.args))
            let pic = picture(st, bag, colors, in: Box2(M, y, M + picW, y + picH)), x = M + picW + 7, tw = W - M - x
            let tipKey = "tip.\(st.key)", tip = v.say(tipKey, []), hasTip = tip != tipKey
            let hh = v.height("\(i + 1). " + head, 4.4, true, tw), bh = v.height(body, 3.6, false, tw), th = hasTip ? 2.2 + v.height(tip, 3.3, false, tw - 4) : 0
            let need = max(pic.isEmpty ? 0 : picH, 1 + hh + 1.5 + bh + th) + 7
            var dy = 0.0
            if y + need > H - 14 { pages.append(InkPage(w: W, h: H, items: s)); s = []; dy = 14 - y; y = 14 }
            s += pic.map { $0.shifted(V2(0, dy)) }
            let t = "\(i + 1). " + head
            s.append(.label(t, V2(x, y + 1), 4.4, bold: true, width: tw)); s.append(.label(body, V2(x, y + 2.5 + hh), 3.6, Ink(0x3A3631), width: tw))
            if hasTip {
                let ty = y + 2.5 + hh + bh + 2.2
                s.append(.line(V2(x + 0.6, ty + 0.4), V2(x + 0.6, ty + th - 2.4), colors.accent, 0.7, dash: [2, 1.3]))
                s.append(.label(tip, V2(x + 4, ty), 3.3, Ink(0x6E6860), width: tw - 4))
            }
            y += need
        }
        pages.append(InkPage(w: W, h: H, items: s))
        return pages + tiles(bag, plan, name.isEmpty ? size : name + " · " + size, v)
    }

    /// All pages taped together, with their names.
    static func map(_ plan: PrintPlan, at o: V2, scale k: Double) -> [InkItem] {
        var l = sheetItems(plan, nil, "").map { $0.shifted(o, scale: k) }
        for p in plan.pages {
            let b = Box2(o.x + Double(p.col) * plan.tileW * k, o.y + Double(p.row) * plan.tileH * k, o.x + Double(p.col + 1) * plan.tileW * k, o.y + Double(p.row + 1) * plan.tileH * k)
            l.append(.box(b, stroke: .red, width: 0.25)); l.append(.label(tileName(p), V2(b.minX + 1.2, b.minY + 0.8), 3, bold: true, .red))
        }
        return l
    }

    static func tileName(_ p: (col: Int, row: Int)) -> String { String(UnicodeScalar(UInt8(65 + p.row % 26))) + String(p.col + 1) }

    /// The whole sheet at full size.
    static func sheetItems(_ plan: PrintPlan, _ v: BookVoice?, _ bag: String) -> [InkItem] {
        plan.slots.flatMap { p, s -> [InkItem] in
            if let p { return draw(p, v, bag: bag, at: V2(s.x + 1, s.y + 1), turned: s.turned, tile: plan.paper == .roll ? nil : (plan.tileW, plan.tileH)) }
            guard let v else { return [] }
            let q = v.units == .cm ? 50.0 : 50.8, b = Box2(s.x + 8, s.y + 8, s.x + 8 + q, s.y + 8 + q)
            return [.box(b, stroke: .black, width: 0.4), .label(v.say("book.square", [v.units == .cm ? "5 × 5 cm" : "2 × 2″"]), V2(b.minX + q / 2, b.minY + 12), 3.4, .black, .center, width: q - 6)]
        }
    }

    static func tiles(_ bag: BagPattern, _ plan: PrintPlan, _ label: String, _ v: BookVoice) -> [InkPage] {
        let m = plan.paper.margin
        let sheet = sheetItems(plan, v, label)
        if plan.paper == .roll {
            return [InkPage(w: plan.tileW + 2 * m, h: plan.tileH + 2 * m, items: sheet.map { $0.shifted(V2(m, m)) })]
        }
        let has = Set(plan.pages.map { [$0.col, $0.row] })
        return plan.pages.map { p in
            let o = V2(Double(p.col) * plan.tileW, Double(p.row) * plan.tileH), f = Box2(m, m, m + plan.tileW, m + plan.tileH)
            var out: [InkItem] = [.clip(f, sheet.map { $0.shifted(V2(m - o.x, m - o.y)) })]
            out.append(.box(f, stroke: Ink(0xB4B8C2), width: 0.25))
            // half diamonds that meet their other half on the neighbouring page
            let cx = m + plan.tileW / 2, cy = m + plan.tileH / 2, ink = Ink(0x8A8F9C)
            func half(_ at: V2, _ d: V2, _ text: String) {
                let s = V2(-d.y, d.x)
                out.append(.path([at - s * 5, at + d * 5, at + s * 5], closed: true, fill: .white, stroke: ink, width: 0.3, dash: []))
                out.append(.label(text, at + d * 1.8 + V2(0, -1.3), 2.4, ink, .center))
            }
            if has.contains([p.col + 1, p.row]) { half(V2(f.maxX, cy), V2(-1, 0), "\(p.row + 1).\(p.col + 1)") }
            if has.contains([p.col - 1, p.row]) { half(V2(f.minX, cy), V2(1, 0), "\(p.row + 1).\(p.col)") }
            if has.contains([p.col, p.row + 1]) { half(V2(cx, f.maxY), V2(0, -1), "\(tileName(p).prefix(1))\(p.col + 1)") }
            if has.contains([p.col, p.row - 1]) { half(V2(cx, f.minY), V2(0, 1), "\(tileName((p.col, p.row - 1)).prefix(1))\(p.col + 1)") }
            out.append(.label(tileName(p), V2(f.minX + 2, f.minY + 1.5), 5, bold: true, Ink(0xB4B8C2)))
            out.append(.label("Bagsmith · " + label, V2(f.maxX, f.maxY + 1.6), 2.6, .grey, .right))
            return InkPage(w: plan.paper.size.w, h: plan.paper.size.h, items: out)
        }
    }

    /// One full-size SVG for cutting machines and projectors: cut lines red, fold and stitch lines in their own groups.
    static func cutFile(_ bag: BagPattern) -> String {
        var y = 0.0, w = 0.0
        var cut: [String] = [], stitch: [String] = [], fold: [String] = []
        for p in bag.pieces {
            let b = p.cutBox
            for n in 0..<max(1, p.quantity[.outer] ?? 1) {
                let o = V2(Double(n) * (b.w + 5) - b.minX, y - b.minY)
                cut.append(SVG.render(.path(p.cut.map { $0 + o }, closed: true, fill: nil, stroke: Ink(0xFF0000), width: 0.1, dash: [])))
                stitch.append(SVG.render(.path(p.stitch.map { $0 + o }, closed: true, fill: nil, stroke: Ink(0x00AA00), width: 0.1, dash: [])))
                for m in p.marks where m.kind == .fold { fold.append(SVG.render(.line(m.a + o, m.b + o, Ink(0x0000FF), 0.1))) }
                w = max(w, Double(n + 1) * (b.w + 5))
            }
            y += b.h + 5
        }
        let size = String(format: "width=\"%.2fmm\" height=\"%.2fmm\" viewBox=\"0 0 %.2f %.2f\"", w, y, w, y)
        return "<svg xmlns=\"http://www.w3.org/2000/svg\" \(size)>\n<g id=\"cut\">\n\(cut.joined(separator: "\n"))\n</g>\n<g id=\"stitch\">\n\(stitch.joined(separator: "\n"))\n</g>\n<g id=\"fold\">\n\(fold.joined(separator: "\n"))\n</g>\n</svg>\n"
    }
}

extension Ink {
    static func mix(_ a: Ink, _ b: Ink, _ t: Double) -> Ink {
        var o = a
        o.r += (b.r - a.r) * t; o.g += (b.g - a.g) * t; o.b += (b.b - a.b) * t
        return o
    }
}

/// Fills "%@" and "%1$@" placeholders.
func fillIn(_ s: String, _ args: [String]) -> String {
    var out = s
    for (i, a) in args.enumerated() { out = out.replacingOccurrences(of: "%\(i + 1)$@", with: a) }
    for a in args { if let r = out.range(of: "%@") { out.replaceSubrange(r, with: a) } }
    return out
}
