import PhotosUI
import SwiftUI

final class StageBox: ObservableObject { let stage = BagStage() }

struct Studio: View {
    @State var design: Design
    @Binding var path: [Route]
    @Environment(Prefs.self) private var prefs
    @Environment(Library.self) private var library
    @StateObject private var box = StageBox()

    enum Tab: Hashable { case size, fabric, details }
    @State private var tab = Tab.size
    @State private var field = DimField.w
    @State private var open = false
    @State private var inside = false        // choosing the lining
    @State private var photo: PhotosPickerItem?
    @State private var measuring: FabricPhoto?

    private var info: PatternInfo { Catalog.info(design.spec.pattern) }
    private var look: Envelope { Envelope.of(design.spec.pattern) }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                look.paper.color.ignoresSafeArea()
                Circle().fill(look.sun.color).padding(24).offset(y: 20)
                BagView(stage: box.stage).ignoresSafeArea(edges: .top)
                    .accessibilityElement().accessibilityLabel(design.title).accessibilityAddTraits(.isImage)
                HStack(alignment: .bottom) {
                    if litres > 0.05 { Text(loc("studio.holds", litres.formatted(.number.precision(.fractionLength(litres < 10 ? 1 : 0))))).font(.subheadline.weight(.semibold)).foregroundStyle(look.text.color).contentTransition(.numericText()) }
                    Spacer()
                    Button {
                        Haptic.tap(); open.toggle(); box.stage.unfold(open)
                    } label: {
                        Label(loc(open ? "studio.fold" : "studio.unfold"), systemImage: open ? "handbag" : "square.on.square.dashed").contentTransition(.symbolEffect(.replace))
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                            .padding(.horizontal, 14).frame(height: 44).background(.white, in: Capsule())
                    }
                    .buttonStyle(Press())
                }
                .padding(.horizontal, 18).padding(.bottom, 32)
            }
            panel
        }
        .background(Color.white)
        .navigationTitle(design.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(look.text == Ink(0xFFFFFF) ? .dark : .light, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if library.has(design) { library.remove(design) } else { library.save(design); Haptic.done() }
                } label: { Image(systemName: library.has(design) ? "bookmark.fill" : "bookmark").contentTransition(.symbolEffect(.replace)).foregroundStyle(look.text.color) }
                    .accessibilityLabel(loc("ok.save"))
            }
        }
        .onAppear {
            box.stage.show(design, inch: prefs.units == .inch)
            box.stage.measure(tab == .size ? field : nil)
            #if DEBUG
            switch Demo.scene { case "fabric": tab = .fabric; case "details": tab = .details; case "open": open = true; box.stage.unfold(true); default: break }
            #endif
        }
        .onChange(of: design) { old, new in
            box.stage.show(new, quick: old.spec != new.spec && old.spec.lined == new.spec.lined, inch: prefs.units == .inch)
            if library.has(new) { library.save(new) }
        }
        .onChange(of: tab) { _, t in box.stage.measure(t == .size ? field : nil) }
        .onChange(of: field) { _, f in box.stage.measure(tab == .size ? f : nil) }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data), let p = FabricPhoto.keep(img) { measuring = p }
                photo = nil
            }
        }
        .sheet(item: $measuring) { p in
            PhotoWidth(photo: p) { mm in
                var f = FabricChoice(.plain, 0)
                f.photo = p.id; f.photoWidth = mm
                if inside { design.lining = f } else { design.outer = f }
            }
        }
    }

    private var litres: Double { Drafter.build(design.spec).litres }

    // MARK: Panel

    private var panel: some View {
        VStack(spacing: 14) {
            Slider3(items: [(Tab.size, loc("studio.size")), (.fabric, loc("studio.fabric")), (.details, loc("studio.details"))], value: $tab).padding(.horizontal, 18)
            ZStack(alignment: .top) {
                switch tab {
                case .size: sizes.transition(.opacity)
                case .fabric: fabrics.transition(.opacity)
                case .details: details.transition(.opacity)
                }
            }
            .frame(height: 226, alignment: .top)
            MainButton(title: loc("studio.pattern"), icon: "arrow.right") { Haptic.tap(); path.append(.pattern(design)) }.padding(.horizontal, 18)
        }
        .padding(.top, 14).padding(.bottom, 8)
        .background { UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous).fill(.white).ignoresSafeArea(edges: .bottom) }
        .padding(.top, -24)
    }

    private var dim: DimDef { info.dims.first { $0.field == field } ?? info.dims[0] }

    private var sizes: some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(info.dims, id: \.field) { d in
                    let on = d.field == field
                    Button { Haptic.tick(); withAnimation(Theme.snappy) { field = d.field } } label: {
                        VStack(spacing: 1) {
                            Text(loc("dim." + d.kind.rawValue)).font(.caption.weight(.semibold)).foregroundStyle(on ? Theme.ink : Theme.soft)
                            Text(prefs.units.text(design.spec[d.field], comma: prefs.comma, unit: prefs.units == .inch)).font(.display(26)).monospacedDigit()
                                .foregroundStyle(on ? Theme.ink : Color(hex: 0xA3A9B4)).contentTransition(.numericText(value: design.spec[d.field]))
                        }
                        .lineLimit(1).minimumScaleFactor(0.55)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 12)
            TapePicker(value: Binding(get: { design.spec[dim.field] }, set: { set($0) }), range: Limits.range(dim, design.spec), units: prefs.units, label: loc("dim." + dim.kind.rawValue),
                       moving: { raw in var d = design; d.spec[dim.field] = raw; d.spec = Limits.valid(d.spec); box.stage.show(d, quick: true, inch: prefs.units == .inch) },
                       ended: { box.stage.show(design, inch: prefs.units == .inch) })
                .id(dim.field)
                .frame(height: TapeView.height)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(info.presets) { p in
                        let on = matches(p)
                        Button { Haptic.tick(); apply(p) } label: {
                            Text(loc("preset." + p.key)).font(.subheadline.weight(.semibold)).foregroundStyle(on ? .white : Theme.ink)
                                .padding(.horizontal, 15).frame(height: 40).background(on ? Theme.ink : Theme.paper, in: Capsule())
                        }
                        .buttonStyle(Press())
                    }
                }
                .padding(.horizontal, 18)
            }
        }
    }

    private func set(_ v: Double) {
        var s = design.spec
        s[dim.field] = v
        s = Limits.valid(s)
        withAnimation(Theme.snappy) { design.spec = s }
    }
    private func matches(_ p: Preset) -> Bool {
        let s = design.spec
        return abs(s.w - p.w) < 1 && abs(s.h - p.h) < 1 && abs(s.d - p.d) < 1 && (p.extra.map { abs(s.extra - $0) < 1 } ?? true)
    }
    private func apply(_ p: Preset) {
        var s = design.spec
        s.w = p.w; s.h = p.h; s.d = p.d
        if let e = p.extra { s.extra = e }
        withAnimation(Theme.spring) { design.spec = Limits.valid(s) }
    }

    private var current: FabricChoice { inside && design.spec.lined ? design.lining : design.outer }
    private func choose(_ f: FabricChoice) {
        Haptic.tick()
        withAnimation(Theme.snappy) { if inside && design.spec.lined { design.lining = f } else { design.outer = f } }
    }

    private var fabrics: some View {
        VStack(spacing: 16) {
            if design.spec.lined { Slider3(items: [(false, loc("cloth.outer")), (true, loc("studio.lining"))], value: $inside).padding(.horizontal, 18) }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    PhotosPicker(selection: $photo, matching: .images) {
                        ZStack {
                            if current.photo != nil { Swatch(fabric: current, size: 76, on: true) } else {
                                Pinked().stroke(Theme.ink, style: StrokeStyle(lineWidth: 1.4, dash: [4, 3])).frame(width: 66, height: 66)
                                VStack(spacing: 3) { Image(systemName: "camera"); Text(loc("studio.photo")).font(.caption2.weight(.semibold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7) }.foregroundStyle(Theme.ink).frame(width: 50)
                            }
                        }
                        .frame(width: 76, height: 92)
                    }
                    ForEach(Weave.allCases, id: \.self) { w in
                        let f = FabricChoice(w, current.tint), on = current.photo == nil && current.weave == w
                        Button { choose(f) } label: { Swatch(fabric: f, size: 76, on: on).frame(height: 92) }
                            .buttonStyle(Press())
                            .accessibilityLabel(loc("studio.fabric") + " \(w.hashOrder + 1)").accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 18)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Tints.all.indices, id: \.self) { i in
                        let t = Tints.all[i], on = current.photo == nil && current.tint == i
                        Button { choose(FabricChoice(current.weave, i)) } label: {
                            ZStack {
                                Circle().fill(t.base.color)
                                Circle().trim(from: 0, to: 0.5).fill(t.print.color).rotationEffect(.degrees(-45))
                                Circle().strokeBorder(Theme.ink.opacity(0.12), lineWidth: 1)
                            }
                            .frame(width: 34, height: 34)
                            .padding(4).overlay { Circle().strokeBorder(Theme.ink, lineWidth: on ? 2 : 0) }
                            .frame(width: 44, height: 44)
                        }
                        .buttonStyle(Press(scale: 0.9))
                        .accessibilityLabel("\(i + 1)").accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 14)
            }
        }
    }

    private var seams: [(Double, String)] {
        prefs.units == .cm ? [(7, "7 mm"), (10, "1 cm"), (15, prefs.comma ? "1,5 cm" : "1.5 cm")] : [(6.35, "1/4″"), (9.525, "3/8″"), (12.7, "1/2″")]
    }

    private var details: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text(loc("studio.seam")).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Slider3(items: seams, value: Binding(get: { seams.map(\.0).min { abs($0 - design.spec.seam) < abs($1 - design.spec.seam) } ?? 10 }, set: { design.spec.seam = $0 }))
            }
            if info.canUnline { Toggle(loc("studio.lined"), isOn: $design.spec.lined.animation(Theme.spring)) }
            if info.canPocket && design.spec.lined { Toggle(loc("studio.pocket"), isOn: $design.spec.pocket.animation(Theme.spring)) }
            if info.canWebbing { Toggle(loc("studio.webbing"), isOn: $design.spec.webbing.animation(Theme.spring)) }
        }
        .font(.body.weight(.medium)).foregroundStyle(Theme.ink)
        .tint(Color(hex: 0x1B7F79))
        .padding(.horizontal, 20)
    }
}

/// A photo of the user's own fabric, squared and stored in the app.
struct FabricPhoto: Identifiable {
    let id: String
    let image: UIImage

    static func keep(_ img: UIImage) -> FabricPhoto? {
        let side = min(img.size.width, img.size.height), px: CGFloat = 1024
        guard side > 0 else { return nil }
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        let out = UIGraphicsImageRenderer(size: CGSize(width: px, height: px), format: f).image { _ in
            let k = px / side
            img.draw(in: CGRect(x: (px - img.size.width * k) / 2, y: (px - img.size.height * k) / 2, width: img.size.width * k, height: img.size.height * k))
        }
        let name = UUID().uuidString + ".jpg"
        guard let d = out.jpegData(compressionQuality: 0.88), (try? d.write(to: FabricArt.folder.appendingPathComponent(name))) != nil else { return nil }
        return FabricPhoto(id: name, image: out)
    }
}

struct PhotoWidth: View {
    var photo: FabricPhoto
    var use: (Double) -> Void
    @Environment(Prefs.self) private var prefs
    @Environment(\.dismiss) private var dismiss
    @State private var width = 300.0
    var body: some View {
        VStack(spacing: 18) {
            Image(uiImage: photo.image).resizable().scaledToFit().frame(maxHeight: 240).clipShape(Pinked()).padding(.top, 28)
            Text(loc("photo.title")).font(.display(23)).multilineTextAlignment(.center)
            Text(loc("photo.body")).font(.subheadline).foregroundStyle(Theme.soft).multilineTextAlignment(.center)
            Text(prefs.len(width)).font(.display(34)).contentTransition(.numericText(value: width))
            TapePicker(value: $width.animation(Theme.snappy), range: 50...1000, units: prefs.units, label: loc("dim.width")).padding(.horizontal, -24)
            Spacer(minLength: 0)
            MainButton(title: loc("photo.use")) { use(width); dismiss() }
        }
        .foregroundStyle(Theme.ink).padding(24)
        .background(.white)
        .onAppear { width = prefs.units.snap(300) }
    }
}
