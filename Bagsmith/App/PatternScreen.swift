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

    private var free: Bool { shop.can(design.spec.pattern) }

    var body: some View {
        let bag = Drafter.build(design.spec), v = prefs.voice, colors = FabricArt.bookColors(design)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(design.title).font(.display(30, .largeTitle)).fixedSize(horizontal: false, vertical: true)
                        Text(loc(design.spec.pattern == .sleeve ? "sheet.fits" : "sheet.finished") + " " + PatternBook.finished(design.spec, v)).font(.subheadline).foregroundStyle(Theme.soft)
                    }
                    Spacer(minLength: 0)
                    if let i = gallery.picture(design) { Image(uiImage: i).resizable().scaledToFit().frame(width: 96, height: 96) }
                }
                Slider3(items: [(Tab.pieces, loc("sheet.pieces")), (.fabric, loc("sheet.fabric")), (.steps, loc("sheet.steps"))], value: $tab)
                Group {
                    switch tab {
                    case .pieces: Pieces(bag: bag, voice: v, colors: colors)
                    case .fabric: FabricNeeds(bag: bag, voice: v, colors: colors)
                    case .steps: Steps(bag: bag, voice: v, colors: colors, design: $design, free: free) { pay = true }
                    }
                }
                .transition(.opacity)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 18).padding(.top, 4).padding(.bottom, 24)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .background(Theme.paper)
        .safeAreaInset(edge: .bottom) {
            MainButton(title: loc("sheet.print"), icon: free ? "printer" : "lock.fill") { Haptic.tap(); if free { printing = true } else { pay = true } }
                .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 8).frame(maxWidth: 720).frame(maxWidth: .infinity)
                .background(.ultraThinMaterial)
        }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $printing) { PrintScreen(design: design) }
        .fullScreenCover(isPresented: $pay) { Paywall() }
        .onChange(of: design) { _, d in library.save(d) }
        .onAppear {
            gallery.load(design)
            #if DEBUG
            switch Demo.scene { case "plan": tab = .fabric; case "steps": tab = .steps; shop.demo(true); case "pay": pay = true; case "print": shop.demo(true); printing = true; default: break }
            #endif
        }
    }
}

/// The pieces on a cutting mat, then their sizes.
private struct Pieces: View {
    var bag: BagPattern, voice: BookVoice, colors: BookColors

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            let m = layout
            InkView(size: m.0, items: m.1).padding(10)
                .background(Theme.mat, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
                    .padding(.vertical, 13).padding(.horizontal, 16)
                    if p.id != bag.pieces.last?.id { Divider().padding(.leading, 16) }
                }
            }
            .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 8) {
                Label(loc("sheet.checked"), systemImage: "checkmark.seal.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Color(hex: 0x1B7F79))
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
        for i in 0...Int(size.x / step) { let x = Double(i) * step; out.append(.line(V2(x, 0), V2(x, size.y), Ink(0xFFFFFF, i % per == 0 ? 0.26 : 0.09), px * 0.6)) }
        for i in 0...Int(size.y / step) { let y = Double(i) * step; out.append(.line(V2(0, y), V2(size.x, y), Ink(0xFFFFFF, i % per == 0 ? 0.26 : 0.09), px * 0.6)) }
        for s in b.0 {
            let p = list[s.index], c = p.cutBox, q0 = squeeze[s.index]
            func T(_ q: V2) -> V2 { V2(s.x + pad + (q.x - c.minX) * q0, s.y + pad + q.y - c.minY) }
            let fill = (p.quantity[.outer] ?? 0) > 0 ? colors.outer : colors.lining
            out.append(.path(p.cut.map { T($0) + V2(px, px * 2) }, closed: true, fill: Ink(0x000000, 0.22), stroke: nil, width: 0, dash: []))
            out.append(.path(p.cut.map(T), closed: true, fill: fill, stroke: Ink(0xFFFFFF), width: px * 1.1, dash: []))
            if q0 < 1 {
                let x = s.x + pad + s.w * 0.8, y = s.y + pad, g = px * 3
                let gap = [V2(x + g * 2, y - px * 2), V2(x + g * 4, y - px * 2), V2(x, y + s.h + px * 2), V2(x - g * 2, y + s.h + px * 2)]
                out.append(.path(gap, closed: true, fill: Ink(0x17534F), stroke: nil, width: 0, dash: []))
                out += [.line(gap[0], gap[3], Ink(0xFFFFFF), px), .line(gap[1], gap[2], Ink(0xFFFFFF), px)]
            }
            let light = fill.r * 0.3 + fill.g * 0.59 + fill.b * 0.11 > 0.6, pen = light ? Ink(0x20243A) : Ink(0xFFFFFF)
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
                    .padding(16).background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            let rest = bag.notions.filter { $0.kind != bag.padding }
            if !rest.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text(loc("book.need")).font(.headline)
                    ForEach(rest.indices, id: \.self) { i in Text(PatternBook.notionText(rest[i], voice)).font(.body).fixedSize(horizontal: false, vertical: true) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16).background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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

    var body: some View {
        let shown = free ? bag.steps : Array(bag.steps.prefix(2)), done = bag.steps.filter { design.done.contains($0.key) }.count
        VStack(alignment: .leading, spacing: 12) {
            if free {
                HStack(spacing: 4) { ForEach(bag.steps) { s in Capsule().fill(design.done.contains(s.key) ? Color(hex: 0x1B7F79) : Theme.line).frame(height: 5) } }
                Text(loc("sheet.done", "\(done)", "\(bag.steps.count)")).font(.subheadline).foregroundStyle(Theme.soft).contentTransition(.numericText())
            }
            ForEach(Array(shown.enumerated()), id: \.element.key) { i, s in card(i, s) }
            if !free {
                VStack(spacing: 14) {
                    Text(loc("sheet.locked")).font(.body).multilineTextAlignment(.center)
                    MainButton(title: loc("sheet.unlock"), icon: "lock.open.fill", action: unlock)
                }
                .padding(18).frame(maxWidth: .infinity).background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    private func card(_ i: Int, _ s: SewStep) -> some View {
        let on = design.done.contains(s.key)
        let pic = PatternBook.picture(s, bag, colors, in: Box2(0, 0, 100, 44))
        return VStack(alignment: .leading, spacing: 12) {
            if !pic.isEmpty { InkView(size: V2(100, 45), items: pic).frame(maxHeight: 190).frame(maxWidth: .infinity) }
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: "\(i + 1). " + loc("step.\(s.key).t")).font(.display(19, .headline)).fixedSize(horizontal: false, vertical: true)
                    Text(voice.say("step.\(s.key).b", voice.args(s.args))).font(.body).foregroundStyle(Color(hex: 0x3B4154)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button {
                    Haptic.tap()
                    withAnimation(Theme.snappy) { if on { design.done.remove(s.key) } else { design.done.insert(s.key) } }
                } label: {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 28)).foregroundStyle(on ? Color(hex: 0x1B7F79) : Color(hex: 0xB4BAC4))
                        .contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 44)
                }
                .buttonStyle(Press(scale: 0.85)).accessibilityLabel(loc("ok.done")).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(16).background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .opacity(on ? 0.6 : 1)
    }
}
