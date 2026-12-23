import CoreText
import SwiftUI
import UIKit

/// Text in the user's language, with arguments filled in.
func loc(_ key: String, _ args: String...) -> String { locArgs(key, args) }
func locArgs(_ key: String, _ args: [String]) -> String { fillIn(Bundle.main.localizedString(forKey: key, value: nil, table: nil), args) }

extension Ink {
    var ui: UIColor { UIColor(red: r, green: g, blue: b, alpha: a) }
    var color: Color { Color(uiColor: ui) }
}
extension Color { init(hex: UInt32) { self = Ink(hex).color } }

/// A white page, stone-coloured tiles, black ink and one colour of thread.
enum Theme {
    static let ink = Color(hex: 0x1E1C1A)
    static let soft = Color(hex: 0x6E6860)
    static let faint = Color(hex: 0xA8A197)
    static let line = Color(hex: 0xE2DCD3)
    static let page = Color.white
    static let tile = Color(hex: 0xF4F1EC)
    static let thread = Color(hex: 0xB4552D)

    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.86)
    static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.8)
    /// A panel that makes room for the bag. The stage moves with the same spring (`BagStage.fill`).
    static let sheet = Animation.spring(response: 0.5, dampingFraction: 1)
}

/// One family of corners, all of them Apple's continuous curve: tiles and cards, the controls among them,
/// and whatever is inset, which follows the corner it sits in.
extension Shape where Self == RoundedRectangle {
    static var card: RoundedRectangle { RoundedRectangle(cornerRadius: Corner.card, style: .continuous) }
    static var control: RoundedRectangle { RoundedRectangle(cornerRadius: Corner.control, style: .continuous) }
    static func inset(_ by: CGFloat, in outer: CGFloat = Corner.card) -> RoundedRectangle { RoundedRectangle(cornerRadius: max(8, outer - by), style: .continuous) }
}
enum Corner { static let card: CGFloat = 26, control: CGFloat = 18 }

extension Font {
    static func display(_ size: CGFloat, _ style: Font.TextStyle = .title) -> Font { .custom("BagsmithDisplay-Regular", size: size * 1.1, relativeTo: style) }
}

/// Saddle stitching: a row of slanted stitches, sewn from the left as far as `sewn` says.
struct Stitches: Shape {
    var sewn: CGFloat = 1
    var pitch: CGFloat = 13
    var animatableData: CGFloat { get { sewn } set { sewn = newValue } }
    func path(in r: CGRect) -> Path {
        var p = Path()
        let long: CGFloat = pitch * 0.62, rise: CGFloat = long * tan(Emblem.lean) / 2
        let n: Int = max(1, Int((r.width + pitch - long) / pitch))
        let start: CGFloat = r.midX - (CGFloat(n - 1) * pitch + long) / 2, done: CGFloat = sewn * CGFloat(n)
        for i in 0..<n {
            let e: CGFloat = min(1, done - CGFloat(i))
            if e <= 0.02 { break }
            let x: CGFloat = start + CGFloat(i) * pitch
            p.move(to: CGPoint(x: x, y: r.midY + rise))
            p.addLine(to: CGPoint(x: x + long * e, y: r.midY + rise - 2 * rise * e))
        }
        return p.strokedPath(StrokeStyle(lineWidth: pitch * 0.14, lineCap: .round))
    }
}

/// The emblem: a bag drawn by the seam that holds it together. The body is sewn first, then the handle.
enum Emblem {
    /// How much every stitch in the app leans, as saddle stitches do. The icon has the same.
    static let lean: CGFloat = 0.11
    struct Stitch { var at: CGPoint, turn: CGFloat, half: CGFloat }

    /// All stitches in order, in a square of 100.
    static let stitches: [Stitch] = {
        func arc(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ from: Double, _ to: Double) -> [CGPoint] {
            (0...24).map { (i: Int) -> CGPoint in
                let a: Double = (from + (to - from) * Double(i) / 24) * Double.pi / 180
                return CGPoint(x: x + rx * cos(a), y: y + ry * sin(a))
            }
        }
        // from the middle of the top edge, so both sides get the same stitches
        var body: [CGPoint] = [CGPoint(x: 50, y: 39)] + arc(80, 44, 5, 5, 270, 360)
        body += arc(83, 87, 9, 9, 0, 90)
        body += arc(17, 87, 9, 9, 90, 180)
        body += arc(20, 44, 5, 5, 180, 270)
        body.append(body[0])
        let handle: [CGPoint] = [CGPoint(x: 27, y: 35)] + arc(50, 25, 23, 22, 180, 360) + [CGPoint(x: 73, y: 35)]
        return sew(body, 26) + sew(handle, 11)
    }()

    private static func sew(_ line: [CGPoint], _ count: Int) -> [Stitch] {
        var far: [CGFloat] = [0]
        for (a, b) in zip(line, line.dropFirst()) { far.append(far[far.count - 1] + hypot(b.x - a.x, b.y - a.y)) }
        let pitch: CGFloat = far[far.count - 1] / CGFloat(count)
        var j = 1
        return (0..<count).map { (n: Int) -> Stitch in
            let d: CGFloat = (CGFloat(n) + 0.5) * pitch
            while j < far.count - 1 && far[j] < d { j += 1 }
            let a = line[j - 1], b = line[j], gap: CGFloat = max(far[j] - far[j - 1], 0.001), f: CGFloat = (d - far[j - 1]) / gap
            return Stitch(at: CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f), turn: atan2(b.y - a.y, b.x - a.x) - lean, half: pitch * 0.31)
        }
    }

    /// Where the needle is when `sewn` of the seam is done, and which way it points.
    static func head(_ sewn: CGFloat) -> (at: CGPoint, turn: CGFloat) {
        let x: CGFloat = min(CGFloat(stitches.count - 1), max(0, sewn * CGFloat(stitches.count) - 0.5)), i = min(Int(x), stitches.count - 2), f: CGFloat = x - CGFloat(i)
        let a = stitches[i], b = stitches[i + 1]
        var d: CGFloat = b.turn - a.turn
        while d > .pi { d -= 2 * .pi }
        while d < -.pi { d += 2 * .pi }
        return (CGPoint(x: a.at.x + (b.at.x - a.at.x) * f, y: a.at.y + (b.at.y - a.at.y) * f), a.turn + d * f)
    }
}

struct BagStitches: Shape {
    var sewn: CGFloat = 1
    var animatableData: CGFloat { get { sewn } set { sewn = newValue } }
    func path(in r: CGRect) -> Path {
        var p = Path()
        let k: CGFloat = min(r.width, r.height) / 100, done: CGFloat = sewn * CGFloat(Emblem.stitches.count)
        for (i, s) in Emblem.stitches.enumerated() {
            let e: CGFloat = min(1, done - CGFloat(i))
            if e <= 0.02 { break }
            let ux: CGFloat = cos(s.turn) * s.half, uy: CGFloat = sin(s.turn) * s.half
            let x: CGFloat = s.at.x - ux - 50, y: CGFloat = s.at.y - uy - 50
            p.move(to: CGPoint(x: r.midX + x * k, y: r.midY + y * k))
            p.addLine(to: CGPoint(x: r.midX + (x + 2 * ux * e) * k, y: r.midY + (y + 2 * uy * e) * k))
        }
        return p.strokedPath(StrokeStyle(lineWidth: 2.6 * k, lineCap: .round))
    }
}

/// The name as outlines, so every letter can move on its own and still end exactly where it belongs.
struct Letters: Shape {
    /// One letter only, or all of them.
    var only: Int?
    static let count = 8
    private static let cut: (glyphs: [CGPath], wide: CGFloat, tall: CGFloat) = {
        let font: UIFont = UIFont(name: "BagsmithDisplay-Regular", size: 100) ?? .systemFont(ofSize: 100)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: "BAGSMITH", attributes: [.font: font, NSAttributedString.Key(kCTTrackingAttributeName as String): 34]))
        var out: [CGPath] = [], right: CGFloat = 0
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let n = CTRunGetGlyphCount(run)
            var g = [CGGlyph](repeating: 0, count: n), at = [CGPoint](repeating: .zero, count: n)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &g); CTRunGetPositions(run, CFRange(location: 0, length: 0), &at)
            for i in 0..<n {
                // upside down in type, the right way up on a screen
                var m = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: at[i].x, ty: font.capHeight)
                guard let p = CTFontCreatePathForGlyph(font as CTFont, g[i], &m) else { continue }
                out.append(p); right = max(right, p.boundingBoxOfPath.maxX)
            }
        }
        let left: CGFloat = out.first?.boundingBoxOfPath.minX ?? 0
        var back = CGAffineTransform(translationX: -left, y: 0)
        return (out.compactMap { $0.copy(using: &back) }, max(1, right - left), max(1, font.capHeight))
    }()
    /// For a size of 1.
    static var wide: CGFloat { cut.wide / 100 }
    static var tall: CGFloat { cut.tall / 100 }

    func path(in r: CGRect) -> Path {
        let k: CGFloat = r.width / Self.cut.wide, m = CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: r.minX, ty: r.minY)
        var p = Path()
        for (i, g) in Self.cut.glyphs.enumerated() where only == nil || only == i { p.addPath(Path(g), transform: m) }
        return p
    }
}

/// The emblem over the name, like a maker's mark. The opening sews it and sets it down here.
struct Wordmark: View {
    var size: CGFloat = 25
    /// The one the opening should move to.
    var leads = true
    @Environment(Curtain.self) private var curtain
    static let emblem: CGFloat = 2.05, gap: CGFloat = 0.5
    static func high(_ size: CGFloat) -> CGFloat { size * (emblem + gap + Letters.tall) }

    var body: some View {
        VStack(spacing: size * Self.gap) {
            BagStitches().fill(Theme.thread).frame(width: size * Self.emblem, height: size * Self.emblem)
            Letters().fill(Theme.ink).frame(width: Letters.wide * size, height: Letters.tall * size)
        }
        .foregroundStyle(Theme.ink)
        .background {
            GeometryReader { g in
                let f = g.frame(in: .global)
                Color.clear.onAppear { tell(f) }.onChange(of: f) { _, n in tell(n) }.onChange(of: leads) { _, _ in tell(f) }
            }
        }
        .opacity(curtain.over ? 1 : 0)
        .accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: "Bagsmith")).accessibilityAddTraits(.isHeader)
    }
    private func tell(_ f: CGRect) { if leads && !curtain.over { curtain.place = f; curtain.size = size } }
}

/// What stands at the foot of a page: the page fades out behind it.
extension View {
    func foot() -> some View {
        background { LinearGradient(stops: [.init(color: Theme.page.opacity(0), location: 0), .init(color: Theme.page, location: 0.28)], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
    }
}

/// As tall as its content, but no taller than `most`. For text that may have to scroll.
struct AtMost: Layout {
    var most: CGFloat
    private func height(_ w: CGFloat?, _ s: Subviews) -> CGFloat { min(most, s.first?.sizeThatFits(ProposedViewSize(width: w, height: nil)).height ?? 0) }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { CGSize(width: proposal.width ?? 300, height: height(proposal.width, subviews)) }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { subviews.first?.place(at: b.origin, proposal: ProposedViewSize(width: b.width, height: b.height)) }
}

/// Where you are: a few words in a row. The line under the chosen one slides along.
/// Over a `Pager` it follows the finger.
struct Tabs<T: Hashable>: View {
    var items: [(T, String)]
    @Binding var value: T
    var flow: PageFlow?
    @Namespace private var space
    var body: some View {
        HStack(spacing: 30) {
            ForEach(items, id: \.0) { item in
                let on = value == item.0
                Button {
                    Haptic.tick()
                    withAnimation(Theme.spring) { value = item.0 }
                } label: {
                    Text(item.1).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(on ? Theme.ink : Theme.soft)
                        .padding(.bottom, 7)
                        .anchorPreference(key: TabFrames.self, value: .bounds) { [$0] }
                        .overlay(alignment: .bottom) { if on && flow == nil { Capsule().fill(Theme.ink).frame(height: 1.5).matchedGeometryEffect(id: "line", in: space) } }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .overlayPreferenceValue(TabFrames.self) { frames in
            if let flow { GeometryReader { g in TabLine(flow: flow, words: frames.map { g[$0] }) }.allowsHitTesting(false) }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct TabFrames: PreferenceKey {
    static let defaultValue: [Anchor<CGRect>] = []
    static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) { value += nextValue() }
}

/// The only thing drawn again while a page is being pulled.
private struct TabLine: View {
    var flow: PageFlow
    var words: [CGRect]
    var body: some View {
        if let last = words.indices.last {
            let at: CGFloat = min(CGFloat(last), max(0, flow.at)), i = min(last, Int(at)), next = min(last, i + 1), f: CGFloat = at - CGFloat(i)
            let x: CGFloat = words[i].minX + (words[next].minX - words[i].minX) * f, w: CGFloat = words[i].width + (words[next].width - words[i].width) * f
            Capsule().fill(Theme.ink).frame(width: w, height: 1.5).offset(x: x, y: words[i].maxY - 1.5)
        }
    }
}

/// How far the pages have been pulled, counted in pages.
@MainActor @Observable final class PageFlow {
    var at: CGFloat = 0
    /// The page was changed by pulling, so the line is already on its way.
    @ObservationIgnored var byHand = false
}

private struct Pulled: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// Pages side by side that follow the finger. Whatever slides sideways inside a page keeps its own swipes.
struct Pager<T: Hashable, Page: View>: View {
    var items: [T]
    @Binding var value: T
    var flow: PageFlow
    @ViewBuilder var page: (T) -> Page

    var body: some View {
        GeometryReader { g in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(items, id: \.self) { i in
                        page(i).frame(width: g.size.width, height: g.size.height, alignment: .top).accessibilityHidden(i != value)
                    }
                }
                .scrollTargetLayout()
                .background {
                    GeometryReader { c in Color.clear.preference(key: Pulled.self, value: -c.frame(in: .named("pager")).minX / max(1, g.size.width)) }
                }
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: Binding(get: { Optional(value) }, set: { pulled($0) }))
            .coordinateSpace(.named("pager"))
            .modifier(Follow(flow: flow))
        }
        .onChange(of: value, initial: true) { old, now in
            // the line may not wait for the pages: opened on a later page, there is nothing to scroll
            guard let i = items.firstIndex(of: now) else { return }
            if flow.byHand { flow.byHand = false } else if old == now { flow.at = CGFloat(i) } else { withAnimation(Theme.spring) { flow.at = CGFloat(i) } }
        }
    }

    private func pulled(_ to: T?) {
        guard let to, to != value else { return }
        Haptic.tick()
        flow.byHand = true
        withAnimation(Theme.snappy) { value = to }
    }
}

/// Tells the line under the words where the pages are.
private struct Follow: ViewModifier {
    var flow: PageFlow
    func body(content: Content) -> some View {
        #if compiler(>=6.0)
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: CGFloat.self) { g in
                g.containerSize.width > 1 ? (g.contentOffset.x + g.contentInsets.leading) / g.containerSize.width : 0
            } action: { _, now in flow.at = now }
        } else { older(content) }
        #else
        older(content)
        #endif
    }
    private func older(_ content: Content) -> some View {
        content.onPreferenceChange(Pulled.self) { p in MainActor.assumeIsolated { flow.at = p } }
    }
}

struct Press: ButtonStyle {
    var scale: CGFloat = 0.97
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(Theme.snappy, value: configuration.isPressed)
    }
}

/// The one big action on a screen.
struct MainButton: View {
    var title: String
    var icon: String?
    var busy = false
    var fill = Theme.ink
    var text = Color.white
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if busy { ProgressView().tint(text) } else {
                    Text(title).font(.headline).contentTransition(.opacity)
                    if let icon { Image(systemName: icon).font(.subheadline.weight(.bold)).contentTransition(.symbolEffect(.replace)) }
                }
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(text)
            .frame(maxWidth: .infinity, minHeight: 56)
            .padding(.horizontal, 16)
            .background(fill, in: .control)
            .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .disabled(busy)
    }
}

/// The foot of every screen on the way to a bag: on to the next step, and printing at any time beside it.
/// On the last step printing is the next step, and the big button takes the whole width.
struct NextBar: View {
    var design: Design
    /// Nil on the last step.
    var next: String?
    @Binding var printing: Bool
    @Binding var pay: Bool
    var go: () -> Void = {}
    @Environment(Shop.self) private var shop

    var body: some View {
        let free = shop.can(design.spec.pattern)
        HStack(spacing: 10) {
            MainButton(title: next ?? loc("sheet.print"), icon: next != nil ? "arrow.right" : (free ? "printer" : "lock.fill")) {
                Haptic.tap()
                if next != nil { go() } else { output(free) }
            }
            if next != nil {
                Button { Haptic.tap(); output(free) } label: {
                    Image(systemName: "printer").font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.ink)
                        .frame(width: 56, height: 56).background(Theme.tile, in: .control)
                        .overlay(alignment: .topTrailing) { if !free { Image(systemName: "lock.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.soft).padding(9) } }
                }
                .buttonStyle(Press())
                .accessibilityLabel(loc("sheet.print"))
                .transition(.scale(scale: 0.7, anchor: .trailing).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $printing) { PrintScreen(design: design).wideSheet() }
        .fullScreenCover(isPresented: $pay) { Paywall(design: design) }
    }

    private func output(_ free: Bool) { if free { printing = true } else { pay = true } }
}

struct RoundIcon: View {
    var name: String
    var on = false
    var body: some View {
        Image(systemName: name).font(.system(size: 16, weight: .semibold)).foregroundStyle(on ? .white : Theme.ink)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: 44, height: 44)
            .background(on ? Theme.ink : Color.white, in: Circle())
    }
}

/// A value to choose from a few, with a pill that slides to the chosen one.
struct Slider3<T: Hashable>: View {
    var items: [(T, String)]
    @Binding var value: T
    var body: some View {
        let place: Int? = items.firstIndex { $0.0 == value }
        HStack(spacing: 0) {
            ForEach(items, id: \.0) { item in
                Button {
                    Haptic.tick()
                    withAnimation(Theme.spring) { value = item.0 }
                } label: {
                    Text(item.1).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(value == item.0 ? Theme.ink : Theme.soft)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(value == item.0 ? .isSelected : [])
            }
        }
        // one pill that only ever moves, so it can never be left behind
        .background {
            GeometryReader { g in
                let wide: CGFloat = g.size.width / CGFloat(max(1, items.count))
                RoundedRectangle(cornerRadius: Corner.control - 4, style: .continuous).fill(.white)
                    .shadow(color: Theme.ink.opacity(0.10), radius: 4, y: 1)
                    .frame(width: wide)
                    .offset(x: wide * CGFloat(place ?? 0))
                    .opacity(place == nil ? 0 : 1)
            }
            .allowsHitTesting(false)
        }
        .padding(4)
        .background(Color(hex: 0xE9E4DC), in: .control)
    }
}

/// A switch as a button over the whole row. The first tap on the system's own switch can get lost inside pages that move sideways.
struct RowSwitch: ToggleStyle {
    func makeBody(configuration c: Configuration) -> some View {
        Button {
            Haptic.tick()
            withAnimation(Theme.spring) { c.isOn.toggle() }
        } label: { c.label }
        .buttonStyle(Flip(on: c.isOn))
        .accessibilityRepresentation { Toggle(isOn: c.$isOn) { c.label }.toggleStyle(.switch) }
    }

    private struct Flip: ButtonStyle {
        var on: Bool
        func makeBody(configuration c: Configuration) -> some View {
            HStack(spacing: 14) {
                c.label.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                Capsule().fill(on ? Theme.ink : Color(hex: 0xCFC7BB))
                    .frame(width: 52, height: 31)
                    .overlay(alignment: on ? .trailing : .leading) {
                        // under the finger it grows towards the middle
                        Capsule().fill(.white)
                            .frame(width: c.isPressed ? 32 : 27, height: 27)
                            .shadow(color: Theme.ink.opacity(0.22), radius: 3, y: 1)
                            .padding(2)
                    }
            }
            .contentShape(Rectangle().inset(by: -7))
            .animation(Theme.snappy, value: c.isPressed)
        }
    }
}

@MainActor enum Haptic {
    private static let select = UISelectionFeedbackGenerator()
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    static func tick() { select.selectionChanged(); select.prepare() }
    static func tap() { soft.impactOccurred(); soft.prepare() }
    static func done() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}
