import SwiftUI
import UIKit

/// The moment after the purchase. Two heavy leather doors close over the offer and part again, and behind them, on a plinth in the light
/// of a shop window, stands the bag: the one just designed, turning towards its owner. Nothing hits, nothing flashes.
struct Doors: View {
    /// The leather, ready to be drawn.
    var leather: [UIImage]
    var stage: BagStage
    var safe: EdgeInsets
    var leave: () -> Void
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase
    @State private var clock = DoorsClock()
    @State private var rest = false
    @AccessibilityFocusState private var told: Bool

    var body: some View {
        GeometryReader { g in
            ZStack {
                window(g.size)
                TimelineView(.animation(minimumInterval: nil, paused: rest)) { c in
                    front(clock.tick(c.date, runs: phase == .active, still, stage) { rest = true }, g.size)
                }
            }
        }
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { told = true } }
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
    }

    /// Stays out of the timeline: the bag moves by itself.
    private func window(_ room: CGSize) -> some View {
        ZStack {
            RadialGradient(stops: [.init(color: Color(hex: 0xF7F4EF), location: 0), .init(color: Color(hex: 0xEFEAE2), location: 0.55), .init(color: Color(hex: 0xE2DACE), location: 1)],
                           center: UnitPoint(x: 0.5, y: 0.4), startRadius: 0, endRadius: room.height * 0.7)
            BagView(stage: stage).accessibilityHidden(true)
        }
        // the offer is still to be seen while the doors close
        .modifier(Unseen(clock: clock, still: still))
    }

    private func front(_ t: Double, _ room: CGSize) -> some View {
        let s = DoorsScore(), open: CGFloat = s.open(t), shut: CGFloat = s.part(s.close, t)
        let dark: Double = 0.42 * Double(1 - s.part(s.light, t))
        return ZStack {
            if !still && shut >= 1 { Color(hex: 0x2A1408).opacity(dark).allowsHitTesting(false) }
            words(t, s)
            if !still && open < 1 {
                door(false, open, shut, room)
                door(true, open, shut, room)
            }
        }
        .frame(width: room.width, height: room.height)
        .clipped()
    }

    private func words(_ t: Double, _ s: DoorsScore) -> some View {
        VStack(spacing: 0) {
            Text(loc("own.title")).font(.display(34, .largeTitle)).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader).accessibilityFocused($told)
                .modifier(Lands(k: lands(s, 0, t), way: 16))
            Text(loc("own.body", "\(Catalog.all.count)")).font(.body).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10).padding(.horizontal, 16)
                .modifier(Lands(k: lands(s, 1, t), way: 14))
            Spacer(minLength: 0)
            MainButton(title: loc("own.start"), icon: "arrow.right", action: leave)
                .modifier(Lands(k: lands(s, 2, t), way: 18))
        }
        .multilineTextAlignment(.center).foregroundStyle(Theme.ink)
        .padding(.horizontal, 24).padding(.top, max(safe.top, 20) + 32).padding(.bottom, max(safe.bottom, 10) + 10)
        .frame(maxWidth: 560)
    }
    private func lands(_ s: DoorsScore, _ i: Int, _ t: Double) -> CGFloat {
        still ? s.part((0.1, 0.6), t) : s.land(s.words + 0.22 * Double(i), 1.3, t)
    }

    /// A heavy panel that glides aside and turns a little on its way, with its shadow on the room behind.
    private func door(_ right: Bool, _ open: CGFloat, _ shut: CGFloat, _ room: CGSize) -> some View {
        let half: CGFloat = room.width / 2, side: CGFloat = right ? 1 : -1, high: CGFloat = room.height * 1.12
        let turn: Double = 16 * sin(Double(open) * Double.pi / 2)
        let away: CGFloat = (1 - shut) * (half + 42) + open * half * 1.19
        let i = right ? 1 : 0
        let picture: Image = leather.count == 2 ? Image(uiImage: leather[i]) : Image(right ? "DoorRight" : "DoorLeft")
        let fade: Double = 1 - Double(DoorsScore().part((0.55, 1), Double(open)))
        let near: UnitPoint = right ? .trailing : .leading, far: UnitPoint = right ? .leading : .trailing
        return picture.resizable().scaledToFill()
            .frame(width: half + 0.5, height: high, alignment: right ? .leading : .trailing).clipped()
            .overlay { Color(hex: 0x1B0D05).opacity(0.22 * Double(open)) }
            .overlay(alignment: right ? .leading : .trailing) {
                LinearGradient(stops: [.init(color: Color(hex: 0x261408, 0.5), location: 0), .init(color: Color(hex: 0x261408, 0.16), location: 0.35), .init(color: Color(hex: 0x261408, 0), location: 1)], startPoint: near, endPoint: far)
                    .frame(width: 120).offset(x: -side * 120).opacity(shut >= 1 && open <= 0 ? 0 : fade)
            }
            .rotation3DEffect(.degrees(right ? -turn : turn), axis: (x: 0, y: 1, z: 0), anchor: right ? .trailing : .leading, perspective: 0.66)
            .offset(x: side * (half / 2 + away))
            .accessibilityHidden(true)
    }
}

private extension Color { init(hex: UInt32, _ a: Double) { self = Color(hex: hex).opacity(a) } }

/// Comes up from a little below.
private struct Lands: ViewModifier {
    var k: CGFloat, way: CGFloat
    func body(content: Content) -> some View { content.opacity(Double(min(1, k * 1.1))).offset(y: (1 - k) * way) }
}

/// Hides the window until the doors stand before it.
private struct Unseen: ViewModifier {
    var clock: DoorsClock, still: Bool
    func body(content: Content) -> some View { content.opacity(clock.shut ? 1 : 0).animation(still ? .easeInOut(duration: 0.5) : nil, value: clock.shut) }
}

/// When everything happens, in seconds. The doors are heavy: they take their time to start and to settle.
struct DoorsScore {
    let close = (0.0, 1.0), swing = (1.35, 4.35), light = (1.35, 3.7), turn = 1.4, words = 3.0, end = 5.2
    func part(_ a: (Double, Double), _ t: Double) -> CGFloat {
        let x: Double = min(1, max(0, (t - a.0) / (a.1 - a.0)))
        return CGFloat(x * x * x * (x * (6 * x - 15) + 10))
    }
    func open(_ t: Double) -> CGFloat { CGFloat(1 - pow(1 - Double(part(swing, t)), 1.3)) }
    func land(_ from: Double, _ long: Double, _ t: Double) -> CGFloat {
        let x: Double = min(1, max(0, (t - from) / long))
        return CGFloat(1 - pow(1 - x, 3.2))
    }
}

/// Runs with the pictures that are really shown, and waits while Apple's own message lies on top.
@MainActor @Observable final class DoorsClock {
    private(set) var shut = false
    @ObservationIgnored private var t = 0.0
    @ObservationIgnored private var last: Date?
    @ObservationIgnored private var closed = false
    @ObservationIgnored private var turned = false
    @ObservationIgnored private var ended = false

    func tick(_ now: Date, runs: Bool, _ still: Bool, _ stage: BagStage, _ end: @escaping @MainActor () -> Void) -> Double {
        if let l = last, runs { t += min(1.0 / 30, max(0, now.timeIntervalSince(l))) }
        last = now
        let s = DoorsScore()
        var hold = false
        #if DEBUG
        if Demo.scene == "doors" { t = UserDefaults.standard.double(forKey: "at"); hold = true }
        #endif
        if !closed && (still || t >= s.close.1) { closed = true; later { self.shut = true } }
        if !turned && (still || t >= s.turn) {
            turned = true
            let at: Float = still ? 1 : (hold ? Float((t - s.turn) / 3.6) : 0)
            later { stage.enter(at: at, hold: hold, turns: !still); if !still && !hold { Haptic.tap() } }
        }
        if !ended && !hold && t >= (still ? 0.8 : s.end) { ended = true; later(end) }
        return t
    }
    private func later(_ f: @escaping @MainActor () -> Void) { DispatchQueue.main.async { f() } }
}
