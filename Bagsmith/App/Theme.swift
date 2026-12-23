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
        let long: CGFloat = pitch * 0.62, rise: CGFloat = long * 0.13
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
struct BagStitches: Shape {
    var sewn: CGFloat = 1
    var animatableData: CGFloat { get { sewn } set { sewn = newValue } }

    /// Body and handle in a square of 100.
    private static let seams: [(line: [CGPoint], count: Int)] = {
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
        return [(body, 26), (handle, 11)]
    }()

    func path(in r: CGRect) -> Path {
        var p = Path()
        let k: CGFloat = min(r.width, r.height) / 100
        let total = Self.seams.reduce(0) { $0 + $1.count }, done: CGFloat = sewn * CGFloat(total)
        var i = 0
        for seam in Self.seams {
            var far: [CGFloat] = [0]
            for (a, b) in zip(seam.line, seam.line.dropFirst()) { far.append(far[far.count - 1] + hypot(b.x - a.x, b.y - a.y)) }
            let pitch: CGFloat = far[far.count - 1] / CGFloat(seam.count), half: CGFloat = pitch * 0.31
            var j = 1
            for n in 0..<seam.count {
                let e: CGFloat = min(1, done - CGFloat(i))
                i += 1
                if e <= 0.02 { continue }
                let d: CGFloat = (CGFloat(n) + 0.5) * pitch
                while j < far.count - 1 && far[j] < d { j += 1 }
                let a = seam.line[j - 1], b = seam.line[j], gap: CGFloat = max(far[j] - far[j - 1], 0.001), f: CGFloat = (d - far[j - 1]) / gap
                let x: CGFloat = a.x + (b.x - a.x) * f, y: CGFloat = a.y + (b.y - a.y) * f
                // every stitch leans a little, as saddle stitches do
                let turn: CGFloat = atan2(b.y - a.y, b.x - a.x) - 0.11, ux: CGFloat = cos(turn) * half, uy: CGFloat = sin(turn) * half
                p.move(to: CGPoint(x: r.midX + (x - ux - 50) * k, y: r.midY + (y - uy - 50) * k))
                p.addLine(to: CGPoint(x: r.midX + (x - ux + 2 * ux * e - 50) * k, y: r.midY + (y - uy + 2 * uy * e - 50) * k))
            }
        }
        return p.strokedPath(StrokeStyle(lineWidth: 2.6 * k, lineCap: .round))
    }
}

/// The emblem over the name, like a maker's mark. The bag sews itself.
struct Wordmark: View {
    var size: CGFloat = 25
    @State private var sewn: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        VStack(spacing: size * 0.3) {
            BagStitches(sewn: sewn).fill(Theme.thread).frame(width: size * 2.05, height: size * 2.05)
            // spaced out; the space after the last letter is evened out in front of the first
            Text(verbatim: "BAGSMITH").font(.custom("BagsmithDisplay-Regular", fixedSize: size)).tracking(size * 0.34).padding(.leading, size * 0.34)
        }
        .foregroundStyle(Theme.ink)
        .onAppear {
            if still { sewn = 1; return }
            withAnimation(.timingCurve(0.35, 0, 0.2, 1, duration: 2.2).delay(0.25)) { sewn = 1 }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: "Bagsmith")).accessibilityAddTraits(.isHeader)
    }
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
struct Tabs<T: Hashable>: View {
    var items: [(T, String)]
    @Binding var value: T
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
                        .overlay(alignment: .bottom) { if on { Capsule().fill(Theme.ink).frame(height: 1.5).matchedGeometryEffect(id: "line", in: space) } }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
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
                    Text(title).font(.headline)
                    if let icon { Image(systemName: icon).font(.subheadline.weight(.bold)) }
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
    @Namespace private var space
    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.0) { item in
                Button {
                    Haptic.tick()
                    withAnimation(Theme.spring) { value = item.0 }
                } label: {
                    Text(item.1).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(value == item.0 ? Theme.ink : Theme.soft)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background {
                            if value == item.0 {
                                RoundedRectangle(cornerRadius: Corner.control - 4, style: .continuous).fill(.white)
                                    .shadow(color: Theme.ink.opacity(0.10), radius: 4, y: 1)
                                    .matchedGeometryEffect(id: "pill", in: space)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(value == item.0 ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color(hex: 0xE9E4DC), in: .control)
    }
}

@MainActor enum Haptic {
    private static let select = UISelectionFeedbackGenerator()
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    static func tick() { select.selectionChanged(); select.prepare() }
    static func tap() { soft.impactOccurred(); soft.prepare() }
    static func done() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}
