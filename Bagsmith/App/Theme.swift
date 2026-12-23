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

enum Theme {
    static let ink = Color(hex: 0x20243A)
    static let soft = Color(hex: 0x6A7080)
    static let line = Color(hex: 0xDFE2E4)
    static let paper = Color(hex: 0xF3F5F4)
    static let tape = Color(hex: 0xF7C52B)
    static let red = Color(hex: 0xD93A2B)
    static let mat = Color(hex: 0x17534F)

    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.86)
    static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.8)
}

extension Font {
    static func display(_ size: CGFloat, _ style: Font.TextStyle = .title) -> Font { .custom("BagsmithDisplay-Regular", size: size, relativeTo: style) }
}

/// The look of each pattern's envelope.
struct Envelope {
    var paper: Ink, sun: Ink, text: Ink
    static func of(_ id: PatternID) -> Envelope {
        let white = Ink(0xFFFFFF), ink = Ink(0x20243A)
        switch id {
        case .tote: return Envelope(paper: Ink(0xF2B632), sun: Ink(0xF9D272), text: ink)
        case .pouch: return Envelope(paper: Ink(0xDE4F2C), sun: Ink(0xF0805F), text: white)
        case .cosmetic: return Envelope(paper: Ink(0xF19CB6), sun: Ink(0xF9C6D5), text: ink)
        case .boxy: return Envelope(paper: Ink(0x1B7F79), sun: Ink(0x46A39C), text: white)
        case .drawstring: return Envelope(paper: Ink(0x86C2E4), sun: Ink(0xB5DCF1), text: ink)
        case .basket: return Envelope(paper: Ink(0xB6A2DE), sun: Ink(0xD5C8EE), text: ink)
        case .sleeve: return Envelope(paper: Ink(0x1F5C45), sun: Ink(0x438268), text: white)
        case .crossbody: return Envelope(paper: Ink(0xF2B632), sun: Ink(0xF9D272), text: ink)
        case .bucket: return Envelope(paper: Ink(0xF19CB6), sun: Ink(0xF9C6D5), text: ink)
        case .gym: return Envelope(paper: Ink(0x2B3F87), sun: Ink(0x5167B0), text: white)
        case .barrel: return Envelope(paper: Ink(0xDE4F2C), sun: Ink(0xF0805F), text: white)
        }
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
            .background(fill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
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
            .background(on ? Theme.ink : Color.white.opacity(0.92), in: Circle())
    }
}

/// Choices in a row with a pill that slides to the chosen one.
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
                                RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.white)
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
        .background(Color(hex: 0xE8EBEB), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }
}

@MainActor enum Haptic {
    private static let select = UISelectionFeedbackGenerator()
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    static func tick() { select.selectionChanged(); select.prepare() }
    static func tap() { soft.impactOccurred(); soft.prepare() }
    static func done() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}
