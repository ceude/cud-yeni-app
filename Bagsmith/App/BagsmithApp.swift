import SwiftUI

@main struct BagsmithApp: App {
    @State private var library = Library()
    @State private var prefs = Prefs()
    @State private var shop = Shop()
    @State private var gallery = Gallery()

    var body: some Scene {
        WindowGroup {
            Root()
                .environment(library).environment(prefs).environment(shop).environment(gallery)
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
    @Namespace private var zoom

    var body: some View {
        NavigationStack(path: $path) {
            Home(path: $path, zoom: zoom)
                .navigationDestination(for: Route.self) { r in
                    switch r {
                    case .studio(let d): Studio(design: d, path: $path).zoomed(from: d.id, in: zoom)
                    case .pattern(let d): PatternScreen(design: d)
                    }
                }
        }
        #if DEBUG
        .overlay { if Demo.scene == "films" { FilmSheet(design: Demo.design) } }
        #endif
        .fullScreenCover(isPresented: $offer) { Paywall(first: true) }
        .fullScreenCover(isPresented: $welcome, onDismiss: {
            // once, and only if the App Store has told us the price
            if !shop.unlocked && shop.product != nil { offer = true }
        }) {
            Welcome { start in
                prefs.welcomed = true
                if start { path = [.studio(.fresh(.tote))] }
                welcome = false
            }
        }
        .onAppear {
            #if DEBUG
            if Demo.on { Demo.route(&path); welcome = Demo.scene == "welcome"; offer = Demo.scene == "offer"; return }
            #endif
            if !prefs.welcomed { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { welcome = true } }
        }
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
