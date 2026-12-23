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
        .fullScreenCover(isPresented: $offer) { Paywall(first: true) }
        .onAppear {
            #if DEBUG
            if Demo.on { Demo.route(&path); welcome = Demo.scene == "welcome" || (Demo.scene == "opening" && UserDefaults.standard.bool(forKey: "hi")); offer = Demo.scene == "offer"; return }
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
/// Launch arguments that open a given screen, for screenshots: -demo <scene> [-pattern <id>].
@MainActor enum Demo {
    static var scene: String { UserDefaults.standard.string(forKey: "demo") ?? "" }
    static var on: Bool { !scene.isEmpty }
    static var design: Design { .fresh(UserDefaults.standard.string(forKey: "pattern").flatMap(PatternID.init) ?? .tote) }
    static func route(_ path: inout [Route]) {
        switch scene {
        case "studio", "fabric", "details", "open", "inside": path = [.studio(design)]
        case "pieces", "plan", "steps", "print", "pay", "film": path = [.pattern(design)]
        default: break
        }
    }
}
#endif
