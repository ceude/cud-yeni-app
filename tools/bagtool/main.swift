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
    let pages = PatternBook.book(Drafter.build(spec), name: "Mina", paper: paper, fabricWidth: units == .cm ? 1400 : 1117.6, strips: false, voice, BookColors(outer: Ink(0xE8A0B4), lining: Ink(0xF2D272), accent: Ink(0x1B7F79)))
    for (i, p) in pages.enumerated() { try! SVG.page(p, wrap: wrap).write(toFile: dir + String(format: "/%@-%02d.svg", id.rawValue, i), atomically: true, encoding: .utf8) }
    print(id.rawValue, pages.count, "pages")
}
