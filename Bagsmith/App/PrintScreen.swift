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
                    VStack(alignment: .leading, spacing: 8) {
                        Text(loc("print.paper")).font(.subheadline.weight(.semibold))
                        Slider3(items: Paper.allCases.map { ($0, loc("paper." + $0.rawValue)) }, value: $prefs.paper)
                    }
                    if Drafter.build(design.spec).pieces.contains(where: \.ruler) {
                        Toggle(isOn: $strips) { VStack(alignment: .leading, spacing: 2) { Text(loc("print.strips")).font(.body.weight(.medium)); Text(loc("print.strips.b")).font(.footnote).foregroundStyle(Theme.soft) } }.tint(Color(hex: 0x1B7F79))
                    }
                    Label(loc("print.hint"), systemImage: "ruler").font(.subheadline).foregroundStyle(Theme.ink)
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Theme.tape.opacity(0.28), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Button { svg() } label: { Label(loc("print.svg"), systemImage: "scissors").font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).frame(minHeight: 44) }
                }
                .foregroundStyle(Theme.ink).padding(.horizontal, 20).padding(.bottom, 20)
            }
            .background(Theme.paper)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    MainButton(title: loc("print.share"), icon: "square.and.arrow.down", fill: .white, text: Theme.ink) { export { file = SharedFile(url: $0) } }
                    MainButton(title: loc("print.now"), icon: "printer", busy: busy) { export(send) }
                }
                .padding(.horizontal, 20).padding(.vertical, 10).background(.ultraThinMaterial)
            }
            .navigationTitle(loc("print.title")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(loc("ok.done")) { dismiss() } } }
            .task(id: Key(paper: prefs.paper, strips: strips)) { await make() }
            .sheet(item: $file) { ShareSheet(url: $0.url).presentationDetents([.medium, .large]) }
        }
    }

    private var tiles: Int { Drafter.build(design.spec).printPlan(prefs.paper, strips: strips).pages.count }

    private func make() async {
        let d = design
        if cover == nil { cover = await Task.detached(priority: .userInitiated) { Gallery.render(d, side: 900) }.value }
        let p = PatternBook.book(Drafter.build(d.spec), name: d.name, paper: prefs.paper, fabricWidth: prefs.nearestWidth, strips: strips, prefs.voice, FabricArt.bookColors(d))
        let img = cover
        let shots = await Task.detached(priority: .userInitiated) { () -> [UIImage] in
            p.prefix(24).map { page in
                let k = 900 / page.h, f = UIGraphicsImageRendererFormat()
                f.scale = 1; f.opaque = true
                return UIGraphicsImageRenderer(size: CGSize(width: page.w * k, height: page.h * k), format: f).image { r in
                    UIColor.white.setFill(); r.fill(CGRect(x: 0, y: 0, width: page.w * k, height: page.h * k))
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
