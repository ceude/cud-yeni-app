import Foundation

enum PatternID: String, Codable, CaseIterable, Identifiable {
    case tote, pouch, cosmetic, boxy, drawstring, basket, sleeve, crossbody, bucket, gym, barrel
    var id: String { rawValue }
}

/// What a dimension means to the sewist; the app names it.
enum DimKind: String, Codable { case width, height, depth, diameter, length, strap, flap, cuff }

/// Where a dimension is stored in `BagSpec`.
enum DimField: String, Codable { case w, h, d, extra }

struct DimDef {
    let kind: DimKind
    let field: DimField
    let min: Double, max: Double
}

struct Preset: Identifiable {
    let key: String
    let w: Double, h: Double, d: Double
    var extra: Double? = nil
    var id: String { key }
}

/// One design: which bag, how big, how it's finished. Millimetres.
struct BagSpec: Codable, Equatable, Hashable {
    var pattern: PatternID
    var w: Double, h: Double, d: Double
    /// Strap length, flap length or cuff height, depending on the pattern.
    var extra: Double
    var seam: Double = 10
    var lined = true
    var pocket = false
    /// Ready-made webbing instead of straps cut from fabric.
    var webbing = false

    subscript(f: DimField) -> Double {
        get { switch f { case .w: return w; case .h: return h; case .d: return d; case .extra: return extra } }
        set { switch f { case .w: w = newValue; case .h: h = newValue; case .d: d = newValue; case .extra: extra = newValue } }
    }
}

enum Cloth: String, Codable, CaseIterable { case outer, lining, padding }

enum PieceID: String, Codable {
    case panel, body, base, end, front, back, strap, pocket, gusset, flap, tab, side
}

/// Which seam an edge belongs to; steps point at these to show what gets sewn.
enum SeamTag: String, Codable { case top, side, bottom, box, zip, curve, end, long, short, fold }

struct Mark {
    enum Kind { case notch, line, fold, cross }
    var kind: Kind
    var a: V2, b: V2
}

struct CutPiece {
    var id: PieceID
    /// Seam line, clockwise on paper, and per edge the allowance outside it and what it's for.
    var stitch: [V2]
    var allow: [Double]
    var tags: [SeamTag]
    var quantity: [Cloth: Int]
    var marks: [Mark] = []
    /// Plain strips are quicker to cut with a ruler, so they're only printed on request.
    var ruler = false
    /// Side of the square cut out of each corner (boxed bottoms); 0 = none.
    var corner: Double = 0

    var cut: [V2] { Geo.offset(stitch, allow) }
    var cutBox: Box2 { Box2(cut) }
    var total: Int { quantity.values.reduce(0, +) }

    static func rect(_ id: PieceID, _ w: Double, _ h: Double, seam: Double, top: Double? = nil, bottom: Double? = nil,
                     tags: [SeamTag] = [.top, .side, .bottom, .side], _ q: [Cloth: Int]) -> CutPiece {
        CutPiece(id: id, stitch: [V2(0, 0), V2(w, 0), V2(w, h), V2(0, h)],
                 allow: [top ?? seam, seam, bottom ?? seam, seam], tags: tags, quantity: q)
    }
}

/// Everything besides fabric the bag needs. `args` are lengths in millimetres.
struct Notion {
    enum Kind: String { case zip, cord, webbing, closure, batting, interfacing, rings, thread, slider, bias }
    var kind: Kind
    var count = 1
    var length: Double? = nil
}

enum StepArg { case len(Double), num(Int) }

struct SewStep: Identifiable {
    var key: String
    var args: [StepArg] = []
    /// The pieces drawn for this step and the seams highlighted on them.
    var show: [PieceID] = []
    var cloth: Cloth = .outer
    var sew: [SeamTag] = []
    /// Two layers with right sides together.
    var doubled = false
    /// A gap left open for turning.
    var gap = false
    var id: String { key }
}

struct BagPattern {
    var spec: BagSpec
    var pieces: [CutPiece]
    var notions: [Notion]
    var steps: [SewStep]
    var solid: BagSolid
    /// What fits inside, in litres.
    var litres: Double

    /// What the padding layer is made of.
    var padding: Notion.Kind? { notions.first { $0.kind == .batting || $0.kind == .interfacing }?.kind }
    /// The zip edges have their own, narrower allowance.
    var zipSeam: Double? { pieces.lazy.flatMap { p in zip(p.tags, p.allow).filter { $0.0 == .zip }.map(\.1) }.first { $0 < self.spec.seam } }

    func piece(_ id: PieceID) -> CutPiece? { pieces.first { $0.id == id } }
    /// Length of the opening the bag is turned through.
    var opening: Double { if case .len(let l)? = steps.first(where: \.gap)?.args.last { return l }; return 120 }
    /// How far below the top the inner pocket sits.
    var pocketDrop: Double { if case .len(let l)? = steps.first(where: { $0.key == "pocket" })?.args.last { return l }; return 60 }
}

struct PatternInfo {
    let id: PatternID
    let number: Int
    let dims: [DimDef]
    let presets: [Preset]
    let base: BagSpec
    var canUnline = true
    var canPocket = false
    var canWebbing = false
    /// 1 = first project, 3 = take your time.
    let level: Int
    let minutes: Int
    var free = false
}

enum Catalog {
    static let all: [PatternInfo] = [
        PatternInfo(id: .tote, number: 1,
                    dims: [DimDef(kind: .width, field: .w, min: 120, max: 600), DimDef(kind: .height, field: .h, min: 120, max: 600),
                           DimDef(kind: .depth, field: .d, min: 0, max: 250), DimDef(kind: .strap, field: .extra, min: 250, max: 1000)],
                    presets: [Preset(key: "groceries", w: 380, h: 400, d: 140, extra: 600), Preset(key: "books", w: 340, h: 380, d: 80, extra: 640),
                              Preset(key: "lunch", w: 220, h: 220, d: 120, extra: 360), Preset(key: "beach", w: 480, h: 400, d: 200, extra: 700),
                              Preset(key: "gift", w: 180, h: 220, d: 80, extra: 300)],
                    base: BagSpec(pattern: .tote, w: 360, h: 380, d: 120, extra: 620), canPocket: true, canWebbing: true, level: 1, minutes: 90, free: true),
        PatternInfo(id: .pouch, number: 2,
                    dims: [DimDef(kind: .width, field: .w, min: 80, max: 450), DimDef(kind: .height, field: .h, min: 60, max: 350)],
                    presets: [Preset(key: "pencils", w: 210, h: 90, d: 0), Preset(key: "phone", w: 190, h: 110, d: 0), Preset(key: "passport", w: 170, h: 120, d: 0),
                              Preset(key: "coins", w: 110, h: 80, d: 0), Preset(key: "a4", w: 330, h: 240, d: 0)],
                    base: BagSpec(pattern: .pouch, w: 220, h: 140, d: 0, extra: 0), canUnline: false, level: 1, minutes: 60),
        PatternInfo(id: .cosmetic, number: 3,
                    dims: [DimDef(kind: .width, field: .w, min: 80, max: 350), DimDef(kind: .height, field: .h, min: 80, max: 300),
                           DimDef(kind: .depth, field: .d, min: 30, max: 160)],
                    presets: [Preset(key: "makeup", w: 180, h: 140, d: 70), Preset(key: "wash", w: 240, h: 190, d: 100), Preset(key: "yarn", w: 200, h: 200, d: 110),
                              Preset(key: "chargers", w: 140, h: 110, d: 60)],
                    base: BagSpec(pattern: .cosmetic, w: 180, h: 150, d: 80, extra: 0), canUnline: false, level: 2, minutes: 75),
        PatternInfo(id: .boxy, number: 4,
                    dims: [DimDef(kind: .width, field: .w, min: 100, max: 400), DimDef(kind: .height, field: .h, min: 50, max: 200),
                           DimDef(kind: .depth, field: .d, min: 60, max: 250)],
                    presets: [Preset(key: "makeup", w: 200, h: 80, d: 90), Preset(key: "wash", w: 250, h: 110, d: 130), Preset(key: "pencils", w: 210, h: 60, d: 70),
                              Preset(key: "shoes", w: 330, h: 130, d: 200)],
                    base: BagSpec(pattern: .boxy, w: 220, h: 90, d: 110, extra: 0), canUnline: false, level: 3, minutes: 120),
        PatternInfo(id: .drawstring, number: 5,
                    dims: [DimDef(kind: .width, field: .w, min: 80, max: 450), DimDef(kind: .height, field: .h, min: 120, max: 600),
                           DimDef(kind: .depth, field: .d, min: 0, max: 200)],
                    presets: [Preset(key: "knitting", w: 240, h: 300, d: 100), Preset(key: "gift", w: 160, h: 220, d: 0), Preset(key: "bottle", w: 100, h: 380, d: 90),
                              Preset(key: "bread", w: 280, h: 400, d: 0), Preset(key: "shoes", w: 300, h: 400, d: 60)],
                    base: BagSpec(pattern: .drawstring, w: 220, h: 300, d: 90, extra: 0, lined: false), canUnline: false, level: 1, minutes: 45),
        PatternInfo(id: .basket, number: 6,
                    dims: [DimDef(kind: .width, field: .w, min: 80, max: 400), DimDef(kind: .height, field: .h, min: 70, max: 350),
                           DimDef(kind: .depth, field: .d, min: 60, max: 300), DimDef(kind: .cuff, field: .extra, min: 0, max: 100)],
                    presets: [Preset(key: "shelf", w: 260, h: 180, d: 180, extra: 50), Preset(key: "bread", w: 220, h: 120, d: 160, extra: 40),
                              Preset(key: "plant", w: 140, h: 140, d: 140, extra: 30), Preset(key: "toys", w: 340, h: 280, d: 260, extra: 60)],
                    base: BagSpec(pattern: .basket, w: 240, h: 170, d: 170, extra: 45), canUnline: false, level: 1, minutes: 60),
        PatternInfo(id: .sleeve, number: 7,
                    dims: [DimDef(kind: .width, field: .w, min: 100, max: 450), DimDef(kind: .height, field: .h, min: 70, max: 350),
                           DimDef(kind: .depth, field: .d, min: 5, max: 40), DimDef(kind: .flap, field: .extra, min: 40, max: 200)],
                    presets: [Preset(key: "laptop13", w: 304, h: 215, d: 12, extra: 90), Preset(key: "laptop14", w: 313, h: 222, d: 16, extra: 90),
                              Preset(key: "laptop16", w: 356, h: 249, d: 17, extra: 100), Preset(key: "tablet11", w: 250, h: 178, d: 6, extra: 80),
                              Preset(key: "ereader", w: 176, h: 128, d: 8, extra: 60)],
                    base: BagSpec(pattern: .sleeve, w: 304, h: 215, d: 12, extra: 90), canUnline: false, level: 2, minutes: 90),
        PatternInfo(id: .crossbody, number: 8,
                    dims: [DimDef(kind: .width, field: .w, min: 120, max: 400), DimDef(kind: .height, field: .h, min: 100, max: 350),
                           DimDef(kind: .depth, field: .d, min: 25, max: 120), DimDef(kind: .flap, field: .extra, min: 50, max: 250)],
                    presets: [Preset(key: "everyday", w: 240, h: 180, d: 60, extra: 120), Preset(key: "phone", w: 130, h: 190, d: 30, extra: 80),
                              Preset(key: "messenger", w: 360, h: 270, d: 90, extra: 200)],
                    base: BagSpec(pattern: .crossbody, w: 240, h: 180, d: 60, extra: 120), canUnline: false, level: 3, minutes: 180),
        PatternInfo(id: .bucket, number: 9,
                    dims: [DimDef(kind: .diameter, field: .w, min: 90, max: 350), DimDef(kind: .height, field: .h, min: 100, max: 450),
                           DimDef(kind: .strap, field: .extra, min: 250, max: 1200)],
                    presets: [Preset(key: "everyday", w: 200, h: 260, d: 0, extra: 700), Preset(key: "knitting", w: 240, h: 280, d: 0, extra: 500),
                              Preset(key: "beach", w: 320, h: 380, d: 0, extra: 800)],
                    base: BagSpec(pattern: .bucket, w: 210, h: 270, d: 0, extra: 700), canPocket: true, canWebbing: true, level: 2, minutes: 120),
        PatternInfo(id: .gym, number: 10,
                    dims: [DimDef(kind: .width, field: .w, min: 220, max: 450), DimDef(kind: .height, field: .h, min: 260, max: 550)],
                    presets: [Preset(key: "kids", w: 270, h: 340, d: 0), Preset(key: "everyday", w: 340, h: 430, d: 0), Preset(key: "shoes", w: 380, h: 480, d: 0)],
                    base: BagSpec(pattern: .gym, w: 340, h: 430, d: 0, extra: 0, lined: false), canUnline: false, level: 1, minutes: 50),
        PatternInfo(id: .barrel, number: 11,
                    dims: [DimDef(kind: .length, field: .w, min: 150, max: 600), DimDef(kind: .diameter, field: .h, min: 90, max: 320),
                           DimDef(kind: .strap, field: .extra, min: 200, max: 700)],
                    presets: [Preset(key: "weekend", w: 460, h: 250, d: 0, extra: 420), Preset(key: "yoga", w: 420, h: 160, d: 0, extra: 360),
                              Preset(key: "wash", w: 220, h: 120, d: 0, extra: 220)],
                    base: BagSpec(pattern: .barrel, w: 400, h: 220, d: 0, extra: 400), canWebbing: true, level: 3, minutes: 180),
    ]
    static func info(_ id: PatternID) -> PatternInfo { all.first { $0.id == id }! }
}

/// Keeps sizes where the pattern can be sewn.
enum Limits {
    static func valid(_ spec: BagSpec) -> BagSpec {
        var s = spec
        for d in Catalog.info(s.pattern).dims { s[d.field] = min(max(s[d.field], d.min), d.max) }
        switch s.pattern {
        case .basket: s.extra = min(s.extra, s.h * 0.6)
        case .sleeve: s.extra = min(s.extra, s.h * 0.8)
        case .crossbody: s.extra = min(max(s.extra, 50), s.h - 20)
        case .bucket: s.extra = max(s.extra, s.w * 1.7)                  // the strap has to reach across
        case .tote: s.extra = max(s.extra, max(s.w * 0.44, 50) * 1.25)
        case .barrel: s.extra = max(s.extra, s.w * 0.34 * 1.3)
        default: break
        }
        return s
    }

    /// The largest or smallest value the slider may reach for a field, given the other sizes.
    static func range(_ d: DimDef, _ s: BagSpec) -> ClosedRange<Double> {
        var lo = s, hi = s
        lo[d.field] = d.min; hi[d.field] = d.max
        let a = valid(lo)[d.field], b = valid(hi)[d.field]
        return a...max(a, b)
    }
}
