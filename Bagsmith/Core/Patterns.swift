import Foundation

/// Builds each pattern from the finished size: flat pieces, the same pieces folded in 3D, notions and steps.
enum Drafter {
    static let hem = 40.0        // unlined top: folded 1 cm, then 3 cm
    static let casing = 35.0     // drawstring channel: folded 1 cm, then 2.5 cm
    static let zipGap = 10.0     // the strip of zip you see between two fabric edges
    /// Zips are always sewn this close to the edge; a wider allowance would run into the teeth.
    static func zipSeam(_ sa: Double) -> Double { min(sa, 7) }
    static let vent = 70.0       // side seams stay open this far from the top so cords can come out

    static func build(_ spec: BagSpec) -> BagPattern {
        var s = spec
        if !s.lined { s.pocket = false }   // the pocket is sewn to the lining
        var bag = draft(s)
        // ready-made webbing replaces the strap pieces
        if s.webbing, Catalog.info(s.pattern).canWebbing, let strap = bag.piece(.strap) {
            bag.pieces.removeAll { $0.id == .strap }
            bag.steps.removeAll { $0.key == "strapFold" }
            bag.notions.append(Notion(kind: .webbing, length: strap.cutBox.w * Double(strap.total)))
        }
        return bag
    }

    private static func draft(_ s: BagSpec) -> BagPattern {
        switch s.pattern {
        case .tote: return tote(s)
        case .pouch: return pouch(s)
        case .cosmetic: return cosmetic(s)
        case .boxy: return boxy(s)
        case .drawstring: return drawstring(s)
        case .basket: return basket(s)
        case .sleeve: return sleeve(s)
        case .crossbody: return crossbody(s)
        case .bucket: return bucket(s)
        case .gym: return gym(s)
        case .barrel: return barrel(s)
        }
    }

    // MARK: Shared pieces

    static func strapWidth(_ w: Double) -> Double { w < 250 ? 20 : (w > 420 ? 30 : 25) }

    /// A front or back whose bottom corners are cut out, so the bag gets a flat base when the corners are sewn across.
    static func boxedPanel(_ s: BagSpec, height h: Double, top: Double, topTag: SeamTag, _ q: [Cloth: Int]) -> CutPiece {
        let c = s.d / 2, w = s.w + s.d, sa = s.seam
        if c < 1 {
            var p = CutPiece.rect(.panel, w, h, seam: sa, top: top, tags: [topTag, .side, .bottom, .side], q)
            p.marks = [Mark(kind: .notch, a: V2(w / 2, 0), b: V2(0, -1)), Mark(kind: .notch, a: V2(w / 2, h), b: V2(0, 1))]
            return p
        }
        var p = CutPiece(id: .panel,
                         stitch: [V2(0, 0), V2(w, 0), V2(w, h), V2(w - c, h), V2(w - c, h + c), V2(c, h + c), V2(c, h), V2(0, h)],
                         allow: [top, sa, sa, sa, sa, sa, sa, sa],
                         tags: [topTag, .side, .box, .box, .bottom, .box, .box, .side], quantity: q)
        p.corner = c
        p.marks = [Mark(kind: .notch, a: V2(w / 2, 0), b: V2(0, -1)), Mark(kind: .notch, a: V2(w / 2, h + c), b: V2(0, 1)),
                   Mark(kind: .fold, a: V2(c, h), b: V2(w - c, h))]
        return p
    }

    static func strapPiece(width sw: Double, length: Double, ends: Double, count: Int) -> CutPiece {
        var p = CutPiece(id: .strap, stitch: [V2(0, 0), V2(length, 0), V2(length, sw * 4), V2(0, sw * 4)],
                         allow: [0, ends, 0, ends], tags: [.long, .short, .long, .short], quantity: [.outer: count])
        p.ruler = true
        p.marks = [1, 2, 3].map { Mark(kind: .fold, a: V2(0, sw * $0), b: V2(length, sw * $0)) }
        return p
    }

    static func pocketPiece(_ w: Double, _ h: Double, _ seam: Double) -> CutPiece {
        let pw = min(max(w * 0.5, 100), 180), ph = min(pw * 0.9, h * 0.45)
        var p = CutPiece.rect(.pocket, pw, ph, seam: seam, top: 30, [.lining: 1])
        p.marks = [Mark(kind: .fold, a: V2(0, 0), b: V2(pw, 0))]
        return p
    }

    /// The opening for turning: as wide as a hand if the seam allows, but never most of the seam.
    static func opening(_ want: Double, in seam: Double) -> Double { min(want, (seam * 0.6 / 5).rounded(.down) * 5) }

    static func strapMarks(_ w: Double, _ half: Double, _ sw: Double, _ top: Double) -> [Mark] {
        [-1.0, 1.0].flatMap { side -> [Mark] in
            let x = w / 2 + side * half
            return [Mark(kind: .line, a: V2(x - sw / 2, -top), b: V2(x - sw / 2, 14)), Mark(kind: .line, a: V2(x + sw / 2, -top), b: V2(x + sw / 2, 14))]
        }
    }

    static func flatLitres(_ w: Double, _ h: Double) -> Double { w * h * min(w, h) * 0.18 / 1_000_000 }

    // MARK: 1 Tote

    static func tote(_ s: BagSpec) -> BagPattern {
        let sa = s.seam, sw = strapWidth(s.w), top = s.lined ? sa : hem
        var panel = boxedPanel(s, height: s.h, top: top, topTag: .top, s.lined ? [.outer: 2, .lining: 2] : [.outer: 2])
        let half = max(s.w * 0.22, sw)
        panel.marks += strapMarks(s.w + s.d, half, sw, top)
        if !s.lined { panel.marks.append(Mark(kind: .fold, a: V2(0, 0), b: V2(s.w + s.d, 0))) }
        var pieces = [panel, strapPiece(width: sw, length: s.extra, ends: s.lined ? sa : 2 * (hem - 10), count: 2)]
        let pocket = s.pocket ? pocketPiece(s.w, s.h, sa) : nil
        if let pocket { pieces.append(pocket) }

        var steps = [SewStep(key: "cut", show: s.pocket ? [.panel, .strap, .pocket] : [.panel, .strap])]
        if let pocket { steps.append(pocketStep(pocket, s.h)) }
        steps.append(SewStep(key: "strapFold", args: [.len(sw)], show: [.strap], sew: [.long]))
        if s.lined {
            steps.append(SewStep(key: "strapBaste", show: [.panel], sew: [.top]))
            steps.append(SewStep(key: "sideBottom", args: [.len(sa)], show: [.panel], sew: [.side, .bottom], doubled: true))
            if s.d >= 2 { steps.append(SewStep(key: "boxCorners", args: [.len(sa), .len(s.d)], show: [.panel], sew: [.box], doubled: true)) }
            steps.append(SewStep(key: "liningGap", args: [.len(opening(120, in: s.w))], show: [.panel], cloth: .lining, sew: [.side, .bottom, .box], doubled: true, gap: true))
            steps.append(SewStep(key: "joinTop", args: [.len(sa)], show: [.panel], sew: [.top], doubled: true))
            steps.append(SewStep(key: "turnClose", args: [.len(3)], show: [.panel], cloth: .lining, sew: [.bottom]))
        } else {
            steps.append(SewStep(key: "sideBottom", args: [.len(sa)], show: [.panel], sew: [.side, .bottom], doubled: true))
            if s.d >= 2 { steps.append(SewStep(key: "boxCorners", args: [.len(sa), .len(s.d)], show: [.panel], sew: [.box], doubled: true)) }
            steps.append(SewStep(key: "neaten"))
            steps.append(SewStep(key: "hemTop", show: [.panel], sew: [.top]))
            steps.append(SewStep(key: "strapCross", show: [.strap], sew: [.short]))
        }
        var solid = Solids.openBox(w: s.w, h: s.h, d: s.d)
        if !s.lined { solid.squares = [-half, half].map { (.panel, V2((s.w + s.d) / 2 + $0, 0)) } }
        for z in [1.0, -1.0] {
            solid.straps.append(StrapSpec(a: V3(-half, s.h, z * s.d / 2), b: V3(half, s.h, z * s.d / 2), out: V3(0, 0, z), length: s.extra, width: sw, style: .planar, seat: s.lined ? .between : .hem(29), webbing: s.webbing))
        }
        return BagPattern(spec: s, pieces: pieces, notions: [], steps: steps, solid: solid,
                          litres: s.d < 1 ? flatLitres(s.w, s.h) : s.w * s.h * s.d / 1_000_000)
    }

    static func pocketStep(_ p: CutPiece, _ h: Double) -> SewStep {
        // 6 cm below the top; in a low bag less, so that it stays clear of the bottom
        let b = Box2(p.stitch), below = min(60, (h * 0.25 / 5).rounded(.down) * 5)
        return SewStep(key: "pocket", args: [.len(b.w), .len(b.h), .len(below)], show: [.pocket], cloth: .lining, sew: [.side, .bottom])
    }

    // MARK: 2 Flat zip pouch

    static func pouch(_ s: BagSpec) -> BagPattern {
        let sa = s.seam
        // lying flat, half the zip shows above each panel
        let sz = zipSeam(sa), h = s.h - zipGap / 2
        let panel = CutPiece.rect(.panel, s.w, h, seam: sa, top: sz, tags: [.zip, .side, .bottom, .side], [.outer: 2, .lining: 2])
        let steps = [SewStep(key: "cut", show: [.panel]),
                     SewStep(key: "zipSew", args: [.len(sz)], show: [.panel], sew: [.zip]),
                     SewStep(key: "zipAround", args: [.len(sa), .len(opening(80, in: s.w))], show: [.panel], cloth: .lining, sew: [.side, .bottom], doubled: true, gap: true),
                     SewStep(key: "zipTurn", show: [.panel], cloth: .lining, sew: [.bottom])]
        return BagPattern(spec: s, pieces: [panel], notions: [Notion(kind: .zip, length: s.w + 2 * sa)], steps: steps,
                          solid: Solids.pillow(w: s.w, h: h), litres: flatLitres(s.w, s.h))
    }

    // MARK: 3 Cosmetic pouch with a flat base

    static func cosmetic(_ s: BagSpec) -> BagPattern {
        let sa = s.seam
        // the front leans back to the zip, so it is cut a little longer than the pouch is tall
        let sz = zipSeam(sa), lean = (s.h * s.h + s.d * s.d / 4).squareRoot()
        let panel = boxedPanel(s, height: lean, top: sz, topTag: .zip, [.outer: 2, .lining: 2])
        let steps = [SewStep(key: "cut", show: [.panel]),
                     SewStep(key: "zipSew", args: [.len(sz)], show: [.panel], sew: [.zip]),
                     SewStep(key: "zipAroundBox", args: [.len(sa), .len(opening(80, in: s.w))], show: [.panel], cloth: .lining, sew: [.side, .bottom], doubled: true, gap: true),
                     SewStep(key: "boxCornersBoth", args: [.len(sa), .len(s.d)], show: [.panel], sew: [.box], doubled: true),
                     SewStep(key: "zipTurn", show: [.panel], cloth: .lining, sew: [.bottom])]
        return BagPattern(spec: s, pieces: [panel], notions: [Notion(kind: .zip, length: s.w + s.d + 2 * sa)], steps: steps,
                          solid: Solids.wedge(w: s.w, h: lean, d: s.d), litres: s.h * s.d * (s.w / 2 + s.d / 6) / 1_000_000)
    }

    // MARK: 4 Boxy pouch

    static func boxy(_ s: BagSpec) -> BagPattern {
        let sa = s.seam, w = s.w, h = s.h, half = (s.d - zipGap) / 2, d2 = s.d / 2, sz = zipSeam(sa)
        let t = w + h
        var panel = CutPiece(id: .panel,
                             stitch: [V2(0, 0), V2(t, 0), V2(t, half), V2(t - h / 2, half), V2(t - h / 2, half + h), V2(t, half + h),
                                      V2(t, half + h + d2), V2(0, half + h + d2), V2(0, half + h), V2(h / 2, half + h), V2(h / 2, half), V2(0, half)],
                             allow: [sz] + Array(repeating: sa, count: 11),
                             tags: [.zip, .end, .box, .box, .box, .end, .bottom, .end, .box, .box, .box, .end], quantity: [.outer: 2, .lining: 2])
        panel.marks = [Mark(kind: .fold, a: V2(h / 2, half), b: V2(t - h / 2, half)), Mark(kind: .fold, a: V2(h / 2, half + h), b: V2(t - h / 2, half + h)),
                       Mark(kind: .notch, a: V2(t / 2, 0), b: V2(0, -1)), Mark(kind: .notch, a: V2(t / 2, half + h + d2), b: V2(0, 1))]
        let steps = [SewStep(key: "cut", show: [.panel]),
                     SewStep(key: "zipSew", args: [.len(sz)], show: [.panel], sew: [.zip]),
                     SewStep(key: "tubeBottom", args: [.len(sa), .len(opening(100, in: t))], show: [.panel], cloth: .lining, sew: [.bottom], doubled: true, gap: true),
                     SewStep(key: "tubeEnds", args: [.len(sa)], show: [.panel], sew: [.end], doubled: true),
                     SewStep(key: "boxAll", args: [.len(sa), .len(h)], show: [.panel], sew: [.box], doubled: true),
                     SewStep(key: "zipTurn", show: [.panel], cloth: .lining, sew: [.bottom])]
        return BagPattern(spec: s, pieces: [panel], notions: [Notion(kind: .zip, length: t + 2 * sa)], steps: steps,
                          solid: Solids.closedBox(w: w, h: h, d: s.d, zip: zipGap), litres: w * h * s.d / 1_000_000)
    }

    // MARK: 5 Drawstring bag

    static func drawstring(_ s: BagSpec) -> BagPattern {
        let sa = s.seam
        var panel = boxedPanel(s, height: s.h, top: casing, topTag: .top, [.outer: 2])
        let w = s.w + s.d
        panel.marks += [Mark(kind: .fold, a: V2(0, 0), b: V2(w, 0)), Mark(kind: .notch, a: V2(0, vent - casing), b: V2(-1, 0)), Mark(kind: .notch, a: V2(w, vent - casing), b: V2(1, 0))]
        var steps = [SewStep(key: "cut", show: [.panel]), SewStep(key: "neatenFirst", show: [.panel], sew: [.side]),
                     SewStep(key: "sideVent", args: [.len(vent), .len(sa)], show: [.panel], sew: [.side, .bottom], doubled: true)]
        if s.d >= 2 { steps.append(SewStep(key: "boxCorners", args: [.len(sa), .len(s.d)], show: [.panel], sew: [.box], doubled: true)) }
        steps += [SewStep(key: "casing", show: [.panel], sew: [.top]), SewStep(key: "cords", args: [.len(2 * w + 300)], show: [.panel], sew: [.top])]
        var solid = s.d < 1 ? Solids.openPillow(w: s.w, h: s.h) : Solids.openBox(w: s.w, h: s.h, d: s.d)
        solid.pinch = Pinch(y: s.h - 25, amount: 0.62)
        solid.pressure = 1.5
        return BagPattern(spec: s, pieces: [panel], notions: [Notion(kind: .cord, count: 2, length: 2 * w + 300)], steps: steps, solid: solid,
                          litres: s.d < 1 ? flatLitres(s.w, s.h) : s.w * s.h * s.d * 0.9 / 1_000_000)
    }

    // MARK: 6 Fabric basket

    static func basket(_ s: BagSpec) -> BagPattern {
        let sa = s.seam, cuff = s.extra
        var panel = boxedPanel(s, height: s.h + cuff, top: sa, topTag: .top, [.outer: 2, .lining: 2, .padding: 2])
        if cuff >= 5 { panel.marks.append(Mark(kind: .fold, a: V2(0, cuff), b: V2(s.w + s.d, cuff))) }
        var steps = [SewStep(key: "cut", show: [.panel]), SewStep(key: "interface", show: [.panel]),
                     SewStep(key: "sideBottom", args: [.len(sa)], show: [.panel], sew: [.side, .bottom], doubled: true),
                     SewStep(key: "boxCorners", args: [.len(sa), .len(s.d)], show: [.panel], sew: [.box], doubled: true),
                     SewStep(key: "liningGap", args: [.len(opening(120, in: s.w))], show: [.panel], cloth: .lining, sew: [.side, .bottom, .box], doubled: true, gap: true),
                     SewStep(key: "joinTop", args: [.len(sa)], show: [.panel], sew: [.top], doubled: true),
                     SewStep(key: "turnClose", args: [.len(3)], show: [.panel], cloth: .lining, sew: [.bottom])]
        if cuff >= 5 { steps.append(SewStep(key: "cuff", args: [.len(cuff)], show: [.panel], cloth: .lining, sew: [.fold])) }
        return BagPattern(spec: s, pieces: [panel], notions: [Notion(kind: .interfacing)], steps: steps,
                          solid: Solids.openBox(w: s.w, h: s.h, d: s.d, cuff: cuff), litres: s.w * s.h * s.d / 1_000_000)
    }

    // MARK: 7 Padded sleeve

    /// Room around the device: its thickness wraps into both directions, plus a little ease.
    static func sleeveSize(_ s: BagSpec) -> (w: Double, h: Double) { (s.w + s.d + 12, s.h + s.d + 8) }

    static func sleeve(_ s: BagSpec) -> BagPattern {
        let sa = s.seam, (w, h) = sleeveSize(s), f = s.extra, r = min(30, f * 0.6)
        let front = CutPiece.rect(.front, w, h, seam: sa, [.outer: 1, .lining: 1, .padding: 1])
        let left = Geo.arc(V2(r, r), r, from: 180, to: 270, steps: 10), right = Geo.arc(V2(w - r, r), r, from: 270, to: 360, steps: 10)
        let curve = left + right
        let stitch = curve + [V2(w, f), V2(w, f + h), V2(0, f + h), V2(0, f)]
        var back = CutPiece(id: .back, stitch: stitch, allow: Array(repeating: sa, count: stitch.count),
                            tags: Array(repeating: .curve, count: curve.count) + [.side, .bottom, .side, .curve], quantity: [.outer: 1, .lining: 1, .padding: 1])
        back.marks = [Mark(kind: .fold, a: V2(0, f), b: V2(w, f)), Mark(kind: .cross, a: V2(w / 2, 20), b: V2(0, 0))]
        let drop = max(f - 20 - s.d, 15)   // the flap first crosses the top of the device
        var fr = front
        fr.marks = [Mark(kind: .cross, a: V2(w / 2, min(drop, h - 20)), b: V2(0, 0))]
        let steps = [SewStep(key: "cut", show: [.front, .back]), SewStep(key: "padding", show: [.front, .back]),
                     SewStep(key: "closureFirst", args: [.len(20)], show: [.front, .back]),
                     SewStep(key: "flapSides", args: [.len(sa)], show: [.front, .back], sew: [.side, .bottom], doubled: true),
                     SewStep(key: "liningGap", args: [.len(opening(120, in: w))], show: [.back], cloth: .lining, sew: [.side, .bottom], doubled: true, gap: true),
                     SewStep(key: "flapJoin", args: [.len(sa)], show: [.back], sew: [.curve], doubled: true),
                     SewStep(key: "turnClose", args: [.len(3)], show: [.back], cloth: .lining, sew: [.bottom])]
        return BagPattern(spec: s, pieces: [fr, back], notions: [Notion(kind: .batting), Notion(kind: .closure)], steps: steps,
                          solid: Solids.sleeve(w: w, h: h, t: s.d, flap: f, r: r), litres: 0)
    }

    // MARK: 8 Crossbody with gusset and flap

    static func crossbody(_ s: BagSpec) -> BagPattern {
        let sa = s.seam, w = s.w, h = s.h, r = min(w, h) * 0.22, f = min(s.extra, h - 10)
        let outline = [V2(0, 0), V2(w, 0)] + Geo.arc(V2(w - r, h - r), r, from: 0, to: 90, steps: 12) + Geo.arc(V2(r, h - r), r, from: 90, to: 180, steps: 12)
        var panel = CutPiece(id: .panel, stitch: outline, allow: Array(repeating: sa, count: outline.count),
                             tags: [.top] + Array(repeating: .curve, count: outline.count - 1), quantity: [.outer: 2, .lining: 2, .padding: 2])
        panel.marks = [Mark(kind: .notch, a: V2(w / 2, 0), b: V2(0, -1)), Mark(kind: .notch, a: V2(w / 2, h), b: V2(0, 1)), Mark(kind: .cross, a: V2(w / 2, f - 25), b: V2(0, 0))]
        let run = Solids.uLength(w: w, h: h, r: r)
        var gusset = CutPiece(id: .gusset, stitch: [V2(0, 0), V2(run, 0), V2(run, s.d), V2(0, s.d)], allow: Array(repeating: sa, count: 4),
                              tags: [.long, .top, .long, .top], quantity: [.outer: 1, .lining: 1])
        gusset.ruler = true
        gusset.marks = [0.0, s.d].map { Mark(kind: .notch, a: V2(run / 2, $0), b: V2(0, $0 == 0 ? -1 : 1)) }
        let fw = w - 6, fl = f + s.d, fr = min(35, f * 0.5)
        let flapOutline = [V2(0, 0), V2(fw, 0)] + Geo.arc(V2(fw - fr, fl - fr), fr, from: 0, to: 90, steps: 10) + Geo.arc(V2(fr, fl - fr), fr, from: 90, to: 180, steps: 10)
        var flap = CutPiece(id: .flap, stitch: flapOutline, allow: Array(repeating: sa, count: flapOutline.count),
                            tags: [.top] + Array(repeating: .curve, count: flapOutline.count - 1), quantity: [.outer: 1, .lining: 1, .padding: 1])
        flap.marks = [Mark(kind: .cross, a: V2(fw / 2, fl - 25), b: V2(0, 0)), Mark(kind: .notch, a: V2(fw / 2, 0), b: V2(0, -1))]
        let strap = strapPiece(width: 25, length: 1300, ends: 30, count: 1)
        var tab = strapPiece(width: 25, length: 50, ends: sa, count: 2)
        tab.id = .tab
        let steps = [SewStep(key: "cut", show: [.panel, .flap]), SewStep(key: "padding", show: [.panel, .flap]),
                     SewStep(key: "closureFirst", args: [.len(25)], show: [.panel, .flap]),
                     SewStep(key: "flapMake", args: [.len(sa), .len(3)], show: [.flap], sew: [.curve], doubled: true),
                     SewStep(key: "tabs", args: [.len(25)], show: [.tab, .gusset], sew: [.long]),
                     SewStep(key: "gusset", args: [.len(sa)], show: [.panel, .gusset], sew: [.curve, .long]),
                     SewStep(key: "flapBaste", show: [.panel, .flap], sew: [.top]),
                     SewStep(key: "gussetLining", args: [.len(120)], show: [.panel], cloth: .lining, sew: [.curve], gap: true),
                     SewStep(key: "joinTop", args: [.len(sa)], show: [.panel], sew: [.top], doubled: true),
                     SewStep(key: "turnClose", args: [.len(3)], show: [.panel], cloth: .lining, sew: [.curve]),
                     SewStep(key: "strapLong", args: [.len(25)], show: [.strap], sew: [.long, .short])]
        var solid = Solids.gusseted(w: w, h: h, d: s.d, r: r, flap: f, flapW: fw, flapR: fr)
        solid.straps = [StrapSpec(a: V3(-w / 2, h - 4, 0), b: V3(w / 2, h - 4, 0), out: V3(0, 0, 1), length: max(w, h) * 3.0, width: 25, style: .sling, rings: true, webbing: s.webbing)]
        return BagPattern(spec: s, pieces: [panel, gusset, flap, strap, tab],
                          notions: [Notion(kind: .batting), Notion(kind: .closure), Notion(kind: .rings, count: 2, length: 25), Notion(kind: .slider, length: 25)],
                          steps: steps, solid: solid, litres: (w * h - (4 - .pi) * r * r / 2) * s.d / 1_000_000)
    }

    // MARK: 9 Bucket bag

    static func bucket(_ s: BagSpec) -> BagPattern {
        let sa = s.seam, d = s.w, around = .pi * d, top = s.lined ? sa : hem, halves = around > 900 ? 2 : 1, sw = strapWidth(max(d, 260))
        let q: [Cloth: Int] = s.lined ? [.outer: halves, .lining: halves] : [.outer: halves]
        let len = around / Double(halves)
        var side = CutPiece.rect(.side, len, s.h, seam: sa, top: top, tags: [.top, .side, .curve, .side], q)
        side.marks = (1..<(halves == 1 ? 4 : 2)).map { Mark(kind: .notch, a: V2(len * Double($0) / (halves == 1 ? 4 : 2), s.h), b: V2(0, 1)) }
        if !s.lined { side.marks.append(Mark(kind: .fold, a: V2(0, 0), b: V2(len, 0))) }
        for x in halves == 1 ? [sw / 2, len / 2 - sw / 2, len / 2 + sw / 2, len - sw / 2] : [sw / 2, len - sw / 2] { side.marks.append(Mark(kind: .line, a: V2(x, -top), b: V2(x, 14))) }
        let ring = Geo.circle(d / 2).map { $0 + V2(d / 2, d / 2) }
        var base = CutPiece(id: .base, stitch: ring, allow: Array(repeating: sa, count: ring.count), tags: Array(repeating: .curve, count: ring.count),
                            quantity: s.lined ? [.outer: 1, .lining: 1] : [.outer: 1])
        base.marks = [V2(0, -1), V2(1, 0), V2(0, 1), V2(-1, 0)].map { Mark(kind: .notch, a: V2(d / 2, d / 2) + $0 * (d / 2), b: $0) }
        var pieces = [side, base, strapPiece(width: sw, length: s.extra, ends: s.lined ? sa : 2 * (hem - 10), count: 1)]
        let pocket = s.pocket ? pocketPiece(d * 1.2, s.h, sa) : nil
        if let pocket { pieces.append(pocket) }
        var steps = [SewStep(key: "cut", show: [.side, .base, .strap])]
        if let pocket { steps.append(pocketStep(pocket, s.h)) }
        steps += [SewStep(key: "strapFold", args: [.len(sw)], show: [.strap], sew: [.long]),
                  SewStep(key: "tube", args: [.len(sa)], show: [.side], sew: [.side], doubled: true),
                  SewStep(key: "circleSet", args: [.len(sa)], show: [.side, .base], sew: [.curve])]
        if s.lined {
            steps += [SewStep(key: "strapBasteRound", show: [.side], sew: [.top]),
                      SewStep(key: "circleLining", args: [.len(opening(120, in: s.h))], show: [.side, .base], cloth: .lining, sew: [.side, .curve], gap: true),
                      SewStep(key: "joinTop", args: [.len(sa)], show: [.side], sew: [.top], doubled: true),
                      SewStep(key: "turnClose", args: [.len(3)], show: [.side], cloth: .lining, sew: [.side])]
        } else {
            steps += [SewStep(key: "neaten"), SewStep(key: "hemTop", show: [.side], sew: [.top]), SewStep(key: "strapCross", show: [.strap], sew: [.short])]
        }
        var solid = Solids.cylinder(d: d, h: s.h, halves: halves)
        if !s.lined { solid.squares = (halves == 1 ? [0, len / 2, len] : [0, len]).map { (.side, V2($0, 0)) } }
        solid.straps = [StrapSpec(a: V3(-d / 2, s.h, 0), b: V3(d / 2, s.h, 0), out: V3(0, 0, 1), length: s.extra, width: sw, style: .sling, seat: s.lined ? .between : .hem(29), webbing: s.webbing)]
        return BagPattern(spec: s, pieces: pieces, notions: [], steps: steps, solid: solid, litres: .pi * d * d / 4 * s.h / 1_000_000)
    }

    // MARK: 10 Gym bag

    static func gym(_ s: BagSpec) -> BagPattern {
        let sa = s.seam, cord = 2 * s.w + 2 * s.h + 200
        var panel = CutPiece.rect(.panel, s.w, s.h, seam: sa, top: casing, [.outer: 2])
        panel.marks = [Mark(kind: .fold, a: V2(0, 0), b: V2(s.w, 0)), Mark(kind: .notch, a: V2(0, vent - casing), b: V2(-1, 0)), Mark(kind: .notch, a: V2(s.w, vent - casing), b: V2(1, 0)),
                       Mark(kind: .notch, a: V2(0, s.h - 30), b: V2(-1, 0)), Mark(kind: .notch, a: V2(s.w, s.h - 30), b: V2(1, 0))]
        var tab = strapPiece(width: 20, length: 60, ends: sa, count: 2)
        tab.id = .tab
        let steps = [SewStep(key: "cut", show: [.panel, .tab]), SewStep(key: "neatenFirst", show: [.panel], sew: [.side]),
                     SewStep(key: "gymTabs", args: [.len(30)], show: [.tab, .panel], sew: [.long]),
                     SewStep(key: "sideVent", args: [.len(vent), .len(sa)], show: [.panel], sew: [.side, .bottom], doubled: true),
                     SewStep(key: "casing", show: [.panel], sew: [.top]),
                     SewStep(key: "gymCords", args: [.len(cord)], show: [.panel], sew: [.top])]
        var solid = Solids.openPillow(w: s.w, h: s.h)
        solid.pinch = Pinch(y: s.h - 25, amount: 0.6)
        solid.pressure = 1.3
        solid.backpack = true
        return BagPattern(spec: s, pieces: [panel, tab], notions: [Notion(kind: .cord, count: 2, length: cord)], steps: steps, solid: solid, litres: flatLitres(s.w, s.h))
    }

    // MARK: 11 Barrel bag

    static func barrel(_ s: BagSpec) -> BagPattern {
        let sa = s.seam, w = s.w, d = s.h, around = .pi * d - zipGap, sw = strapWidth(w), r = d / 2
        let sz = zipSeam(sa)
        var body = CutPiece.rect(.body, w, around, seam: sa, top: sz, bottom: sz, tags: [.zip, .side, .zip, .side], s.lined ? [.outer: 1, .lining: 1] : [.outer: 1])
        let quarter = .pi * d / 4
        body.marks = [quarter - zipGap / 2, 2 * quarter - zipGap / 2, 3 * quarter - zipGap / 2].flatMap {
            [Mark(kind: .notch, a: V2(0, $0), b: V2(-1, 0)), Mark(kind: .notch, a: V2(w, $0), b: V2(1, 0))]
        }
        let grip = max(w * 0.17, sw * 1.5), y0 = .pi * r * 0.3 - zipGap / 2
        for y in [y0, around - y0] { for x in [w / 2 - grip, w / 2 + grip] { body.marks.append(Mark(kind: .cross, a: V2(x, y), b: V2(0, 0))) } }
        let ring = Geo.circle(r).map { $0 + V2(r, r) }
        var end = CutPiece(id: .end, stitch: ring, allow: Array(repeating: sa, count: ring.count), tags: Array(repeating: .curve, count: ring.count),
                           quantity: s.lined ? [.outer: 2, .lining: 2] : [.outer: 2])
        end.marks = [V2(0, -1), V2(1, 0), V2(0, 1), V2(-1, 0)].map { Mark(kind: .notch, a: V2(r, r) + $0 * r, b: $0) }
        let pieces = [body, end, strapPiece(width: sw, length: s.extra, ends: 40, count: 2)]
        var steps = [SewStep(key: "cut", show: [.body, .end, .strap])]
        if s.lined { steps.append(SewStep(key: "layers", show: [.body, .end])) }
        steps += [SewStep(key: "strapFold", args: [.len(sw)], show: [.strap], sew: [.long]),
                  SewStep(key: "strapOn", show: [.body, .strap], sew: [.short]),
                  SewStep(key: "zipTube", args: [.len(sz)], show: [.body], sew: [.zip]),
                  SewStep(key: "circleEnds", args: [.len(sa)], show: [.body, .end], sew: [.side, .curve]),
                  SewStep(key: s.lined ? "bindSeams" : "neaten"), SewStep(key: "turnOut")]
        var notions = [Notion(kind: .zip, length: w + 2 * sa)]
        if s.lined { notions.append(Notion(kind: .bias, length: 2 * .pi * d + 40)) }
        var solid = Solids.barrel(w: w, d: d, zip: zipGap)
        let ang = Double.pi * 0.3
        for z in [1.0, -1.0] {
            // 2 cm lie on the body, from the cross upwards
            func place(_ p: V3, _ x: Double, _ up: Double) -> V3 { let a = ang - (up + 22) / r; return V3(p.x + x, r + r * cos(a), z * r * sin(a)) }
            solid.straps.append(StrapSpec(a: V3(-grip, 0, 0), b: V3(grip, 0, 0), out: V3(0, 0, z), length: s.extra, width: sw, style: .planar, seat: .cloth(place), webbing: s.webbing))
        }
        return BagPattern(spec: s, pieces: pieces, notions: notions, steps: steps, solid: solid, litres: .pi * r * r * w / 1_000_000)
    }
}
