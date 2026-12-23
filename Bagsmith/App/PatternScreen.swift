import SwiftUI

struct PatternScreen: View {
    @State var design: Design
    @Environment(Prefs.self) private var prefs
    @Environment(Shop.self) private var shop
    @Environment(Library.self) private var library
    @Environment(Gallery.self) private var gallery

    enum Tab: Hashable { case pieces, fabric, steps }
    @State private var tab = Tab.pieces
    @State private var pay = false
    @State private var printing = false
    @State private var flow = PageFlow()
    @State private var ready = false         // the second page
    @State private var reached = false       // the steps

    private var free: Bool { shop.can(design.spec.pattern) }
    private var onward: String? {
        switch tab { case .pieces: return "next.needs"; case .fabric: return "next.sewing"; case .steps: return nil }
    }

    var body: some View {
        let bag = Drafter.build(design.spec), v = prefs.voice, colors = FabricArt.bookColors(design)
        GeometryReader { all in
            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    Tabs(items: [(Tab.pieces, loc("sheet.pieces")), (.fabric, loc("sheet.fabric")), (.steps, loc("sheet.steps"))], value: $tab, flow: flow)
                        .padding(.bottom, 4)
                    Pager(items: [Tab.pieces, .fabric, .steps], value: $tab, flow: flow) { t in
                        sheet(all.safeAreaInsets.bottom) {
                            switch t {
                            case .pieces: Pieces(bag: bag, voice: v, colors: colors)
                            case .fabric: if ready { FabricNeeds(bag: bag, voice: v, colors: colors) }
                            case .steps: if reached { Steps(bag: bag, voice: v, colors: colors, design: $design, free: free) { pay = true } }
                            }
                        }
                    }
                }
                .ignoresSafeArea(.container, edges: .bottom)
                NextBar(design: design, next: onward.map { loc($0) }, printing: $printing, pay: $pay) {
                    withAnimation(Theme.spring) { tab = tab == .pieces ? .fabric : .steps }
                }
                .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 8).frame(maxWidth: 720).frame(maxWidth: .infinity)
                .foot()
            }
        }
        .background(Theme.page)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 10) {
                    if let i = gallery.picture(design) { Image(uiImage: i).resizable().scaledToFit().frame(width: 44, height: 44).accessibilityHidden(true) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(design.title).font(.headline)
                        Text(loc(design.spec.pattern == .sleeve ? "sheet.fits" : "sheet.finished") + " " + PatternBook.finished(design.spec, v)).font(.caption).foregroundStyle(Theme.soft).minimumScaleFactor(0.75)
                    }
                    .lineLimit(1)
                }
                .foregroundStyle(Theme.ink)
                .accessibilityElement(children: .combine)
            }
        }
        // the next page is built while nothing moves, so it is there before anybody can pull it in
        .onChange(of: tab) { _, t in ready = true; if t == .steps { reached = true } }
        .task(id: tab) {
            try? await Task.sleep(for: .milliseconds(500))
            if Task.isCancelled { return }
            if tab == .pieces { ready = true } else { reached = true }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: design) { _, d in library.save(d) }
        .onAppear {
            gallery.load(design)
            #if DEBUG
            switch Demo.scene { case "plan": tab = .fabric; case "steps", "film": tab = .steps; shop.demo(true); case "pay": pay = true; case "print": shop.demo(true); printing = true; default: break }
            #endif
        }
    }

    /// One page, scrolling on its own under the button.
    private func sheet(_ foot: CGFloat, @ViewBuilder _ content: () -> some View) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20, content: content)
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 24)
                .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .contentMargins(.bottom, 74 + foot, for: .automatic)
    }
}

/// The pieces on a cutting mat, then their sizes.
private struct Pieces: View {
    var bag: BagPattern, voice: BookVoice, colors: BookColors

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            let m = layout
            InkView(size: m.0, items: m.1).padding(12)
                .background(Theme.tile, in: .card)
            VStack(spacing: 0) {
                ForEach(bag.pieces, id: \.id) { p in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(PatternBook.title(p, voice)).font(.headline)
                            Text(PatternBook.cutLines(p, voice).joined(separator: ", ")).font(.subheadline).foregroundStyle(Theme.soft)
                            if p.corner > 0 { Text(voice.say("book.corner", [voice.len(p.corner)])).font(.footnote).foregroundStyle(Theme.soft) }
                        }
                        Spacer(minLength: 12)
                        Text(PatternBook.sizeText(p, voice)).font(.body.weight(.semibold).monospacedDigit()).multilineTextAlignment(.trailing)
                    }
                    .padding(.vertical, 14).padding(.horizontal, 4)
                    if p.id != bag.pieces.last?.id { Rectangle().fill(Theme.line).frame(height: 1).padding(.horizontal, 4) }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Label(loc("sheet.checked"), systemImage: "checkmark.seal.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.thread)
                Text(PatternBook.seamText(bag, voice)).font(.subheadline).foregroundStyle(Theme.soft)
            }
            .padding(.horizontal, 4)
        }
    }

    /// Each piece once, on a mat with a real grid.
    private var layout: (V2, [InkItem]) {
        let list = bag.pieces.sorted { !$0.ruler && $1.ruler }
        // long strips are drawn shortened, with a break line, so the shaped pieces stay large
        let shaped = max(list.filter { !$0.ruler }.map(\.cutBox.w).max() ?? 200, 100), limit = shaped * 1.6
        let squeeze = list.map { $0.ruler ? min(1, limit / $0.cutBox.w) : 1 }
        let sizes = zip(list, squeeze).map { (w: $0.cutBox.w * $1, h: $0.cutBox.h, canTurn: false) }
        let widest = max(sizes.map(\.w).max() ?? 100, 100), pad = 20.0
        var best: ([Nesting.Slot], Double, Double)?
        for f in [1.0, 1.25, 1.6, 2.1, 2.6, 3.4] {
            let w = widest * f + 1
            guard let r = Nesting.pack(sizes, width: w, gap: 22) else { continue }
            let used = r.slots.map { $0.x + $0.w }.max() ?? w
            if best == nil || max(used, r.height * 1.05) < max(best!.2, best!.1 * 1.05) { best = (r.slots, r.height, used) }
        }
        guard let b = best else { return (V2(100, 100), []) }
        let size = V2(b.2 + 2 * pad, b.1 + 2 * pad), px = max(size.x, size.y) / 340
        var out: [InkItem] = []
        let step = voice.units == .cm ? 10.0 : 25.4, per = voice.units == .cm ? 5 : 4
        for i in 0...Int(size.x / step) { let x = Double(i) * step; out.append(.line(V2(x, 0), V2(x, size.y), Ink(0x8C7F6C, i % per == 0 ? 0.30 : 0.12), px * 0.6)) }
        for i in 0...Int(size.y / step) { let y = Double(i) * step; out.append(.line(V2(0, y), V2(size.x, y), Ink(0x8C7F6C, i % per == 0 ? 0.30 : 0.12), px * 0.6)) }
        for s in b.0 {
            let p = list[s.index], c = p.cutBox, q0 = squeeze[s.index]
            func T(_ q: V2) -> V2 { V2(s.x + pad + (q.x - c.minX) * q0, s.y + pad + q.y - c.minY) }
            let fill = (p.quantity[.outer] ?? 0) > 0 ? colors.outer : colors.lining
            out.append(.path(p.cut.map { T($0) + V2(px, px * 2) }, closed: true, fill: Ink(0x3A2F22, 0.20), stroke: nil, width: 0, dash: []))
            out.append(.path(p.cut.map(T), closed: true, fill: fill, stroke: Ink(0xFFFFFF), width: px * 1.1, dash: []))
            if q0 < 1 {
                let x = s.x + pad + s.w * 0.8, y = s.y + pad, g = px * 3
                let gap = [V2(x + g * 2, y - px * 2), V2(x + g * 4, y - px * 2), V2(x, y + s.h + px * 2), V2(x - g * 2, y + s.h + px * 2)]
                out.append(.path(gap, closed: true, fill: Ink(0xF4F1EC), stroke: nil, width: 0, dash: []))
                out += [.line(gap[0], gap[3], Ink(0xFFFFFF), px), .line(gap[1], gap[2], Ink(0xFFFFFF), px)]
            }
            let light = fill.r * 0.3 + fill.g * 0.59 + fill.b * 0.11 > 0.6, pen = light ? Ink(0x1E1C1A) : Ink(0xFFFFFF)
            var soft = pen; soft.a = 0.55
            out.append(.path(p.stitch.map(T), closed: true, fill: nil, stroke: soft, width: px * 0.8, dash: [px * 4, px * 3]))
            for m in p.marks where m.kind == .fold { out.append(.line(T(m.a), T(m.b), soft, px * 0.6, dash: [px * 7, px * 2, px * 1.5, px * 2])) }
            for m in p.marks where m.kind == .cross { let q = T(m.a), r = px * 4; out += [.line(q + V2(-r, 0), q + V2(r, 0), pen, px), .line(q + V2(0, -r), q + V2(0, r), pen, px)] }
            let box = Box2(p.cut.map(T)), mid = V2((box.minX + box.maxX) / 2, (box.minY + box.maxY) / 2), t = PatternBook.title(p, voice)
            let along = max(box.w, box.h), thin = min(box.w, box.h)
            let fs = min(px * 14, along / (Double(t.count) * 0.62 + 1), thin * 0.42)
            if fs > px * 5 {
                let up = box.h > box.w * 2.2
                // keep the name off a closure mark in the middle of the piece
                let hit = !up && p.marks.contains { $0.kind == .cross && abs(T($0.a).y - mid.y) < fs && abs(T($0.a).x - mid.x) < fs * 4 }
                out.append(.label(t, up ? V2(mid.x + fs * 0.65, mid.y) : V2(mid.x, mid.y - fs * (hit ? 2 : 0.65)), fs, bold: true, pen, .center, angle: up ? 90 : 0))
            }
        }
        return (size, out)
    }
}

private struct FabricNeeds: View {
    var bag: BagPattern, voice: BookVoice, colors: BookColors
    @Environment(Prefs.self) private var prefs

    var body: some View {
        let width = prefs.nearestWidth
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text(loc("sheet.width")).font(.subheadline.weight(.semibold))
                Slider3(items: prefs.widths.map { ($0, prefs.widthText($0)) }, value: Binding(get: { width }, set: { prefs.width = $0 }))
                Text(loc("sheet.buy.about")).font(.subheadline).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
            }
            ForEach(Cloth.allCases, id: \.self) { c in
                if let p = bag.fabricPlan(c, width: width) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(PatternBook.clothName(c, bag, voice)).font(.headline)
                                Text(loc("cloth.\(c.rawValue).about")).font(.footnote).foregroundStyle(Theme.soft)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(loc("sheet.buy")).font(.footnote).foregroundStyle(Theme.soft)
                                Text(voice.units.fabric(p.length, comma: voice.comma)).font(.display(22)).contentTransition(.numericText())
                            }
                            .fixedSize()
                        }
                        .accessibilityElement(children: .combine)
                        if !p.slots.isEmpty { InkView(size: V2(p.width, p.length), items: plan(p)) }
                    }
                    .padding(18).background(Theme.tile, in: .card)
                }
            }
            let rest = bag.notions.filter { $0.kind != bag.padding }
            if !rest.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text(loc("book.need")).font(.headline)
                    ForEach(rest.indices, id: \.self) { i in Text(PatternBook.notionText(rest[i], voice)).font(.body).fixedSize(horizontal: false, vertical: true) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18).background(Theme.tile, in: .card)
            }
            Text(loc("book.wash")).font(.subheadline).foregroundStyle(Theme.soft).padding(.horizontal, 4)
        }
    }

    private func plan(_ p: FabricPlan) -> [InkItem] {
        // drawn at full size, so lines are thickened to match
        PatternBook.drawPlan(p, colors, in: Box2(0, 0, p.width, p.length)).items.map { i in
            if case let .path(q, c, f, s, _, d) = i { return .path(q, closed: c, fill: f, stroke: s, width: p.width / 320, dash: d) }
            return i
        }
    }
}

private struct Steps: View {
    var bag: BagPattern, voice: BookVoice, colors: BookColors
    @Binding var design: Design
    var free: Bool
    var unlock: () -> Void
    @Environment(Gallery.self) private var gallery
    @State private var watching: Watch?
    @State private var after = false
    @Namespace private var zoom
    private struct Watch: Identifiable { let id: Int }

    var body: some View {
        let shown = free ? bag.steps : Array(bag.steps.prefix(2)), done = bag.steps.filter { design.done.contains($0.key) }.count
        VStack(alignment: .leading, spacing: 34) {
            if free {
                // the seam grows with every finished step
                VStack(alignment: .leading, spacing: 10) {
                    GeometryReader { g in
                        let n = CGFloat(max(1, bag.steps.count)), pitch: CGFloat = 12, per = max(1, ((g.size.width + pitch * 0.38) / pitch).rounded(.down))
                        ZStack {
                            Stitches(pitch: pitch).fill(Theme.line)
                            Stitches(sewn: (CGFloat(done) / n * per).rounded() / per, pitch: pitch).fill(Theme.thread).animation(Theme.spring, value: done)
                        }
                    }
                    .frame(height: 6)
                    Text(loc("sheet.done", "\(done)", "\(bag.steps.count)")).font(.subheadline).foregroundStyle(Theme.soft).contentTransition(.numericText())
                }
            }
            ForEach(Array(shown.enumerated()), id: \.element.key) { i, s in card(i, s) }
            if !free {
                VStack(spacing: 16) {
                    Text(loc("sheet.locked")).font(.body).multilineTextAlignment(.center)
                    MainButton(title: loc("sheet.unlock"), icon: "lock.open.fill", action: unlock)
                }
                .padding(20).frame(maxWidth: .infinity).background(Theme.tile, in: .card)
            }
        }
        .fullScreenCover(item: $watching, onDismiss: { if after { after = false; unlock() } }) { w in
            FilmPlayer(bag: bag, voice: voice, open: free ? bag.steps.count : 2, at: w.id, design: $design) { after = true; watching = nil }
                .zoomed(from: "film-\(w.id)", in: zoom)
        }
        .onAppear {
            #if DEBUG
            if Demo.scene == "film" { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { watching = Watch(id: min(max(UserDefaults.standard.integer(forKey: "film"), 0), bag.steps.count - 1)) } }
            #endif
        }
    }

    private func card(_ i: Int, _ s: SewStep) -> some View {
        let on = design.done.contains(s.key), title = loc("step.\(s.key).t"), tip = Tip.text(s.key)
        return VStack(alignment: .leading, spacing: 0) {
            Button { Haptic.tap(); watching = Watch(id: i) } label: {
                Theme.tile.aspectRatio(1.38, contentMode: .fit)
                    .overlay { if let p = gallery.poster(design, s.key) { Image(uiImage: p).resizable().scaledToFill().transition(.opacity) } }
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "play.fill").font(.system(size: 19)).foregroundStyle(Theme.ink).offset(x: 1.5)
                            .frame(width: 54, height: 54).background(.white, in: Circle()).padding(14)
                    }
                    .clipShape(.card)
            }
            .buttonStyle(Press(scale: 0.985))
            .zoomSource("film-\(i)", in: zoom)
            .accessibilityLabel(loc("film.play") + ", " + title)
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(verbatim: "\(i + 1)  " + title).font(.display(22, .headline)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    Text(voice.say("step.\(s.key).b", voice.args(s.args))).font(.body).foregroundStyle(Theme.ink.opacity(0.82)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button {
                    Haptic.tap()
                    withAnimation(Theme.snappy) { if on { design.done.remove(s.key) } else { design.done.insert(s.key) } }
                } label: { DoneMark(on: on) }
                .buttonStyle(Press(scale: 0.85)).accessibilityLabel(loc("ok.done")).accessibilityAddTraits(on ? .isSelected : [])
            }
            .padding(.top, 14).padding(.horizontal, 4)
            if let tip { Tip(text: tip).padding(.top, 14).padding(.horizontal, 4) }
        }
        .opacity(on ? 0.55 : 1)
        .onAppear { gallery.loadPoster(design, s, bag) }
    }
}

struct DoneMark: View {
    var on: Bool
    var body: some View {
        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 27, weight: .light)).foregroundStyle(on ? Theme.thread : Theme.faint)
            .contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 44)
    }
}

/// Advice from people who got stuck at this very step, held by a row of stitches.
struct Tip: View {
    var text: String
    static func text(_ step: String) -> String? { let k = "tip." + step, t = loc(k); return t == k ? nil : t }
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(loc("tip.label")).font(.footnote.weight(.semibold)).foregroundStyle(Theme.thread)
            Text(text).font(.subheadline).foregroundStyle(Theme.soft).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 16)
        .overlay(alignment: .leading) { SideStitches().fill(Theme.thread).frame(width: 4) }
        .accessibilityElement(children: .combine)
    }
}

/// Stitches running down the side of a text.
private struct SideStitches: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let pitch: CGFloat = 9, long: CGFloat = 5.4, lean: CGFloat = long * tan(Emblem.lean) / 2, n = max(1, Int((r.height + pitch - long) / pitch)), start: CGFloat = r.midY - (CGFloat(n - 1) * pitch + long) / 2
        for i in 0..<n {
            let y: CGFloat = start + CGFloat(i) * pitch
            p.move(to: CGPoint(x: r.midX + lean, y: y)); p.addLine(to: CGPoint(x: r.midX - lean, y: y + long))
        }
        return p.strokedPath(StrokeStyle(lineWidth: 1.5, lineCap: .round))
    }
}
