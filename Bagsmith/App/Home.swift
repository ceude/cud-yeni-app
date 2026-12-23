import SwiftUI

struct Home: View {
    @Binding var path: [Route]
    var zoom: Namespace.ID
    /// The first page of all: the opening ends here.
    var leads = true
    @Environment(Library.self) private var library
    @Environment(Prefs.self) private var prefs
    @Environment(Gallery.self) private var gallery
    @State private var mine = false
    @State private var settings = false
    @State private var fresh: [Design] = Catalog.all.map { Design.fresh($0.id) }
    @State private var renaming: Design?
    @State private var name = ""

    @Environment(\.horizontalSizeClass) private var width

    private var edge: CGFloat { width == .compact ? 18 : 40 }
    private var gap: CGFloat { width == .compact ? 14 : 24 }
    /// Eleven bags, one of them twice as wide: they fill three or four columns to the last place.
    private func columns(_ n: Int) -> [GridItem] { Array(repeating: GridItem(.flexible(), spacing: gap, alignment: .top), count: n) }

    var body: some View {
        GeometryReader { page in
            let fold = Fold(rest: page.frame(in: .global).minY, mark: Wordmark.high(Fold.size))
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 0) {
                        // stays above the page and folds up while it runs underneath
                        head(fold).zIndex(1)
                        Tabs(items: [(false, loc("home.patterns")), (true, loc("home.mine"))], value: $mine).padding(.bottom, 14).rises(1)
                        Group { if mine { saved } else if width == .compact { catalog } else { wall(page.size.width) } }.rises(2)
                    }
                    .padding(.horizontal, edge).padding(.bottom, 48)
                    #if DEBUG
                    .overlay(alignment: .top) { Color.clear.frame(width: 1, height: 1).id("demo").padding(.top, CGFloat(UserDefaults.standard.double(forKey: "down"))) }
                    #endif
                }
                #if DEBUG
                .onAppear { if UserDefaults.standard.double(forKey: "down") > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { reader.scrollTo("demo", anchor: .top) } } }
                #endif
            }
        }
        .background(Theme.page)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $settings) { SettingsView() }
        .alert(loc("name.prompt"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(loc("name.prompt"), text: $name)
            Button(loc("ok.save")) { if var d = renaming { d.name = name.trimmingCharacters(in: .whitespaces); library.save(d) } }
            Button(loc("ok.cancel"), role: .cancel) {}
        }
        .onAppear {
            #if DEBUG
            if Demo.scene == "settings" { settings = true }
            if Demo.scene == "mine" { mine = true; if Demo.owner { Demo.fill(library) } else if library.bags.isEmpty { for i in [PatternID.crossbody, .tote, .drawstring] { library.save(.fresh(i)) } } }
            #endif
        }
    }

    /// Every layer is as tall as the open header, so all of them read the same distance.
    private func head(_ f: Fold) -> some View {
        ZStack(alignment: .top) {
            // reaches up behind the clock
            Theme.page.frame(height: f.open + 300).padding(.horizontal, -edge).frame(height: f.open, alignment: .bottom)
                .visualEffect { c, g in c.offset(y: f.held(g)) }
            LinearGradient(colors: [Theme.page, Theme.page.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 16).padding(.horizontal, -edge).frame(height: f.open, alignment: .bottom).offset(y: 16)
                .visualEffect { c, g in c.offset(y: f.held(g)).opacity(f.veil(g)) }
                .allowsHitTesting(false)
            Wordmark(size: Fold.size, leads: leads).padding(.top, Fold.top).frame(height: f.open, alignment: .top)
                .visualEffect { c, g in c.scaleEffect(f.scale(g), anchor: f.anchor).offset(y: f.lift(g)) }
            HStack {
                Spacer()
                Button { settings = true } label: { Image(systemName: "gearshape").font(.system(size: 19, weight: .regular)).foregroundStyle(Theme.ink).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(Press(scale: 0.9)).accessibilityLabel(loc("set.title"))
            }
            .padding(.trailing, -10).padding(.top, 8).rises(0).frame(height: f.open, alignment: .top)
            .visualEffect { c, g in c.offset(y: max(0, f.gone(g))) }
        }
        .frame(height: f.open, alignment: .top)
    }

    private var catalog: some View {
        VStack(spacing: 30) {
            // one bag gets the stage, the others stand beside each other
            tile(fresh[0], large: true)
            LazyVGrid(columns: columns(2), spacing: 30) { ForEach(fresh.dropFirst()) { d in tile(d) } }
        }
        .transition(.opacity)
    }

    /// The same on a wide screen: the first bag takes two places.
    private func wall(_ room: CGFloat) -> some View {
        let n = room > 1150 ? 4 : 3
        let one: CGFloat = max(80, (room - edge * 2 - gap * CGFloat(n - 1)) / CGFloat(n)), two: CGFloat = one * 2 + gap
        return VStack(spacing: 36) {
            HStack(alignment: .top, spacing: gap) {
                tile(fresh[0], large: true, shape: two / one * 0.94).frame(width: two)
                ForEach(fresh[1..<(n - 1)]) { d in tile(d) }
            }
            LazyVGrid(columns: columns(n), spacing: 36) { ForEach(fresh[(n - 1)...]) { d in tile(d) } }
        }
        .transition(.opacity)
    }

    private func tile(_ d: Design, large: Bool = false, shape: CGFloat? = nil) -> some View {
        Button { open(d) } label: { BagTile(design: d, large: large, shape: shape) }
            .buttonStyle(Press(scale: 0.985))
            .zoomSource(d.id, in: zoom)
    }

    @ViewBuilder private var saved: some View {
        if library.bags.isEmpty {
            VStack(spacing: 14) {
                if let i = gallery.picture(fresh[7]) { Image(uiImage: i).resizable().scaledToFit().frame(height: 190) }
                Text(loc("home.empty.t")).font(.display(24)).foregroundStyle(Theme.ink)
                Text(loc("home.empty.b")).font(.body).foregroundStyle(Theme.soft).multilineTextAlignment(.center)
                Button(loc("home.browse")) { withAnimation(Theme.spring) { mine = false } }.font(.headline).padding(.top, 4)
            }
            .frame(maxWidth: .infinity).padding(.top, 30).padding(.horizontal, 20)
            .transition(.opacity)
        } else {
            LazyVGrid(columns: columns(width == .compact ? 1 : 2), spacing: 18) {
                ForEach(library.bags) { d in
                    Button { open(d) } label: { SavedRow(design: d) }
                        .buttonStyle(Press())
                        .zoomSource(d.id, in: zoom)
                        .contextMenu {
                            Button(loc("ok.rename"), systemImage: "pencil") { name = d.name; renaming = d }
                            Button(loc("ok.delete"), systemImage: "trash", role: .destructive) { withAnimation(Theme.spring) { library.remove(d) } }
                        }
                }
            }
            .transition(.opacity)
        }
    }

    private func open(_ d: Design) { Haptic.tap(); path.append(.studio(d)) }
}

/// The header follows the finger: the white band closes and the mark shrinks with it, then both stay at the top. Works on what is drawn
/// only, nothing is laid out again while the page moves.
struct Fold: Sendable {
    static let size: CGFloat = 25, top: CGFloat = 14
    private static let small: CGFloat = 0.56, tight: CGFloat = 7
    let rest: CGFloat, open: CGFloat, way: CGFloat, anchor: UnitPoint

    /// Where the header lies while nothing is scrolled, and how tall the mark is.
    init(rest: CGFloat, mark: CGFloat) {
        self.rest = rest
        open = Fold.top + mark + 18
        way = open - (Fold.tight + mark * Fold.small + 9)
        anchor = UnitPoint(x: 0.5, y: Fold.top / open)
    }
    func gone(_ g: GeometryProxy) -> CGFloat { rest - g.frame(in: .global).minY }
    /// Closed, it no longer moves.
    func held(_ g: GeometryProxy) -> CGFloat { max(0, gone(g) - way) }
    func veil(_ g: GeometryProxy) -> Double { Double(min(1, held(g) / 24)) }
    private func part(_ g: GeometryProxy) -> CGFloat {
        let x: CGFloat = min(1, max(0, gone(g) / way))
        return x * x * (3 - 2 * x)
    }
    func scale(_ g: GeometryProxy) -> CGFloat { 1 - (1 - Fold.small) * part(g) }
    func lift(_ g: GeometryProxy) -> CGFloat { max(0, gone(g)) - (Fold.top - Fold.tight) * part(g) }
}

/// A bag in its niche, the words underneath.
struct BagTile: View {
    var design: Design
    var large = false
    /// Width by height of the picture, if not the usual one.
    var shape: CGFloat?
    @Environment(Gallery.self) private var gallery
    @Environment(Shop.self) private var shop

    var body: some View {
        let info = Catalog.info(design.spec.pattern)
        VStack(alignment: .leading, spacing: 0) {
            Theme.tile
                .aspectRatio(shape ?? (large ? 1.02 : 0.94), contentMode: .fit)
                .overlay {
                    if let i = gallery.picture(design, large: large) {
                        Image(uiImage: i).resizable().scaledToFit().padding(large ? 2 : 3)
                            // a little depth while the page moves
                            .visualEffect { c, g in c.offset(y: (g.frame(in: .scrollView).midY - 420) * -0.022) }
                            .transition(.opacity)
                    }
                }
                .clipShape(.card)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(loc("pattern." + info.id.rawValue)).font(.display(large ? 24 : 18, .headline)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                    Text(loc("level.\(info.level)") + " · " + duration(info.minutes)).font(.footnote).foregroundStyle(Theme.soft).lineLimit(1).minimumScaleFactor(0.75)
                }
                Spacer(minLength: 0)
                if info.free && !shop.unlocked { Text(loc("home.free")).font(.footnote.weight(.medium)).foregroundStyle(Theme.thread) }
            }
            .padding(.top, large ? 14 : 11).padding(.horizontal, 4)
        }
        .onAppear { gallery.load(design, large: large) }
        .accessibilityElement(children: .combine)
    }

    private func duration(_ m: Int) -> String {
        if m < 120 { return loc("time.minutes", "\(m)") }
        let h = Double(m) / 60
        return loc("time.hours", h == h.rounded() ? "\(Int(h))" : h.formatted(.number.precision(.fractionLength(1))))
    }
}

struct SavedRow: View {
    var design: Design
    @Environment(Gallery.self) private var gallery
    @Environment(Prefs.self) private var prefs
    var body: some View {
        HStack(spacing: 18) {
            Theme.tile.frame(width: 118, height: 118)
                .overlay { if let i = gallery.picture(design) { Image(uiImage: i).resizable().scaledToFit().padding(6) } }
                .clipShape(.card)
            VStack(alignment: .leading, spacing: 5) {
                Text(design.title).font(.display(21, .headline)).foregroundStyle(Theme.ink).lineLimit(2).multilineTextAlignment(.leading)
                Text(PatternBook.finished(design.spec, prefs.voice)).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.soft)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .onAppear { gallery.load(design) }
    }
}
