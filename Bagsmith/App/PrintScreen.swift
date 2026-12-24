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

    private struct Key: Hashable { var paper: Paper, strips: Bool }

    var body: some View {
        @Bindable var prefs = prefs
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .center, spacing: 14) {
                            ForEach(previews.indices, id: \.self) { i in
                                Image(uiImage: previews[i]).resizable().scaledToFit().frame(height: 290)
                                    .shadow(color: Theme.ink.opacity(0.16), radius: 6, y: 3)
                                    .scrollTransition(.interactive) { v, p in v.scaleEffect(1 - abs(p.value) * 0.07).opacity(1 - abs(p.value) * 0.25) }
                            }
                        }
                        .scrollTargetLayout().padding(.vertical, 14).frame(height: 318)
                    }
                    .scrollTargetBehavior(.viewAligned)
                    .contentMargins(.horizontal, 20, for: .scrollContent)
                    .padding(.horizontal, -20)
                    if !pages.isEmpty {
                        Text(loc("print.pages", "\(pages.count)", "\(tiles)")).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.soft).frame(maxWidth: .infinity).contentTransition(.numericText())
                    }
                    // above the drawing, whose height changes with the paper: the choices must stay under the finger
                    VStack(alignment: .leading, spacing: 8) {
                        Text(loc("print.paper")).font(.subheadline.weight(.semibold))
                        Slider3(items: Paper.allCases.map { ($0, loc("paper." + $0.rawValue)) }, value: $prefs.paper)
                    }
                    if !pages.isEmpty, tiles > 1 { joined }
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
            .task(id: Key(paper: prefs.paper, strips: strips)) { await make() }
            .sheet(item: $file) { ShareSheet(url: $0.url).presentationDetents([.medium, .large]) }
        }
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
        let d = design
        if cover == nil { cover = await Task.detached(priority: .userInitiated) { Gallery.render(d, side: 900).image }.value }
        let p = PatternBook.book(Drafter.build(d.spec), name: d.name, paper: prefs.paper, fabricWidth: prefs.nearestWidth, strips: strips, prefs.voice, FabricArt.bookColors(d))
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
        withAnimation(Theme.spring) { pages = p; previews = shots }
    }

    private var fileName: String { ("Bagsmith " + design.title).replacingOccurrences(of: "/", with: "-") }

    private func export(_ then: @escaping (URL) -> Void) {
        guard !pages.isEmpty, !busy else { return }
        busy = true
        let p = pages, t = design.title, img = cover, u = FileManager.default.temporaryDirectory.appendingPathComponent(fileName + ".pdf")
        Task {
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
