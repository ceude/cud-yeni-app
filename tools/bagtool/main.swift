import Foundation
@testable import BagCore

// Preview tool for Linux: `bagtool mesh <dir>` writes every bag as JSON for tools/preview (three.js).
let args = CommandLine.arguments
let dir = args.count > 2 ? args[2] : "."
func write(_ name: String, _ o: Any) { try! JSONSerialization.data(withJSONObject: o).write(to: URL(fileURLWithPath: dir + "/" + name)) }
if args.count > 1, args[1] == "mesh" {
    for info in Catalog.all {
        let t = Date()
        let p = Drafter.build(info.base), m = ClothSim.settle(p.solid)
        print(info.id.rawValue, "verts", m.parts.reduce(0) { $0 + $1.positions.count }, String(format: "strain %.3f  %.0f ms", m.strain, -t.timeIntervalSinceNow * 1000))
        write(info.id.rawValue + ".json", ["low": [m.low.x, m.low.y, m.low.z], "high": [m.high.x, m.high.y, m.high.z], "parts": m.parts.map { q -> [String: Any] in
            ["m": "\(q.material)", "p": q.positions.flatMap { [$0.x, $0.y, $0.z] }, "n": q.normals.flatMap { [$0.x, $0.y, $0.z] }, "uv": q.uv.flatMap { [$0.x, $0.y] }, "i": q.indices.map { Int($0) }]
        }])
    }
}

// `bagtool book <dir> <pattern> [lang] [paper] [inch]` writes the printed pattern as SVG pages.
if args.count > 3, args[1] == "book", let id = PatternID(rawValue: args[3]) {
    let lang = args.count > 4 ? args[4] : "en", paper = args.count > 5 ? Paper(rawValue: args[5])! : .a4, units: Units = args.count > 6 ? .inch : .cm
    let words = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "out/strings-\(lang).json"))) as! [String: String]
    func glyph(_ c: Character) -> Double { let v = c.unicodeScalars.first!.value; return v > 0x2E80 ? 1 : (c == " " ? 0.28 : (c.isUppercase ? 0.68 : ("iljtf.,'’:;|".contains(c) ? 0.3 : 0.55))) }
    func wrap(_ s: String, _ size: Double, _ bold: Bool, _ w: Double) -> [String] {
        var lines: [String] = [], cur = "", len = 0.0
        let cjk = lang == "ja"
        for word in cjk ? s.map(String.init) : s.components(separatedBy: " ") {
            let l = word.reduce(0) { $0 + glyph($1) } * size * (bold ? 1.05 : 1)
            if len + l > w, !cur.isEmpty { lines.append(cur); cur = ""; len = 0 }
            cur += (cur.isEmpty || cjk ? "" : " ") + word; len += l + (cjk ? 0 : 0.28 * size)
        }
        return lines + [cur]
    }
    let voice = BookVoice(units: units, comma: lang != "en", say: { k, a in fillIn(words[k] ?? "??\(k)", a) }, height: { t, s, b, w in Double(wrap(t, s, b, w).count) * s * 1.3 })
    var spec = Catalog.info(id).base
    if Catalog.info(id).canPocket { spec.pocket = true }
    // SIZE=500x400x200 in millimetres
    if let z = ProcessInfo.processInfo.environment["SIZE"]?.split(separator: "x").compactMap({ Double($0) }), z.count == 3 { spec.w = z[0]; spec.h = z[1]; spec.d = z[2] }
    let plan = Drafter.build(spec).printPlan(paper, strips: false)
    print("plan", plan.cols, plan.rows, plan.tileW, plan.tileH, paper.margin, plan.pages.map { "\($0.col),\($0.row)" }.joined(separator: " "))
    for q in Drafter.build(spec).pieces { let b = Box2(q.cut); print("piece", q.id.rawValue, b.w, b.h) }
    let pages = PatternBook.book(Drafter.build(spec), name: "Mina", paper: paper, fabricWidth: units == .cm ? 1400 : 1117.6, strips: false, voice, BookColors(outer: Ink(0xE8A0B4), lining: Ink(0xF2D272), accent: Ink(0x1B7F79)))
    for (i, p) in pages.enumerated() { try! SVG.page(p, wrap: wrap).write(toFile: dir + String(format: "/%@-%02d.svg", id.rawValue, i), atomically: true, encoding: .utf8) }
    print(id.rawValue, pages.count, "pages")
}

// `bagtool film <dir> <pattern> [frames] [lined|unlined] [steps]` writes every step's film (or those whose key matches) as JSON for tools/filmsheet.js.
if args.count > 3, args[1] == "film" {
    func n(_ v: Double) -> Double { (v * 100).rounded() / 100 }
    func a(_ v: V3) -> [Double] { [n(v.x), n(v.y), n(v.z)] }
    for id in args[3] == "all" ? PatternID.allCases : [PatternID(rawValue: args[3])!] {
        var spec = Catalog.info(id).base
        if Catalog.info(id).canPocket { spec.pocket = true }
        if args.count > 5, args[5] == "unlined" { spec.lined = false; spec.pocket = false }
        // SIZE=min or max: the smallest or largest bag that can be set; or width,height,depth,extra
        if let size = ProcessInfo.processInfo.environment["SIZE"] {
            let own = size.split(separator: ",").compactMap { Double($0) }
            if own.count == 4 { spec.w = own[0]; spec.h = own[1]; spec.d = own[2]; spec.extra = own[3] } else { for d in Catalog.info(id).dims { spec[d.field] = size == "max" ? d.max : d.min } }
            spec = Limits.valid(spec)
        }
        let bag = Drafter.build(spec), count = args.count > 4 ? Int(args[4])! : 8
        for (k, step) in bag.steps.enumerated() {
            if args.count > 6, step.key.range(of: args[6], options: .regularExpression) == nil { continue }
            guard let f = FilmMaker.film(step, bag) else { print("no film", id.rawValue, step.key); continue }
            var frames: [[String: Any]] = []
            let t0 = Date()
            for i in 0..<count {
                let t = f.length * (Double(i) + 0.5) / Double(count), c = f.frame(t)
                frames.append(["t": n(t), "target": a(c.target), "yaw": c.yaw, "pitch": c.pitch, "half": [c.half.x, c.half.y], "deep": c.deep,
                    "sheets": f.sheets.map { s -> [String: Any] in ["a": n(s.alpha(t)), "p": s.alpha(t) > 0.01 ? s.flat.flatMap { a(s.pose($0, t)) } : []] },
                    "threads": f.threads.map { h -> [String: Any] in
                        let s = f.sheets[h.host], show = Int(Double(h.dashes.count) * h.act.steady(t) + 0.001), al = h.alpha(t) * s.alpha(t)
                        var p: [Double] = []
                        if al > 0.02 { for d in h.dashes.prefix(show) { for q in [d.0, d.1] { p += a(s.pose(q, t) + s.up(q, t) * (h.side * h.lift)) } } }
                        return ["a": al, "ink": h.ink.rawValue, "w": h.width, "p": p]
                    },
                    "ropes": f.ropes.map { ["a": $0.alpha(t), "r": $0.radius, "p": $0.path(t).flatMap(a)] as [String: Any] },
                    "props": f.props.map { q -> [String: Any] in let m = q.place(t); return ["k": "\(q.kind)", "a": q.alpha(t), "at": a(m.at), "up": a(m.up), "along": a(m.along)] }])
            }
            let ms = -t0.timeIntervalSinceNow * 1000 / Double(count)
            func skin(_ s: Film.Skin) -> String { switch s { case .cloth(let c, let w): return "\(c)\(w ? "W" : "")"; default: return "\(s)" } }
            write(String(format: "%@-%02d-%@.json", id.rawValue, k, step.key), ["frames": frames, "sheets": f.sheets.map { ["face": skin($0.face), "back": skin($0.back), "i": $0.index.map { Int($0) }] as [String: Any] }])
            print(id.rawValue, k, step.key, String(format: "%.1fs  %d sheets  %d points  %.1f ms", f.length, f.sheets.count, f.sheets.reduce(0) { $0 + $1.flat.count }, ms))
        }
    }
}

// `bagtool look <dir>` writes every bag as the app shows it: finer cloth, shade, stitches and the shade on the table.
if args.count > 1, args[1] == "look" {
    for info in Catalog.all where args.count < 4 || args[3...].contains(info.id.rawValue) {
        var spec = info.base
        // UNLINED=1 and SIZE=min, max or "w,h,d,extra" as for the films
        if ProcessInfo.processInfo.environment["UNLINED"] != nil { spec.lined = false; spec.pocket = false }
        if let z = ProcessInfo.processInfo.environment["SIZE"] {
            for (i, d) in info.dims.enumerated() { spec[d.field] = z == "min" ? d.min : (z == "max" ? d.max : Double(z.split(separator: ",")[i])!) }
            spec = Limits.valid(spec)
        }
        let t = Date(), f = StageFrame.make(spec), took = -t.timeIntervalSinceNow * 1000, q = Date()
        _ = StageFrame.make(spec, quick: true)
        print(info.id.rawValue, "verts", f.parts.reduce(0) { $0 + $1.pos.count }, String(format: "%.0f ms, quick %.0f ms", took, -q.timeIntervalSinceNow * 1000))
        let open = ProcessInfo.processInfo.environment["FLAT"] != nil
        func flat(_ a: [SIMD3<Float>]) -> [Double] { a.flatMap { [Double($0.x), Double($0.y), Double($0.z)] } }
        let parts = f.parts.map { (p: StageFrame.Part) -> [String: Any] in
            let sewn = Stitching(p.stitches, open ? p.flat : p.pos, open ? p.pos.map { _ in SIMD3(0, 0, 1) } : p.nrm)
            return ["sp": flat(sewn.pos), "sn": flat(sewn.nrm), "st": sewn.uv.flatMap { [Double($0.x), Double($0.y)] }, "sl": sewn.tone.map { Double($0.x) }, "si": sewn.index.map { Int($0) }, "m": "\(p.material)", "b": p.backed, "bk": flat(p.back), "p": flat(open ? p.flat : p.pos), "n": flat(open ? p.pos.map { _ in SIMD3(0, 0, 1) } : p.nrm), "uv": p.uv.flatMap { [Double($0.x), Double($0.y)] }, "i": p.index.map { Int($0) }, "s": p.shade.map { Double($0.x) }, "in": p.inner.map { Double($0.x) }, "d": p.depth.map { Double($0) },
             "t": p.stitches.flatMap { [Double($0.tri.x), Double($0.tri.y), Double($0.tri.z), Double($0.a.x), Double($0.a.y), Double($0.a.z), Double($0.b.x), Double($0.b.y), Double($0.b.z)] }] }
        let o: [String: Any] = ["low": flat([f.low]), "high": flat([f.high]), "parts": parts, "ground": f.ground.dark.map { Int($0) }, "reach": Double(f.ground.reach), "mid": [Double(f.ground.middle.x), Double(f.ground.middle.y)]]
        write(info.id.rawValue + ".json", o)
    }
}

// `bagtool cut <dir>` writes the cut file of every bag.
if args.count > 1, args[1] == "cut" {
    for info in Catalog.all { try! PatternBook.cutFile(Drafter.build(info.base)).write(toFile: dir + "/" + info.id.rawValue + ".svg", atomically: true, encoding: .utf8) }
}
// How far every small piece of cloth is pulled or squeezed: before and after the fine work on the surface. `bagtool stretch [pattern…]`
if args.count > 1, args[1] == "stretch" {
    func tell(_ name: String, _ pos: [SIMD3<Float>], _ uv: [SIMD2<Float>], _ index: ArraySlice<Int32>, _ flat: Bool) {
        var all: [(Float, SIMD2<Float>, String)] = []
        let idx = Array(index)
        for t in stride(from: 0, to: idx.count, by: 3) {
            let i = Int(idx[t]), j = Int(idx[t + 1]), k = Int(idx[t + 2])
            let a = uv[j] - uv[i], b = uv[k] - uv[i], e = pos[j] - pos[i], f = pos[k] - pos[i], det = a.x * b.y - a.y * b.x
            if abs(det) < 0.5 { continue }
            let du = (e * b.y - f * a.y) / det, dv = (f * a.x - e * b.x) / det, at = (uv[i] + uv[j] + uv[k]) / 3
            all.append(((du * du).sum().squareRoot(), at, "u")); all.append(((dv * dv).sum().squareRoot(), at, "v"))
        }
        all.sort { $0.0 < $1.0 }
        func p(_ f: Double) -> String { String(format: "%.2f", all[min(all.count - 1, Int(f * Double(all.count)))].0) }
        func w(_ a: (Float, SIMD2<Float>, String)) -> String { String(format: "%.2f", a.0) + a.2 + "@\(Int(a.1.x)),\(Int(a.1.y))" }
        let off = Double(all.filter { abs($0.0 - 1) > 0.1 }.count) / Double(all.count) * 100
        print(name, "1%", p(0.01), "10%", p(0.1), "90%", p(0.9), "99%", p(0.99), "off", String(format: "%.1f%%", off), "low", all.prefix(3).map(w), "high", all.suffix(3).map(w))
    }
    for info in Catalog.all where args.count < 3 || args.dropFirst(2).contains(info.id.rawValue) {
        let bag = Drafter.build(info.base), m = ClothSim.settle(bag.solid), f = StageFrame.make(info.base)
        for (a, b) in zip(m.parts, f.parts) {
            guard case .cloth(let id, .outer) = a.material else { continue }
            tell("\(info.id) \(id) sim ", a.positions.map(StageFrame.f), a.uv.map { SIMD2(Float($0.x), Float($0.y)) }, a.indices[...], true)
            tell("\(info.id) \(id) fine", b.pos, b.uv, b.index.prefix(b.cloth), true)
        }
    }
}
// How long the thread of all stitches takes, as it is laid anew in every frame while a bag changes its size: `bagtool thread`
if args.count > 1, args[1] == "thread" {
    for info in Catalog.all {
        var s = info.base
        for d in info.dims { s[d.field] = d.max }
        let f = StageFrame.make(Limits.valid(s)), t = Date()
        var points = 0
        for _ in 0..<20 { points = 0; for p in f.parts where !p.stitches.isEmpty { points += Stitching(p.stitches, p.pos, p.nrm).pos.count } }
        print(info.id.rawValue, "stitches", f.parts.reduce(0) { $0 + $1.stitches.count }, "points", points, String(format: "%.2f ms", -t.timeIntervalSinceNow * 50))
    }
}
// Does the cloth keep its number of points while a bag changes its size? Else it cannot glide. `bagtool glide`
if args.count > 1, args[1] == "glide" {
    for info in Catalog.all {
        var line = info.id.rawValue
        for d in info.dims {
            var same = 0, all = 0, last: [String: Int] = [:]
            for i in 0..<14 {
                var s = info.base
                s[d.field] = min(d.max, max(d.min, s[d.field] + Double(i - 7) * 5))
                let now = Dictionary(uniqueKeysWithValues: StageFrame.make(Limits.valid(s), quick: true).parts.map { ($0.key, $0.whole) })
                for (k, n) in now where last[k] != nil { all += 1; if last[k] == n { same += 1 } }
                last = now
            }
            line += " \(d.field) \(same)/\(all)"
        }
        print(line)
    }
}
