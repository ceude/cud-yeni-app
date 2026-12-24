import SwiftUI

@main struct BagsmithApp: App {
    @State private var library = Library()
    @State private var prefs = Prefs()
    @State private var shop = Shop()
    @State private var gallery = Gallery()
    @State private var curtain = Curtain()

    var body: some Scene {
        WindowGroup {
            Root()
                .environment(library).environment(prefs).environment(shop).environment(gallery).environment(curtain)
                .tint(Theme.ink)
                .preferredColorScheme(.light)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }
}

enum Route: Hashable { case studio(Design), pattern(Design) }

struct Root: View {
    @Environment(Prefs.self) private var prefs
    @State private var path: [Route] = []
    @Environment(Shop.self) private var shop
    @Environment(Gallery.self) private var gallery
    @State private var welcome = false
    @State private var offer = false
    @Environment(Curtain.self) private var curtain
    @Namespace private var zoom

    var body: some View {
        ZStack {
            NavigationStack(path: $path) {
                Home(path: $path, zoom: zoom, leads: !welcome)
                    .navigationDestination(for: Route.self) { r in
                        switch r {
                        case .studio(let d): Studio(design: d, path: $path).zoomed(from: d.id, in: zoom)
                        case .pattern(let d): PatternScreen(design: d)
                        }
                    }
            }
            .accessibilityHidden(welcome || !curtain.over)
            if welcome { Welcome(finish: begin).transition(.asymmetric(insertion: .identity, removal: .opacity)).zIndex(1) }
            if !curtain.over { Opening().transition(.identity).zIndex(2) }
        }
        #if DEBUG
        .overlay { if Demo.scene == "films" { FilmSheet(design: Demo.design) } }
        #endif
        .fullScreenCover(isPresented: $offer) {
            #if DEBUG
            Paywall(first: true, design: Demo.scene == "doors" ? Demo.design : .fresh(.crossbody))
            #else
            Paywall(first: true)
            #endif
        }
        .onAppear {
            #if DEBUG
            if Demo.scene == "renders" { Demo.renders() }
            if Demo.scene == "lab" { Demo.lab(gallery) }
            if Demo.on { Demo.route(&path); welcome = Demo.scene == "welcome" || (Demo.scene == "opening" && UserDefaults.standard.bool(forKey: "hi")); offer = Demo.scene == "offer" || Demo.scene == "doors"; return }
            #endif
            if !prefs.welcomed { welcome = true }
        }
    }

    private func begin(_ start: Bool) {
        prefs.welcomed = true
        if start { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { path = [.studio(.fresh(.tote))] } }
        withAnimation(.easeInOut(duration: 0.55)) { welcome = false }
        // once, and only if the App Store has told us the price
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { if !shop.unlocked && shop.product != nil { offer = true } }
    }
}

extension View {
    /// The tile grows into its studio where the system can do that.
    @ViewBuilder func zoomed(from id: some Hashable, in space: Namespace.ID) -> some View {
        #if compiler(>=6.0)
        if #available(iOS 18.0, *) { navigationTransition(.zoom(sourceID: id, in: space)) } else { self }
        #else
        self
        #endif
    }
    @ViewBuilder func zoomSource(_ id: some Hashable, in space: Namespace.ID) -> some View {
        #if compiler(>=6.0)
        if #available(iOS 18.0, *) { matchedTransitionSource(id: id, in: space) } else { self }
        #else
        self
        #endif
    }
}

#if DEBUG
/// Launch arguments that open a given screen, for screenshots: -demo <scene> [-pattern <id>] [-weave <id> -tint <n>] [-round <mm>] [-done <steps>].
/// With -owner 1 everything has been bought. -calm 1 draws less, for slow test machines.
/// -demo close looks at one spot: -x -y -z from 0 to 2 through the bag, -zoom, -yaw, -pitch.
@MainActor enum Demo {
    static var scene: String { UserDefaults.standard.string(forKey: "demo") ?? "" }
    static var on: Bool { !scene.isEmpty }
    static var owner: Bool { UserDefaults.standard.bool(forKey: "owner") }
    static var design: Design {
        let d = UserDefaults.standard
        var b = bag(d.string(forKey: "pattern").flatMap(PatternID.init) ?? .tote)
        if let w = d.string(forKey: "weave").flatMap(Weave.init) { b.outer = FabricChoice(w, d.integer(forKey: "tint")) }
        let steps = Drafter.build(b.spec).steps.prefix(d.integer(forKey: "done"))
        b.done = Set(steps.map { $0.key })
        return b
    }
    /// Sizes that are round in inches too.
    static func bag(_ id: PatternID) -> Design {
        var b = Design.fresh(id)
        let step: Double = UserDefaults.standard.double(forKey: "round")
        if step > 0 { for f in [DimField.w, .h, .d, .extra] { b.spec[f] = (b.spec[f] / step).rounded() * step } }
        return b
    }
    /// The shelf of somebody who sews a lot.
    static func fill(_ library: Library) {
        for b in library.bags { library.remove(b) }
        let shelf: [(PatternID, Weave, Int)] = [(.gym, .wide, 10), (.basket, .check, 16), (.sleeve, .plain, 14), (.bucket, .plain, 13), (.cosmetic, .gingham, 14), (.tote, .stripe, 10), (.crossbody, .plain, 12)]
        for s in shelf { var b = bag(s.0); b.outer = FabricChoice(s.1, s.2); library.save(b) }
    }
    /// Every bag as a large picture on nothing, for the App Store pictures. Lands in the app's documents.
    static func renders() {
        guard let home = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let all: [Design] = Catalog.all.map { bag($0.id) }
        Task.detached {
            var facts: [String: Double] = [:]
            for d in all { for (name, yaw) in [("l", Float(-0.48)), ("r", Float(0.42))] {
                let (img, far) = Gallery.large(d, side: 1800, yaw: yaw)
                let key: String = d.spec.pattern.rawValue + "-" + name
                facts[key] = Double(far)
                try? img.pngData()?.write(to: home.appendingPathComponent(key + ".png"))
            } }
            try? JSONEncoder().encode(facts).write(to: home.appendingPathComponent("facts.json"))
        }
    }
    /// Lists who listens to the fingers above a view, from the view up to the window.
    @MainActor static func fingers(_ v: UIView) {
        var out = "", at: UIView? = v
        while let u = at {
            out += "\(type(of: u))  next \(type(of: u.next as Any))\n"
            for g in u.gestureRecognizers ?? [] { out += "    \(type(of: g)) < \(String(describing: g.superclass ?? NSObject.self))  on \(g.isEnabled)  name \(g.name ?? "-")  delegate \(g.delegate.map { String(describing: type(of: $0)) } ?? "-")\n" }
            at = u.superview
        }
        guard let home = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? out.write(to: home.appendingPathComponent("fingers.txt"), atomically: true, encoding: .utf8)
    }
    /// Does the light of the room reach every picture, from any thread and while others are being made? Writes what it measures into the app's documents.
    static func lab(_ gallery: Gallery) {
        guard let home = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let d = bag(.boxy), begun = Date()
        @Sendable func one(_ name: String, own: Bool = false) {
            let t = Date(), st = BagStage()
            st.margin = 1.12; st.drop = 0; st.air = 1; st.showNow(d); st.look(yaw: -0.48, pitch: 0.2, at: true); st.step(1.0 / 60, aspect: 1)
            if own, let c = Looks.studio.cgImage?.copy() { st.scene.lightingEnvironment.contents = UIImage(cgImage: c) }
            var seen: [Int] = []
            let p = Portrait.take(st.scene, st.camera, CGSize(width: 420, height: 420)) { seen.append($0) }
            try? p.image.pngData()?.write(to: home.appendingPathComponent("lab-\(name).png"))
            let line = "\(name) at \(Int(t.timeIntervalSince(begun)))s took \(String(format: "%.1f", -t.timeIntervalSinceNow))s lit \(p.lit) seen \(seen.prefix(12)) … \(seen.last ?? -1) (\(seen.count))\n"
            let f = home.appendingPathComponent("lab.txt"), old = (try? String(contentsOf: f, encoding: .utf8)) ?? ""
            try? (old + line).write(to: f, atomically: true, encoding: .utf8)
        }
        Task { @MainActor in
            await Task.detached { one("1-start-detached"); one("2-start-detached-again") }.value
            for _ in 0..<150 where Catalog.all.contains(where: { gallery.picture(Design.fresh($0.id)) == nil }) { try? await Task.sleep(for: .seconds(1)) }
            await Task.detached { one("3-calm-detached"); one("4-calm-own-image", own: true) }.value
            one("5-main")
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in Gallery.queue.async { one("6-gallery"); c.resume() } }
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in DispatchQueue.global().async { one("7-global"); c.resume() } }
            try? "done".write(to: home.appendingPathComponent("lab-done.txt"), atomically: true, encoding: .utf8)
        }
    }
    static func route(_ path: inout [Route]) {
        switch scene {
        case "studio", "fabric", "details", "open", "inside", "full", "close", "fingers": path = [.studio(design)]
        case "pieces", "plan", "steps", "print", "pay", "film": path = [.pattern(design)]
        default: break
        }
    }
}
#endif
