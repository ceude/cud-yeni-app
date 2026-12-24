import SwiftUI
import UIKit

struct PrintScreen: View {
    var design: Design
    @Environment(Prefs.self) private var prefs
    @Environment(\.dismiss) private var dismiss
    @State private var strips = false
    @State private var pages: [InkPage] = []
    @State private var previews: [UIImage] = []
    @State private var cover: UIImage?
    @State private var file: SharedFile?
    @State private var busy = false
    /// What the pages were drawn for. They follow a new choice a moment later.
    @State private var made: Key?
    @State private var count = 0

    private struct Key: Hashable { var paper: Paper, strips: Bool }
    private var key: Key { Key(paper: prefs.paper, strips: strips) }

    var body: some View {
        @Bindable var prefs = prefs
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .center, spacing: 14) {
                            ForEach(0..<(previews.isEmpty ? 4 : previews.count), id: \.self) { i in
                                leaf(i).scrollTransition(.interactive) { v, p in v.scaleEffect(1 - abs(p.value) * 0.07).opacity(1 - abs(p.value) * 0.25) }
                            }
                        }
                        .scrollTargetLayout().padding(.vertical, 14).frame(height: 318)
                    }
                    .scrollTargetBehavior(.viewAligned)
                    .contentMargins(.horizontal, 20, for: .scrollContent)
                    .padding(.horizontal, -20)
                    // nothing below may move when the pages arrive: a finger could be on its way there
                    Text(pages.isEmpty ? " " : loc("print.pages", "\(pages.count)", "\(count)")).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.soft).frame(maxWidth: .infinity).contentTransition(.numericText())
                    // above the drawing, whose height changes with the paper: the choices must stay under the finger
                    VStack(alignment: .leading, spacing: 8) {
                        Text(loc("print.paper")).font(.subheadline.weight(.semibold))
                        Slider3(items: Paper.allCases.map { ($0, loc("paper." + $0.rawValue)) }, value: $prefs.paper)
                    }
                    if tiles > 1 { joined }
                    if Drafter.build(design.spec).pieces.contains(where: \.ruler) {
                        Toggle(isOn: $strips) { VStack(alignment: .leading, spacing: 2) { Text(loc("print.strips")).font(.body.weight(.medium)); Text(loc("print.strips.b")).font(.footnote).foregroundStyle(Theme.soft) } }.toggleStyle(RowSwitch())
                    }
                    Label(loc("print.hint"), systemImage: "ruler").font(.subheadline).foregroundStyle(Theme.ink)
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Theme.tile, in: .control)
                    Button { svg() } label: { Label(loc("print.svg"), systemImage: "scissors").font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).frame(minHeight: 44) }
                }
                .foregroundStyle(Theme.ink).padding(.horizontal, 20).padding(.bottom, 20)
            }
            .background(Theme.page)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    MainButton(title: loc("print.share"), icon: "square.and.arrow.down", fill: Theme.tile, text: Theme.ink) { export { file = SharedFile(url: $0) } }
                    MainButton(title: loc("print.now"), icon: "printer", busy: busy) { export(send) }
                }
                .padding(.horizontal, 20).padding(.vertical, 10).foot()
            }
            .navigationTitle(loc("print.title")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(loc("ok.done")) { dismiss() } } }
            .task(id: key) { await make() }
            .sheet(item: $file) { ShareSheet(url: $0.url).presentationDetents([.medium, .large]) }
        }
    }

    /// One page, or a blank sheet until it has been drawn.
    private func leaf(_ i: Int) -> some View {
        let page: UIImage? = i < previews.count ? previews[i] : nil
        let letter: Bool = prefs.paper == .letter || (prefs.paper == .roll && prefs.units != .cm)
        let blank: CGSize = letter ? CGSize(width: 215.9, height: 279.4) : CGSize(width: 210, height: 297), size: CGSize = page?.size ?? blank
        return Color.white
            .overlay { if let page { Image(uiImage: page).resizable().transition(.opacity) } }
            .frame(width: 290 * size.width / size.height, height: 290)
            .shadow(color: Theme.ink.opacity(0.16), radius: 6, y: 3)
    }

    private var tiles: Int { Drafter.build(design.spec).printPlan(prefs.paper, strips: strips).pages.count }

    /// A piece that is larger than the paper runs on from page to page. Seen one by one the pages look cut off, so here they are together.
    private var joined: some View {
        let plan = Drafter.build(design.spec).printPlan(prefs.paper, strips: strips)
        let wide: Double = Double(plan.cols) * plan.tileW, high: Double = Double(plan.rows) * plan.tileH, k: Double = min(100 / wide, 78 / high)
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(loc("print.join")).font(.headline)
                Text(loc("print.join.b")).font(.subheadline).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
            InkView(size: V2(wide * k, high * k), items: PatternBook.map(plan, at: V2(0, 0), scale: k)).frame(maxWidth: 420).frame(maxWidth: .infinity)
                .padding(12).background(.white, in: .inset(14)).accessibilityHidden(true)
        }
        .padding(16).background(Theme.tile, in: .card)
    }

    private func make() async {
        let d = design, k = key
        if cover == nil { cover = await Task.detached(priority: .userInitiated) { Gallery.render(d, side: 900).image }.value }
        let bag = Drafter.build(d.spec), n = bag.printPlan(k.paper, strips: k.strips).pages.count
        let p = PatternBook.book(bag, name: d.name, paper: k.paper, fabricWidth: prefs.nearestWidth, strips: k.strips, prefs.voice, FabricArt.bookColors(d))
        let img = cover
        let shots = await Task.detached(priority: .userInitiated) { () -> [UIImage] in
            p.prefix(24).map { page in
                let k = 900 / page.h, f = UIGraphicsImageRendererFormat()
                f.scale = 1; f.opaque = true
                // whole pixels, or the last column stays half black
                let size = CGSize(width: (page.w * k).rounded(), height: (page.h * k).rounded())
                return UIGraphicsImageRenderer(size: size, format: f).image { r in
                    UIColor.white.setFill(); r.fill(CGRect(origin: .zero, size: size))
                    r.cgContext.scaleBy(x: k, y: k)
                    InkPen.draw(page.items, in: r.cgContext, images: img.map { ["bag": $0] } ?? [:])
                }
            }
        }.value
        guard !Task.isCancelled else { return }
        withAnimation(Theme.spring) { pages = p; previews = shots; count = n; made = k }
    }

    private var fileName: String { ("Bagsmith " + design.title).replacingOccurrences(of: "/", with: "-") }

    private func export(_ then: @escaping (URL) -> Void) {
        guard !busy else { return }
        busy = true
        Task {
            // tapped before the pages for this paper are there: wait for them, never hand out the old ones
            var rounds = 0
            while made != key && rounds < 600 { rounds += 1; try? await Task.sleep(for: .milliseconds(50)) }
            guard made == key else { busy = false; return }
            let p = pages, t = design.title, img = cover, u = FileManager.default.temporaryDirectory.appendingPathComponent(fileName + ".pdf")
            let ok = await Task.detached(priority: .userInitiated) { (try? InkPen.pdf(p, title: t, images: img.map { ["bag": $0] } ?? [:]).write(to: u)) != nil }.value
            busy = false
            if ok { then(u) }
        }
    }

    private func svg() {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(fileName + ".svg")
        if (try? PatternBook.cutFile(Drafter.build(design.spec)).write(to: u, atomically: true, encoding: .utf8)) != nil { file = SharedFile(url: u) }
    }

    private func send(_ u: URL) {
        let c = UIPrintInteractionController.shared, i = UIPrintInfo(dictionary: nil)
        i.jobName = fileName; i.outputType = .general
        c.printInfo = i; c.printingItem = u
        c.present(animated: true)
    }
}

struct SharedFile: Identifiable { let url: URL; var id: URL { url } }

struct ShareSheet: UIViewControllerRepresentable {
    var url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}

extension View {
    /// As large as a page on iPad, where the usual sheet leaves no room for the drawings.
    @ViewBuilder func wideSheet() -> some View {
        #if compiler(>=6.0)
        if #available(iOS 18.0, *) { presentationSizing(.page) } else { self }
        #else
        self
        #endif
    }
}
