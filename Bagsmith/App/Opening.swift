import SwiftUI
import UIKit

/// Stands between the opening and the first page: when the page may show itself, and where it keeps its name.
@MainActor @Observable final class Curtain {
    /// The name on the page below, on the screen, and the size it is set in.
    @ObservationIgnored var place = CGRect.zero
    @ObservationIgnored var size: CGFloat = 25
    private(set) var up = false
    private(set) var over = false
    /// The whole ceremony the first time, a short greeting after that.
    let full: Bool

    init() {
        var whole = !UserDefaults.standard.bool(forKey: "opened")
        #if DEBUG
        if Demo.scene == "opening" { whole = !UserDefaults.standard.bool(forKey: "short") } else if Demo.on { whole = false; up = true; over = true }
        #endif
        full = whole
        // nothing else is drawn while the bag is being sewn
        if whole { Gallery.queue.suspend() }
    }
    func lift() {
        if up { return }
        up = true
        if full { Gallery.queue.resume(); UserDefaults.standard.set(true, forKey: "opened") }
    }
    func end() { lift(); over = true }
}

/// The page comes up behind the opening, one part after the other.
private struct Rise: ViewModifier {
    var n: Int
    @Environment(Curtain.self) private var curtain
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.opacity(curtain.up ? 1 : 0).offset(y: curtain.up || still ? 0 : 46)
            .animation(.spring(response: 1.2, dampingFraction: 1).delay(0.1 * Double(n)), value: curtain.up)
    }
}
extension View { func rises(_ n: Int) -> some View { modifier(Rise(n: n)) } }

/// A needle sews a bag, leather with the initial in it appears between the stitches and the name lands below. Both stand together for a
/// moment and glide to their place on the page as one, while the leather fades back to the stitches. Nothing hits, nothing flashes.
struct Opening: View {
    @Environment(Curtain.self) private var curtain
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var clock = OpeningClock()

    var body: some View {
        GeometryReader { g in
            let corner = g.frame(in: .global).origin
            TimelineView(.animation) { c in
                picture(clock.tick(c.date, curtain, still), g.size, corner)
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { clock.skip(curtain) }
        .accessibilityHidden(true)
    }

    private func picture(_ t: Double, _ room: CGSize, _ corner: CGPoint) -> some View {
        let s = OpeningScore(curtain.full)
        let z = curtain.size, p = curtain.place.offsetBy(dx: -corner.x, dy: -corner.y)
        let home: CGRect = p.width < 1 ? CGRect(x: room.width / 2 - Letters.wide * z / 2, y: 70, width: Letters.wide * z, height: (Wordmark.emblem + Wordmark.gap + Letters.tall) * z) : p

        // the emblem: large in the middle, coming closer all the time, then up to its place
        let go: CGFloat = still ? 1 : s.fly(t), near: CGFloat = still ? 1 : 1.14 - 0.14 * s.part(s.lean, t)
        let big: CGFloat = min(room.width * (curtain.full ? 0.5 : 0.34), 230) * near, small: CGFloat = z * Wordmark.emblem
        let from = CGPoint(x: room.width / 2, y: room.height * 0.46), to = CGPoint(x: home.midX, y: home.minY + small / 2)
        let side: CGFloat = big + (small - big) * go
        let at = CGPoint(x: from.x + (to.x - from.x) * go, y: from.y + (to.y - from.y) * go)
        let veil: CGFloat = still ? 1 - CGFloat(min(1, t / 0.35)) : 1 - s.part((s.move.0 + 0.2, s.move.0 + (s.move.1 - s.move.0) * 0.85), t)

        return ZStack(alignment: .topLeading) {
            Theme.page.opacity(veil)
            // the light of a workbench
            RadialGradient(colors: [Theme.tile, Theme.page.opacity(0)], center: UnitPoint(x: 0.5, y: 0.47), startRadius: 0, endRadius: room.width * 0.75)
                .opacity(still ? 0 : s.part((0, 0.5), t) * veil)
            emblem(t, s, side, go).position(at)
            name(t, s, z)
                .frame(width: Letters.wide * z, height: Letters.tall * z)
                // follows close under the bag until both have arrived
                .position(x: home.midX, y: home.maxY - Letters.tall * z / 2 + (still ? 0 : (curtain.full ? 20 : 8) * (1 - go)) + max(0, at.y + side * 0.47 - to.y - small * 0.47))
        }
        .frame(width: room.width, height: room.height)
    }

    private func emblem(_ t: Double, _ s: OpeningScore, _ side: CGFloat, _ go: CGFloat) -> some View {
        let sewn: CGFloat = still ? 1 : s.part(s.sew, t), tilt: Double = still ? 0 : Double(1 - s.part(s.lean, t))
        let off: CGFloat = min(1, max(0, (go - 0.3) / 0.62))
        return ZStack {
            BagStitches(sewn: sewn).fill(Theme.thread)
            if curtain.full && !still && off < 1 && t > s.hide.0 {
                // larger than the emblem because of its shadow, but it must not make the stitches larger too
                Image("EmblemStamped").resizable().frame(width: side / 0.74, height: side / 0.74).frame(width: side, height: side)
                    .offset(y: side * 0.005).opacity(s.part(s.hide, t) * (1 - off * off * (3 - 2 * off)))
            }
            if !still { needle(t, s, side) }
        }
        .frame(width: side, height: side)
        .rotationEffect(.degrees(-10 * tilt))
        .rotation3DEffect(.degrees(46 * tilt), axis: (x: 1, y: 0.18, z: 0), perspective: 0.55)
    }

    /// Every letter comes from a little below and outside, out of focus, and lands sharp.
    private func name(_ t: Double, _ s: OpeningScore, _ z: CGFloat) -> some View {
        ZStack {
            ForEach(0..<Letters.count, id: \.self) { i in
                let k: CGFloat = still ? 1 : s.land(i, t), away: CGFloat = 1 - k
                Letters(only: i).fill(Theme.ink)
                    .blur(radius: away * 6)
                    .opacity(min(1, k * 1.4))
                    .offset(x: (CGFloat(i) - 3.5) * z * 0.3 * away, y: z * 0.55 * away)
            }
        }
    }

    /// Drawn several times along the way it has just come, as a shutter would see it.
    @ViewBuilder private func needle(_ t: Double, _ s: OpeningScore, _ side: CGFloat) -> some View {
        let sewn: CGFloat = s.part(s.sew, t), shown: CGFloat = min(1, sewn / 0.03) * min(1, (1 - sewn) / 0.03), k: CGFloat = side / 100
        if shown > 0.001 {
            let h = Emblem.head(sewn), n = Emblem.stitches.count, last = Emblem.stitches[min(n - 1, max(0, Int(sewn * CGFloat(n)) - 1))]
            Path { q in
                q.move(to: CGPoint(x: last.at.x * k, y: last.at.y * k)); q.addLine(to: CGPoint(x: h.at.x * k, y: h.at.y * k))
            }
            .stroke(Theme.thread, style: StrokeStyle(lineWidth: 0.9 * k, lineCap: .round)).opacity(shown)
            ForEach(0..<6, id: \.self) { i in
                let g = Emblem.head(s.part(s.sew, t - Double(i) * 0.0035)), long: CGFloat = side * 0.26
                Needle().fill(LinearGradient(colors: [Color(hex: 0xD6D1C8), Color(hex: 0x5F5A53)], startPoint: .top, endPoint: .bottom), style: FillStyle(eoFill: true))
                    .frame(width: long, height: long * 0.08)
                    .offset(x: long * 0.45)
                    .rotationEffect(.radians(Double(g.turn)))
                    .offset(x: (g.at.x - 50) * k, y: (g.at.y - 50) * k)
                    .opacity(shown * (i == 0 ? 0.85 : 0.26 - 0.04 * CGFloat(i)))
            }
        }
    }
}

/// A sewing needle lying to the right: eye first, point last.
private struct Needle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let h: CGFloat = r.height / 2, y: CGFloat = r.midY
        p.move(to: CGPoint(x: r.minX + h, y: y - h))
        p.addCurve(to: CGPoint(x: r.maxX, y: y), control1: CGPoint(x: r.minX + r.width * 0.45, y: y - h), control2: CGPoint(x: r.minX + r.width * 0.8, y: y - h * 0.5))
        p.addCurve(to: CGPoint(x: r.minX + h, y: y + h), control1: CGPoint(x: r.minX + r.width * 0.8, y: y + h * 0.5), control2: CGPoint(x: r.minX + r.width * 0.45, y: y + h))
        p.addArc(center: CGPoint(x: r.minX + h, y: y), radius: h, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        p.addRoundedRect(in: CGRect(x: r.minX + h * 0.8, y: y - h * 0.36, width: h * 3.4, height: h * 0.72), cornerSize: CGSize(width: h * 0.36, height: h * 0.36))
        return p
    }
}

/// When everything happens, in seconds. Sewn briskly, then a moment for the name, then an unhurried way to the page.
struct OpeningScore {
    var sew: (Double, Double), lean: (Double, Double), hide: (Double, Double), move: (Double, Double), name: Double, step: Double, landing: Double
    /// The page starts to rise when the way is clear.
    var lift: Double { move.0 + (move.1 - move.0) * 0.52 }
    init(_ full: Bool) {
        if full {
            sew = (0.05, 1.1); lean = (0, 1.45); hide = (0.8, 1.6); move = (2.0, 3.6); name = 1.25; step = 0.05; landing = 0.85
        } else {
            sew = (0.02, 0.75); lean = (0, 0.9); hide = (9, 9); move = (0.8, 1.9); name = 0.4; step = 0.03; landing = 0.6
        }
    }
    func part(_ a: (Double, Double), _ t: Double) -> CGFloat {
        let x: Double = min(1, max(0, (t - a.0) / max(0.001, a.1 - a.0)))
        return CGFloat(x * x * x * (x * (6 * x - 15) + 10))
    }
    /// Gets going gently and takes its time to settle.
    func fly(_ t: Double) -> CGFloat {
        let x: Double = min(1, max(0, (t - move.0) / (move.1 - move.0))), a: Double = x * x * (3 - 2 * x)
        return CGFloat(1 - pow(1 - a, 1.22))
    }
    func land(_ i: Int, _ t: Double) -> CGFloat {
        let from: Double = name + step * Double(i), x: Double = min(1, max(0, (t - from) / landing))
        return CGFloat(1 - pow(1 - x, 3.2))
    }
}

/// Runs with the pictures that are really shown, so a busy moment at launch makes the opening wait instead of jump.
@MainActor final class OpeningClock {
    private var t = 0.0, last: Date?, lifted = false, ended = false

    func tick(_ now: Date, _ c: Curtain, _ still: Bool) -> Double {
        let s = OpeningScore(c.full)
        if let l = last { t += min(1.0 / 30, max(0, now.timeIntervalSince(l))) }
        last = now
        #if DEBUG
        if Demo.scene == "opening" { t = UserDefaults.standard.double(forKey: "at") }
        #endif
        if !lifted && (still || t > s.lift) { lifted = true; after(0) { c.lift() } }
        if !ended && t >= (still ? 0.4 : s.move.1 + 0.04) { ended = true; after(0) { c.end() } }
        return t
    }
    func skip(_ c: Curtain) { let s = OpeningScore(c.full); if t < s.move.0 { t = s.move.0 } }
    private func after(_ d: Double, _ f: @escaping @MainActor () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + max(0, d)) { f() } }
}
