import AVFoundation
import PhotosUI
import SwiftUI

final class StageBox: ObservableObject {
    let stage = BagStage()
    /// The measuring tape is on the move.
    var sliding = false
}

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
    @State private var peek = false          // looking into the bag
    @State private var choosing = false
    @State private var shooting = false
    @State private var denied = false
    @State private var shot: UIImage?
    @State private var full = false          // the bag alone, on the whole screen
    @State private var room: CGFloat = 0     // height above the panel
    @State private var flow = PageFlow()
    @State private var printing = false
    @State private var pay = false

    private var info: PatternInfo { Catalog.info(design.spec.pattern) }

    var body: some View {
        GeometryReader { all in layout(all.size.height + all.safeAreaInsets.top + all.safeAreaInsets.bottom, all.safeAreaInsets.bottom) }
        .background(Theme.tile)
        .statusBarHidden(full)
        .persistentSystemOverlays(full ? .hidden : .automatic)
        .toolbar(full ? .hidden : .visible, for: .navigationBar)
        .navigationTitle(design.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 1) {
                    Text(design.title).font(.headline)
                    if litres > 0.05 { Text(loc("studio.holds", litres.formatted(.number.precision(.fractionLength(litres < 10 ? 1 : 0))))).font(.caption).foregroundStyle(Theme.soft).contentTransition(.numericText()) }
                }
                .accessibilityElement(children: .combine)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if library.has(design) { library.remove(design) } else { library.save(design); Haptic.done() }
                } label: { Image(systemName: library.has(design) ? "bookmark.fill" : "bookmark").contentTransition(.symbolEffect(.replace)) }
                    .accessibilityLabel(loc("ok.save"))
            }
        }
        .onAppear {
            box.stage.show(design, inch: prefs.units == .inch)
            box.stage.measure(tab == .size ? field : nil)
            #if DEBUG
            switch Demo.scene { case "fabric": tab = .fabric; case "details": tab = .details; case "open": open = true; box.stage.unfold(true)
            case "close": DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                // every number counts from zero: an argument that starts with a minus would be read as a name
                fill(true)
                func n(_ k: String) -> Float { UserDefaults.standard.float(forKey: k) }
                box.stage.near(SIMD3(n("x") - 1, n("y") - 1, n("z") - 1), n("zoom"), yaw: n("yaw"), pitch: n("pitch"))
            }
            case "full": DispatchQueue.main.asyncAfter(deadline: .now() + 1) { fill(true) }
            case "fingers": DispatchQueue.main.asyncAfter(deadline: .now() + 5) { if let v = box.stage.view { Demo.fingers(v) } }
            case "inside": tab = .details; if info.canPocket { design.spec.pocket = true }; see(true)
            default: break }
            #endif
        }
        .onChange(of: design) { old, new in
            let resized: Bool = old.spec != new.spec && old.spec.lined == new.spec.lined && old.spec.pocket == new.spec.pocket
            box.stage.show(new, quick: resized, fine: !box.sliding, inch: prefs.units == .inch)
            if library.has(new) { library.save(new) }
        }
        // a pocket nobody can see looks like a switch that does nothing
        .onChange(of: design.spec.pocket) { _, on in if on && !peek { see(true) } }
        .photosPicker(isPresented: $choosing, selection: $photo, matching: .images)
        .fullScreenCover(isPresented: $shooting, onDismiss: {
            if let s = shot, let p = FabricPhoto.keep(s) { measuring = p }
            shot = nil
        }) { Camera { shot = $0; shooting = false }.ignoresSafeArea() }
        .alert(loc("photo.denied.t"), isPresented: $denied) {
            Button(loc("photo.settings")) { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
            Button(loc("photo.later"), role: .cancel) {}
        } message: { Text(loc("photo.denied.b")) }
        .onChange(of: tab) { _, t in box.sliding = false; box.stage.measure(t == .size ? field : nil) }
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

    /// The 3D view is always as tall as the screen and only slides, so going to the whole screen and back never has to rebuild it.
    private func layout(_ whole: CGFloat, _ foot: CGFloat) -> some View {
        let low: CGFloat = max(0, whole - room + 24)
        return VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                GeometryReader { g in
                    BagView(stage: box.stage)
                        .accessibilityElement().accessibilityLabel(design.title).accessibilityAddTraits(.isImage)
                        .frame(width: g.size.width, height: whole)
                        .position(x: g.size.width / 2, y: (full ? whole : g.size.height) / 2)
                        .onChange(of: g.size.height, initial: true) { _, h in
                            guard whole > 0, h > 0 else { return }
                            room = h
                            // on a small phone title and buttons take more of it
                            box.stage.margin = h < 380 ? 1.34 : 1.2; box.stage.drop = h < 380 ? -0.005 : 0.02
                            box.stage.room(Float(h / whole))
                        }
                }
                .ignoresSafeArea(edges: .top)
                HStack(spacing: 8) {
                    pill(loc(peek ? "studio.outside" : "studio.inside"), peek ? "eye.slash" : "eye") { see(!peek) }
                    pill(loc(open ? "studio.fold" : "studio.unfold"), open ? "handbag" : "square.on.square.dashed") {
                        if peek { see(false) }
                        open.toggle(); box.stage.unfold(open)
                    }
                    Button { Haptic.tap(); fill(!full) } label: { RoundIcon(name: full ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }
                        .buttonStyle(Press())
                        .accessibilityLabel(loc(full ? "studio.small" : "studio.full"))
                }
                .padding(.horizontal, 18).padding(.bottom, 36)
                .offset(y: full ? low - foot : 0)
            }
            panel
                .offset(y: full ? low : 0)
                .allowsHitTesting(!full).accessibilityHidden(full)
        }
    }

    private func fill(_ on: Bool) {
        box.stage.fill(on)
        withAnimation(Theme.sheet) { full = on }
    }

    private func see(_ on: Bool) {
        if on && open { open = false; box.stage.unfold(false) }
        peek = on; box.stage.lookInside(on)
    }

    private func pill(_ title: String, _ icon: String, _ act: @escaping () -> Void) -> some View {
        Button { Haptic.tap(); act() } label: {
            Label(title, systemImage: icon).contentTransition(.symbolEffect(.replace)).lineLimit(1).minimumScaleFactor(0.7)
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                .padding(.horizontal, 14).frame(height: 44).background(.white, in: Capsule())
        }
        .buttonStyle(Press())
    }

    private func shoot() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied, .restricted: denied = true
        case .notDetermined: Task { if await AVCaptureDevice.requestAccess(for: .video) { shooting = true } }
        default: shooting = true
        }
    }

    private var litres: Double { Drafter.build(design.spec).litres }

    // MARK: Panel

    private var panel: some View {
        VStack(spacing: 8) {
            Tabs(items: [(Tab.size, loc("studio.size")), (.fabric, loc("studio.fabric")), (.details, loc("studio.details"))], value: $tab, flow: flow).padding(.horizontal, 18)
            Pager(items: [Tab.size, .fabric, .details], value: $tab, flow: flow) { t in
                switch t {
                case .size: sizes
                case .fabric: fabrics
                case .details: details
                }
            }
            .frame(height: 226)
            NextBar(design: design, next: loc(onward), printing: $printing, pay: $pay, go: advance).padding(.horizontal, 18)
        }
        .padding(.top, 8).padding(.bottom, 8)
        .background { UnevenRoundedRectangle(topLeadingRadius: Corner.card, topTrailingRadius: Corner.card, style: .continuous).fill(.white).ignoresSafeArea(edges: .bottom) }
        .padding(.top, -24)
    }

    /// Size, fabric, details, and then the pattern itself.
    private var onward: String {
        switch tab { case .size: return "next.fabric"; case .fabric: return "next.details"; case .details: return "next.pieces" }
    }
    private func advance() {
        switch tab {
        case .size: withAnimation(Theme.spring) { tab = .fabric }
        case .fabric: withAnimation(Theme.spring) { tab = .details }
        case .details: path.append(.pattern(design))
        }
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
                                .foregroundStyle(on ? Theme.ink : Theme.faint).contentTransition(.numericText(value: design.spec[d.field]))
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
                       moving: { raw in box.sliding = true; var d = design; d.spec[dim.field] = raw; d.spec = Limits.valid(d.spec); box.stage.show(d, quick: true, inch: prefs.units == .inch) },
                       ended: { box.sliding = false; box.stage.show(design, inch: prefs.units == .inch) })
                .id(dim.field)
                .frame(height: TapeView.height)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(info.presets) { p in
                        let on = matches(p)
                        Button { Haptic.tick(); apply(p) } label: {
                            Text(loc("preset." + p.key)).font(.subheadline.weight(.semibold)).foregroundStyle(on ? .white : Theme.ink)
                                .padding(.horizontal, 15).frame(height: 40).background(on ? Theme.ink : Theme.tile, in: Capsule())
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
                HStack(spacing: 6) {
                    Menu {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) { Button { shoot() } label: { Label(loc("photo.take"), systemImage: "camera") } }
                        Button { choosing = true } label: { Label(loc("photo.choose"), systemImage: "photo.on.rectangle") }
                    } label: {
                        ZStack {
                            if current.photo != nil { Swatch(fabric: current, size: 72, on: true) } else {
                                RoundedRectangle(cornerRadius: Corner.control, style: .continuous).fill(Theme.tile).frame(width: 68, height: 68)
                                VStack(spacing: 3) { Image(systemName: "camera"); Text(loc("studio.photo")).font(.caption2.weight(.semibold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7) }.foregroundStyle(Theme.ink).frame(width: 50)
                            }
                        }
                        .frame(width: 80, height: 88)
                    }
                    ForEach(Weave.allCases, id: \.self) { w in
                        let f = FabricChoice(w, current.tint), on = current.photo == nil && current.weave == w
                        Button { choose(f) } label: { Swatch(fabric: f, size: 72, on: on).frame(height: 88) }
                            .buttonStyle(Press())
                            .accessibilityLabel(loc("studio.fabric") + " \(w.hashOrder + 1)").accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 18)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Tints.shelf, id: \.self) { i in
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

    private var pocketSize: String? {
        guard let p = Drafter.build(design.spec).piece(.pocket) else { return nil }
        let b = Box2(p.stitch)
        return prefs.units.text(b.w, comma: prefs.comma, unit: false) + " × " + prefs.len(b.h)
    }

    private var details: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text(loc("studio.seam")).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Slider3(items: seams, value: Binding(get: { seams.map(\.0).min { abs($0 - design.spec.seam) < abs($1 - design.spec.seam) } ?? 10 }, set: { design.spec.seam = $0 }))
            }
            if info.canUnline { Toggle(loc("studio.lined"), isOn: $design.spec.lined.animation(Theme.spring)) }
            if info.canPocket && design.spec.lined { 
                Toggle(isOn: $design.spec.pocket.animation(Theme.spring)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(loc("studio.pocket"))
                        if let size = pocketSize { Text(size).font(.footnote).foregroundStyle(Theme.soft).transition(.opacity) }
                    }
                }
            }
            if info.canWebbing { Toggle(loc("studio.webbing"), isOn: $design.spec.webbing.animation(Theme.spring)) }
        }
        .font(.body.weight(.medium)).foregroundStyle(Theme.ink)
        .toggleStyle(RowSwitch())
        .padding(.horizontal, 20)
    }
}

/// The system camera, for photographing a fabric on the spot.
struct Camera: UIViewControllerRepresentable {
    var done: (UIImage?) -> Void
    func makeCoordinator() -> Hand { Hand(done) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera; c.cameraCaptureMode = .photo; c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ c: UIImagePickerController, context: Context) {}

    final class Hand: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (UIImage?) -> Void
        init(_ d: @escaping (UIImage?) -> Void) { done = d }
        func imagePickerController(_ c: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) { done(info[.originalImage] as? UIImage) }
        func imagePickerControllerDidCancel(_ c: UIImagePickerController) { done(nil) }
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
            Image(uiImage: photo.image).resizable().scaledToFit().frame(maxHeight: 240).clipShape(.card).padding(.top, 28)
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
