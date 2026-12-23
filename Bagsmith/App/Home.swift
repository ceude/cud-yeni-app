import SwiftUI

struct Home: View {
    @Binding var path: [Route]
    var zoom: Namespace.ID
    @Environment(Library.self) private var library
    @Environment(Prefs.self) private var prefs
    @Environment(Gallery.self) private var gallery
    @State private var mine = false
    @State private var settings = false
    @State private var fresh: [Design] = Catalog.all.map { Design.fresh($0.id) }
    @State private var renaming: Design?
    @State private var name = ""

    private let columns = [GridItem(.adaptive(minimum: 158, maximum: 260), spacing: 14)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: "Bagsmith").font(.display(42, .largeTitle)).foregroundStyle(Theme.ink)
                    Text(loc("home.lead")).font(.title3).foregroundStyle(Theme.soft)
                }
                .accessibilityElement(children: .combine)
                Slider3(items: [(false, loc("home.patterns")), (true, loc("home.mine"))], value: $mine)
                if mine { saved } else { catalog }
            }
            .padding(.horizontal, 18).padding(.bottom, 40)
        }
        .background(Theme.paper)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { settings = true } label: { Image(systemName: "gearshape") }.accessibilityLabel(loc("set.title"))
            }
        }
        .navigationBarTitleDisplayMode(.inline)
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
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(fresh) { d in
                Button { open(d) } label: { EnvelopeCard(design: d) }
                    .buttonStyle(Press())
                    .zoomSource(d.id, in: zoom)
            }
        }
        .transition(.opacity)
    }

    @ViewBuilder private var saved: some View {
        if library.bags.isEmpty {
            VStack(spacing: 14) {
                if let i = gallery.picture(fresh[4]) { Image(uiImage: i).resizable().scaledToFit().frame(height: 190) }
                Text(loc("home.empty.t")).font(.display(24)).foregroundStyle(Theme.ink)
                Text(loc("home.empty.b")).font(.body).foregroundStyle(Theme.soft).multilineTextAlignment(.center)
                Button(loc("home.browse")) { withAnimation(Theme.spring) { mine = false } }.font(.headline).padding(.top, 4)
            }
            .frame(maxWidth: .infinity).padding(.top, 30).padding(.horizontal, 20)
            .transition(.opacity)
        } else {
            LazyVStack(spacing: 12) {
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

/// A pattern envelope, like the ones in the drawer of a fabric shop.
struct EnvelopeCard: View {
    var design: Design
    @Environment(Gallery.self) private var gallery
    @Environment(Prefs.self) private var prefs

    var body: some View {
        let e = Envelope.of(design.spec.pattern), info = Catalog.info(design.spec.pattern)
        VStack(spacing: 0) {
            ZStack {
                e.paper.color
                Circle().fill(e.sun.color).scaleEffect(0.86).offset(y: 22)
                if let i = gallery.picture(design) {
                    Image(uiImage: i).resizable().scaledToFit().padding(.top, 34).padding(.horizontal, 6).padding(.bottom, 4)
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                }
                VStack {
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: String(format: "Nº %02d", info.number)).font(.display(17, .headline))
                        Spacer()
                        if info.free { Text(loc("home.free")).font(.caption.weight(.bold)).padding(.horizontal, 8).padding(.vertical, 4).background(.white, in: Capsule()).foregroundStyle(Theme.ink) }
                    }
                    Spacer()
                }
                .foregroundStyle(e.text.color)
                .padding(12)
            }
            .aspectRatio(0.9, contentMode: .fit)
            .clipped()
            VStack(alignment: .leading, spacing: 3) {
                Text(loc("pattern." + info.id.rawValue)).font(.display(17, .headline)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                Text(loc("level.\(info.level)") + " · " + duration(info.minutes)).font(.caption).foregroundStyle(Theme.soft).lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 11)
            .background(.white)
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .shadow(color: Theme.ink.opacity(0.10), radius: 8, y: 4)
        .onAppear { gallery.load(design) }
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
        let e = Envelope.of(design.spec.pattern)
        HStack(spacing: 14) {
            ZStack {
                e.paper.color
                if let i = gallery.picture(design) { Image(uiImage: i).resizable().scaledToFit().padding(6) }
            }
            .frame(width: 96, height: 104)
            VStack(alignment: .leading, spacing: 5) {
                Text(design.title).font(.display(19, .headline)).foregroundStyle(Theme.ink).lineLimit(2).multilineTextAlignment(.leading)
                Text(PatternBook.finished(design.spec, prefs.voice)).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.soft)
            }
            Spacer(minLength: 0)
        }
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .shadow(color: Theme.ink.opacity(0.08), radius: 6, y: 3)
        .onAppear { gallery.load(design) }
    }
}
