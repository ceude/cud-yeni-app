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

    private let columns = [GridItem(.adaptive(minimum: 158, maximum: 280), spacing: 14, alignment: .top)]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ZStack(alignment: .top) {
                    Wordmark(leads: leads).padding(.top, 6)
                    HStack {
                        Spacer()
                        Button { settings = true } label: { Image(systemName: "gearshape").font(.system(size: 19, weight: .regular)).foregroundStyle(Theme.ink).frame(width: 44, height: 44).contentShape(Rectangle()) }
                            .buttonStyle(Press(scale: 0.9)).accessibilityLabel(loc("set.title"))
                    }
                    .padding(.trailing, -10).rises(0)
                }
                Tabs(items: [(false, loc("home.patterns")), (true, loc("home.mine"))], value: $mine).padding(.top, 18).padding(.bottom, 14).rises(1)
                Group { if mine { saved } else { catalog } }.rises(2)
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 48)
        }
        .background(Theme.page)
        // pages run under the clock, softly
        .overlay(alignment: .top) { Color.clear.frame(height: 0).background(Theme.page.opacity(0.94)) }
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
            if Demo.scene == "mine" { mine = true; if library.bags.isEmpty { for i in [PatternID.crossbody, .tote, .drawstring] { library.save(.fresh(i)) } } }
            #endif
        }
    }

    private var catalog: some View {
        VStack(spacing: 30) {
            // one bag gets the stage, the others stand beside each other
            if width == .compact { tile(fresh[0], large: true) }
            LazyVGrid(columns: columns, spacing: 30) {
                ForEach(width == .compact ? Array(fresh.dropFirst()) : fresh) { d in tile(d) }
            }
        }
        .transition(.opacity)
    }

    private func tile(_ d: Design, large: Bool = false) -> some View {
        Button { open(d) } label: { BagTile(design: d, large: large) }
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
            LazyVStack(spacing: 18) {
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

/// A bag in its niche, the words underneath.
struct BagTile: View {
    var design: Design
    var large = false
    @Environment(Gallery.self) private var gallery

    var body: some View {
        let info = Catalog.info(design.spec.pattern)
        VStack(alignment: .leading, spacing: 0) {
            Theme.tile
                .aspectRatio(large ? 1.02 : 0.94, contentMode: .fit)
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
                if info.free { Text(loc("home.free")).font(.footnote.weight(.medium)).foregroundStyle(Theme.thread) }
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
