import SwiftUI

/// A bag somebody is making: sizes, fabrics and how far they've sewn.
struct Design: Codable, Hashable, Identifiable {
    var id = UUID()
    var name = ""
    var spec: BagSpec
    var outer: FabricChoice
    var lining: FabricChoice
    var done: Set<String> = []

    static func fresh(_ id: PatternID) -> Design {
        let s = Catalog.info(id).base
        func d(_ a: Weave, _ i: Int, _ b: Weave, _ j: Int) -> Design { Design(spec: s, outer: FabricChoice(a, i), lining: FabricChoice(b, j)) }
        switch id {
        case .tote: return d(.stripe, 10, .plain, 12)
        case .pouch: return d(.plain, 19, .plain, 10)
        case .cosmetic: return d(.gingham, 14, .plain, 11)
        case .boxy: return d(.plain, 11, .plain, 15)
        case .drawstring: return d(.plain, 17, .plain, 13)
        case .basket: return d(.check, 16, .plain, 12)
        case .sleeve: return d(.plain, 14, .plain, 11)
        case .crossbody: return d(.plain, 12, .stripe, 10)
        case .bucket: return d(.plain, 13, .plain, 17)
        case .gym: return d(.wide, 10, .plain, 10)
        case .barrel: return d(.stripe, 15, .plain, 19)
        }
    }

    var title: String { name.isEmpty ? loc("pattern." + spec.pattern.rawValue) : name }
}

@MainActor @Observable final class Library {
    private(set) var bags: [Design] = []
    private let url: URL

    init(file: String = "bags.json") {
        url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(file)
        if let d = try? Data(contentsOf: url), let b = try? JSONDecoder().decode([Design].self, from: d) { bags = b }
    }

    func has(_ d: Design) -> Bool { bags.contains { $0.id == d.id } }
    func save(_ d: Design) {
        if let i = bags.firstIndex(where: { $0.id == d.id }) { if bags[i] == d { return }; bags[i] = d } else { bags.insert(d, at: 0) }
        write()
    }
    func remove(_ d: Design) { bags.removeAll { $0.id == d.id }; write() }
    private func write() { if let d = try? JSONEncoder().encode(bags) { try? d.write(to: url, options: .atomic) } }
}

/// Things the user sets once.
@MainActor @Observable final class Prefs {
    var units: Units { didSet { UserDefaults.standard.set(units.rawValue, forKey: "units") } }
    var paper: Paper { didSet { UserDefaults.standard.set(paper.rawValue, forKey: "paper") } }
    var width: Double { didSet { UserDefaults.standard.set(width, forKey: "width") } }
    var welcomed: Bool { didSet { UserDefaults.standard.set(welcomed, forKey: "welcomed") } }

    init() {
        let d = UserDefaults.standard, us = Locale.current.measurementSystem == .us
        units = d.string(forKey: "units").flatMap(Units.init) ?? (us ? .inch : .cm)
        let region = Locale.current.region?.identifier ?? ""
        paper = d.string(forKey: "paper").flatMap(Paper.init) ?? (["US", "CA", "MX", "PH", "CL", "CO"].contains(region) ? .letter : .a4)
        let w = d.double(forKey: "width")
        width = w > 0 ? w : (us ? 44 * 25.4 : (region == "JP" || region == "KR" ? 1100 : 1400))
        welcomed = d.bool(forKey: "welcomed")
    }

    var comma: Bool { Locale.current.decimalSeparator == "," }
    var widths: [Double] { units == .inch ? [44 * 25.4, 54 * 25.4, 60 * 25.4] : [1100, 1400, 1500] }
    var nearestWidth: Double { widths.min { abs($0 - width) < abs($1 - width) } ?? 1400 }
    func len(_ mm: Double) -> String { units.text(mm, comma: comma) }
    func widthText(_ mm: Double) -> String { units == .cm ? "\(Int(mm / 10)) cm" : units.text(mm) }

    var voice: BookVoice { BookVoice(units: units, comma: comma, say: { locArgs($0, $1) }, height: InkPen.height) }
}
