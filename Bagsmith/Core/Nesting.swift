import Foundation

/// Fits rectangles into rows of a given width, tallest first. Good enough for a handful of bag pieces, and every
/// piece keeps its grain direction unless it may turn.
enum Nesting {
    struct Slot { var index: Int; var x: Double, y: Double, w: Double, h: Double; var turned: Bool }

    /// Items that must stay `whole` never cross the edge of a `tile`.
    static func pack(_ sizes: [(w: Double, h: Double, canTurn: Bool)], width: Double, gap: Double, tile: (w: Double, h: Double)? = nil, whole: (Int) -> Bool = { _ in false }) -> (slots: [Slot], height: Double)? {
        var items: [Slot] = []
        for (i, s) in sizes.enumerated() {
            if s.w <= width, !(s.canTurn && s.h > s.w && s.h <= width) { items.append(Slot(index: i, x: 0, y: 0, w: s.w, h: s.h, turned: false)) }
            else if s.canTurn, s.h <= width { items.append(Slot(index: i, x: 0, y: 0, w: s.h, h: s.w, turned: true)) }
            else { return nil }
        }
        items.sort { ($0.h, $0.w, -Double($0.index)) > ($1.h, $1.w, -Double($1.index)) }
        // free corners: lowest-left placement on a skyline of placed boxes
        var placed: [Slot] = []
        for var it in items {
            var best: (Double, Double)?
            var ys: [Double] = [0], xs: [Double] = [0]
            for p in placed { ys.append(p.y + p.h + gap); ys.append(p.y); xs.append(p.x + p.w + gap); xs.append(p.x) }
            let intact = tile.map { whole(it.index) && it.w <= $0.w && it.h <= $0.h } ?? false
            if intact, let t = tile {
                for v in ys { ys.append((v / t.h).rounded(.up) * t.h) }
                for v in xs { xs.append((v / t.w).rounded(.up) * t.w) }
            }
            for y in Set(ys).sorted() {
                if let b = best, y >= b.1 { break }
                for x in Set(xs).sorted() where x + it.w <= width + 1e-6 {
                    if intact, let t = tile, !Nesting.inOneTile(x, x + it.w, t.w) || !Nesting.inOneTile(y, y + it.h, t.h) { continue }
                    let b = Box2(x, y, x + it.w, y + it.h)
                    if !placed.contains(where: { b.intersects(Box2($0.x - gap + 1e-6, $0.y - gap + 1e-6, $0.x + $0.w + gap - 1e-6, $0.y + $0.h + gap - 1e-6)) }) { best = (x, y); break }
                }
            }
            guard let b = best else { return nil }
            it.x = b.0; it.y = b.1
            placed.append(it)
        }
        return (placed, placed.map { $0.y + $0.h }.max() ?? 0)
    }

    static func inOneTile(_ a: Double, _ b: Double, _ size: Double) -> Bool { ((a + 1e-6) / size).rounded(.down) == ((b - 1e-6) / size).rounded(.down) }
}

/// How the pieces of one cloth lie on the fabric.
struct FabricPlan {
    var cloth: Cloth
    var width: Double
    var length: Double
    var slots: [(piece: CutPiece, slot: Nesting.Slot)]
}

enum Paper: String, Codable, CaseIterable, Identifiable {
    case a4, letter, a3, roll
    var id: String { rawValue }
    var size: (w: Double, h: Double) {
        switch self {
        case .a4: return (210, 297)
        case .letter: return (215.9, 279.4)
        case .a3: return (297, 420)
        case .roll: return (841, 1189)
        }
    }
    var margin: Double { 10 }
}

/// All printed pieces on one big sheet and the grid of pages that sheet is cut into.
struct PrintPlan {
    var paper: Paper
    var cols: Int, rows: Int
    var tileW: Double, tileH: Double
    var slots: [(piece: CutPiece?, slot: Nesting.Slot)]   // nil = test square
    var pages: [(col: Int, row: Int)]
    var height: Double
}

extension BagPattern {
    func fabricPlan(_ cloth: Cloth, width: Double) -> FabricPlan? {
        let list = pieces.flatMap { p in Array(repeating: p, count: p.quantity[cloth] ?? 0) }
        guard !list.isEmpty else { return nil }
        let usable = width - 20
        let sizes = list.map { p -> (w: Double, h: Double, canTurn: Bool) in
            let b = p.cutBox
            // fold a strip that is longer than the fabric is wide along the fabric instead
            return (b.w, b.h, p.ruler || p.id == .base || p.id == .end || b.w > usable)
        }
        guard let r = Nesting.pack(sizes, width: max(usable, 1), gap: 8) else {
            // too wide for this fabric: fall back to pieces side by side along the length
            let long = sizes.map { max($0.w, $0.h) }.reduce(0, +)
            return FabricPlan(cloth: cloth, width: width, length: long, slots: [])
        }
        return FabricPlan(cloth: cloth, width: width, length: r.height + 20, slots: r.slots.map { (list[$0.index], $0) })
    }

    func printPlan(_ paper: Paper, strips: Bool) -> PrintPlan {
        let list = pieces.filter { strips || !$0.ruler }
        let m = paper.margin, tw = paper.size.w - 2 * m, th = paper.size.h - 2 * m
        let square = 67.0
        var sizes: [(w: Double, h: Double, canTurn: Bool)] = list.map { ($0.cutBox.w + 2, $0.cutBox.h + 2, true) }
        sizes.append((square, square, false))
        if paper == .roll {
            let widest = sizes.map { min($0.w, $0.h) }.max() ?? tw
            let r = Nesting.pack(sizes, width: max(tw, widest), gap: 8)!
            let slots = r.slots.map { s in (piece: s.index < list.count ? list[s.index] : nil, slot: s) }
            return PrintPlan(paper: paper, cols: 1, rows: 1, tileW: max(tw, widest), tileH: r.height, slots: slots, pages: [(0, 0)], height: r.height)
        }
        var best: PrintPlan?
        // The test square is only useful on one page. Small pieces stay whole too when that costs no extra paper.
        for tidy in [true, false] { for cols in 1...12 {
            guard let r = Nesting.pack(sizes, width: Double(cols) * tw, gap: 5, tile: (tw, th), whole: { tidy || $0 == list.count }) else { continue }
            let rows = Int((r.height / th).rounded(.up))
            var pages: [(col: Int, row: Int)] = []
            for row in 0..<rows { for col in 0..<cols {
                let tile = Box2(Double(col) * tw, Double(row) * th, Double(col + 1) * tw, Double(row + 1) * th)
                if r.slots.contains(where: { Box2($0.x, $0.y, $0.x + $0.w, $0.y + $0.h).intersects(tile) }) { pages.append((col, row)) }
            } }
            if best == nil || pages.count < best!.pages.count {
                best = PrintPlan(paper: paper, cols: cols, rows: rows, tileW: tw, tileH: th, slots: r.slots.map { s in (piece: s.index < list.count ? list[s.index] : nil, slot: s) }, pages: pages, height: r.height)
            }
        } }
        return best!
    }
}
