import StoreKit
import SwiftUI

/// The offer. Once it is bought, the doors open (Doors.swift).
struct Paywall: View {
    /// Shown once at the first start, with the free way on spelled out.
    var first = false
    /// What the person was working on; it waits behind the doors.
    var design: Design = .fresh(.crossbody)
    @StateObject private var box = StageBox()
    @Environment(Shop.self) private var shop
    @Environment(Gallery.self) private var gallery
    @Environment(\.dismiss) private var dismiss
    @State private var own = false
    @State private var gone = false
    @State private var leather: [UIImage] = []
    private let fan: [Design] = [PatternID.barrel, .crossbody, .boxy].map { Design.fresh($0) }

    var body: some View {
        offer
            .accessibilityHidden(own)
            .overlay {
                if own { GeometryReader { g in Doors(leather: leather, stage: box.stage, safe: g.safeAreaInsets, leave: leave).ignoresSafeArea() } }
            }
            // the way back: the window comes closer and gives way to the app, where everything is open now
            .scaleEffect(gone ? 1.06 : 1).opacity(gone ? 0 : 1)
            .presentationBackground(.clear)
            .onAppear {
                for (i, d) in fan.enumerated() { gallery.load(d, large: i == 1) }
                #if DEBUG
                if Demo.scene == "doors" { box.stage.display(design); own = true }
                #endif
            }
            .task { await shop.load() }
            .task {
                guard let l = await UIImage(named: "DoorLeft")?.byPreparingForDisplay(), let r = await UIImage(named: "DoorRight")?.byPreparingForDisplay() else { return }
                leather = [l, r]
            }
            // sewn while the App Store is still asking
            .onChange(of: shop.busy) { _, on in if on && !own { box.stage.display(design) } }
            .onChange(of: shop.unlocked) { _, on in if on { box.stage.display(design); own = true } }
    }

    private func leave() {
        if gone { return }
        Haptic.tap()
        withAnimation(.timingCurve(0.45, 0, 0.15, 1, duration: 0.7)) { gone = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.72) {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { dismiss() }
        }
    }

    /// Buying, closing and restoring are always in sight. A small phone gets a smaller picture, and with very large text the list scrolls.
    private var offer: some View {
        GeometryReader { room in
            let tight: Bool = room.size.height < 700
            VStack(spacing: 0) {
                picture.frame(minHeight: tight ? 96 : 200, maxHeight: .infinity)
                ViewThatFits(in: .vertical) {
                    points(tight)
                    ScrollView { points(tight) }.scrollBounceBehavior(.basedOnSize)
                }
                .layoutPriority(1)
                actions(tight).layoutPriority(2)
            }
            .frame(width: room.size.width, height: room.size.height)
        }
        .foregroundStyle(Theme.ink)
        .background(.white)
    }

    private var picture: some View {
        ZStack(alignment: .topLeading) {
            Theme.tile.ignoresSafeArea()
            GeometryReader { g in
                // the whole collection's best three, stepping forward one after the other
                ForEach(fan.indices, id: \.self) { i in
                    let main = i == 1, side: CGFloat = min(g.size.width * 0.74, g.size.height * (main ? 0.98 : 0.74)), k = CGFloat(i - 1)
                    if let p = gallery.picture(fan[i], large: main) {
                        Image(uiImage: p).resizable().scaledToFit().frame(width: side, height: side)
                            .modifier(StepsForward(wait: main ? 0.1 : 0.24))
                            .position(x: g.size.width / 2 + k * g.size.width * 0.31, y: g.size.height * (main ? 0.53 : 0.46))
                            .zIndex(main ? 1 : 0)
                    }
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
            Button { dismiss() } label: { RoundIcon(name: "xmark") }.padding(.leading, 18).padding(.top, 6)
                .accessibilityLabel(loc("ok.close")).accessibilityIdentifier("offer.close")
        }
    }

    private func points(_ tight: Bool) -> some View {
        VStack(alignment: .leading, spacing: tight ? 11 : 16) {
            Text(loc("pay.title")).font(.display(tight ? 27 : 32, .largeTitle)).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: tight ? 7 : 11) {
                ForEach(1..<5) { i in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "checkmark").font(.footnote.weight(.semibold)).foregroundStyle(Theme.thread)
                        Text(loc("pay.\(i)", "\(Catalog.all.count)")).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(.horizontal, 24).padding(.top, tight ? 16 : 24)
        .frame(maxWidth: 620, alignment: .leading).frame(maxWidth: .infinity)
    }

    @ViewBuilder private var fine: some View {
        Button(loc("pay.restore")) { Task { await shop.restore() } }.accessibilityIdentifier("offer.restore")
        Link(loc("set.terms"), destination: Links.terms)
        Link(loc("set.privacy"), destination: Links.privacy)
    }

    private func actions(_ tight: Bool) -> some View {
        VStack(spacing: tight ? 9 : 16) {
            if let n = shop.note { Text(n).font(.subheadline.weight(.medium)).foregroundStyle(Theme.thread).frame(maxWidth: .infinity, alignment: .leading).transition(.opacity) }
            MainButton(title: shop.product.map { loc("pay.buy", $0.displayPrice) } ?? loc("sheet.unlock"), busy: shop.busy) { Task { await shop.buy() } }
                .padding(.top, 2).accessibilityIdentifier("offer.buy")
            Text(loc("pay.once")).font(.subheadline.weight(.semibold))
            if first { Button(loc("pay.skip")) { dismiss() }.font(.headline).multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("offer.skip") }
            // all three in one size: beside each other, a little closer, or below each other
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 18) { fine }.font(.footnote).fixedSize()
                HStack(spacing: 13) { fine }.font(.caption2).fixedSize()
                VStack(spacing: 10) { fine }.font(.footnote)
            }
            .foregroundStyle(Theme.soft).lineLimit(1).frame(maxWidth: .infinity, minHeight: 30)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 24).padding(.top, tight ? 11 : 16).padding(.bottom, 6)
        .frame(maxWidth: 620).frame(maxWidth: .infinity)
    }
}

/// Comes up and into sight as soon as it is there, also when its picture was still being made.
private struct StepsForward: ViewModifier {
    var wait: Double
    @State private var up = false
    func body(content: Content) -> some View {
        content.offset(y: up ? 0 : 46).opacity(up ? 1 : 0)
            .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.86).delay(wait)) { up = true } }
    }
}

enum Links {
    static let privacy = URL(string: "https://cudlabs.com/bagsmith/privacy")!
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let mail = URL(string: "mailto:support@cudlabs.com?subject=Bagsmith")!
}

struct Welcome: View {
    var finish: (Bool) -> Void
    @StateObject private var box = StageBox()
    @Environment(Curtain.self) private var curtain
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Theme.tile.ignoresSafeArea()
                BagView(stage: box.stage).ignoresSafeArea(edges: .top).rises(0).accessibilityHidden(true)
                VStack { Wordmark(size: 21).padding(.top, 14); Spacer() }
            }
            VStack(alignment: .leading, spacing: 12) {
                Text(loc("hi.title")).font(.display(38, .largeTitle)).fixedSize(horizontal: false, vertical: true).rises(1)
                Text(loc("hi.body")).font(.title3).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true).rises(2)
                MainButton(title: loc("hi.start"), icon: "arrow.right") { Haptic.tap(); finish(true) }.padding(.top, 10).rises(3)
                Button(loc("hi.browse")) { finish(false) }.font(.headline).frame(maxWidth: .infinity, minHeight: 44).rises(4)
            }
            .padding(.horizontal, 24).padding(.top, 26).padding(.bottom, 4)
            .frame(maxWidth: 620).frame(maxWidth: .infinity)
            .background(.white)
        }
        .foregroundStyle(Theme.ink).background(.white)
        .task(id: curtain.up) {
            guard curtain.up else { return }
            // the bag tries on a few sizes, measured each time
            var d = Design.fresh(.tote)
            box.stage.air = 1.24; box.stage.drop = 0.11
            box.stage.show(d); box.stage.measure(.w)
            let sizes: [(Double, Double, Double, DimField)] = [(480, 380, 120, .w), (480, 300, 120, .h), (300, 300, 170, .d), (360, 380, 120, .h)]
            var i = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.9))
                if Task.isCancelled { return }
                let s = sizes[i % sizes.count], from = d.spec
                box.stage.measure(s.3)
                for k in 1...26 {
                    let t = Double(k) / 26, e = t * t * (3 - 2 * t)
                    d.spec.w = from.w + (s.0 - from.w) * e; d.spec.h = from.h + (s.1 - from.h) * e; d.spec.d = from.d + (s.2 - from.d) * e
                    box.stage.show(d, quick: true)
                    try? await Task.sleep(for: .milliseconds(28))
                    if Task.isCancelled { return }
                }
                i += 1
            }
        }
    }
}

struct SettingsView: View {
    @Environment(Prefs.self) private var prefs
    @Environment(Shop.self) private var shop
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var review
    @State private var pay = false
    var body: some View {
        @Bindable var prefs = prefs
        NavigationStack {
            Form {
                Section {
                    Picker(loc("set.units"), selection: $prefs.units) { Text(loc("set.cm")).tag(Units.cm); Text(loc("set.inch")).tag(Units.inch) }
                    Picker(loc("print.paper"), selection: $prefs.paper) { ForEach(Paper.allCases) { Text(loc("paper." + $0.rawValue)).tag($0) } }
                    Picker(loc("sheet.width"), selection: Binding(get: { prefs.nearestWidth }, set: { prefs.width = $0 })) { ForEach(prefs.widths, id: \.self) { Text(prefs.widthText($0)).tag($0) } }
                }
                Section(loc("set.full")) {
                    if shop.unlocked { Label(loc("set.unlocked"), systemImage: "checkmark.seal.fill") } else {
                        Button(loc("sheet.unlock")) { pay = true }
                        Button(loc("pay.restore")) { Task { await shop.restore() } }.disabled(shop.busy)
                        if let n = shop.note { Text(n).font(.footnote).foregroundStyle(Theme.soft) }
                    }
                }
                Section {
                    Link(loc("set.help"), destination: Links.mail)
                    Button(loc("set.rate")) { review() }
                    Link(loc("set.privacy"), destination: Links.privacy)
                    Link(loc("set.terms"), destination: Links.terms)
                } footer: { Text(loc("set.private")) }
            }
            .scrollContentBackground(.hidden).background(Theme.tile)
            .navigationTitle(loc("set.title")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(loc("ok.done")) { dismiss() } } }
            .fullScreenCover(isPresented: $pay) { Paywall() }
        }
    }
}
