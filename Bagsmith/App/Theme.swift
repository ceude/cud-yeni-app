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

/// The name, stamped like a maker's mark. The line under it sews itself.
struct Wordmark: View {
    var size: CGFloat = 25
    @State private var sewn: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        VStack(spacing: size * 0.38) {
            // spaced out; the space after the last letter is evened out in front of the first
            Text(verbatim: "BAGSMITH").font(.custom("BagsmithDisplay-Regular", fixedSize: size * 1.1)).tracking(size * 0.36).padding(.leading, size * 0.36)
            Stitches(sewn: sewn, pitch: size * 0.5).fill(Theme.thread).frame(width: size * 6.4, height: 6)
        }
        .foregroundStyle(Theme.ink)
        .onAppear {
            if still { sewn = 1; return }
            withAnimation(.timingCurve(0.35, 0, 0.15, 1, duration: 1.6).delay(0.3)) { sewn = 1 }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: "Bagsmith")).accessibilityAddTraits(.isHeader)
    }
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
