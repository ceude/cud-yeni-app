import SwiftUI
import UIKit

/// The size control: a yellow measuring tape that runs under a sewing pin. It scrolls with the system's own
/// physics, clicks at every mark and always comes to rest on one.
struct TapePicker: UIViewRepresentable {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var units: Units
    var label: String
    /// Continuous position while moving, for the live preview.
    var moving: (Double) -> Void = { _ in }
    var ended: () -> Void = {}

    func makeUIView(context: Context) -> TapeView { TapeView() }
    func updateUIView(_ v: TapeView, context: Context) {
        v.picked = { value = $0 }; v.moving = moving; v.ended = ended
        v.accessibilityLabel = label
        v.set(value, range, units)
    }
    func sizeThatFits(_ p: ProposedViewSize, uiView: TapeView, context: Context) -> CGSize? { CGSize(width: p.width ?? 320, height: TapeView.height) }
}

final class TapeView: UIView, UIScrollViewDelegate {
    static let height: CGFloat = 104
    private static let band = CGRect(x: 0, y: 26, width: 0, height: 66)
    private static let perMM: CGFloat = 2.7

    var picked: (Double) -> Void = { _ in }
    var moving: (Double) -> Void = { _ in }
    var ended: () -> Void = {}
    private let scroll = UIScrollView(), strip = UIView(), pin = PinView(), shade = CAGradientLayer()
    private var range = 0.0...100.0, units = Units.cm, value = 0.0, laid = CGSize.zero, driving = false
    private let click = UISelectionFeedbackGenerator()

    override init(frame: CGRect) {
        super.init(frame: frame)
        scroll.showsHorizontalScrollIndicator = false
        scroll.delegate = self
        scroll.decelerationRate = .normal
        scroll.alwaysBounceHorizontal = true
        scroll.clipsToBounds = false
        clipsToBounds = true
        addSubview(scroll); scroll.addSubview(strip)
        shade.startPoint = CGPoint(x: 0, y: 0.5); shade.endPoint = CGPoint(x: 1, y: 0.5)
        let p = UIColor.white
        shade.colors = [p.cgColor, p.withAlphaComponent(0).cgColor, p.withAlphaComponent(0).cgColor, p.cgColor]
        shade.locations = [0, 0.13, 0.87, 1]
        layer.addSublayer(shade)
        addSubview(pin)
        isAccessibilityElement = true
        accessibilityTraits = .adjustable
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        scroll.addGestureRecognizer(tap)
    }
    required init?(coder: NSCoder) { fatalError() }

    private var first: Double { (range.lowerBound / units.tick - 1e-6).rounded(.up) * units.tick }
    private var last: Double { max(first, (range.upperBound / units.tick + 1e-6).rounded(.down) * units.tick) }

    func set(_ v: Double, _ r: ClosedRange<Double>, _ u: Units) {
        let fresh = r != range || u != units || laid != bounds.size
        range = r; units = u
        if fresh { laid = bounds.size; layOut() }
        if !driving, fresh || abs(v - value) > 0.01 {
            let glide = !fresh && window != nil
            value = v
            let x = offset(v)
            if glide {
                // a preset was tapped: the tape runs there
                driving = true
                UIView.animate(withDuration: 0.55, delay: 0, usingSpringWithDamping: 0.88, initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState]) { self.scroll.contentOffset.x = x } completion: { _ in self.driving = false }
            } else { driving = true; scroll.contentOffset.x = x; driving = false }
        }
        accessibilityValue = units.text(value)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if laid != bounds.size { laid = bounds.size; layOut(); driving = true; scroll.contentOffset.x = offset(value); driving = false }
    }

    private func offset(_ v: Double) -> CGFloat { CGFloat(min(max(v, first), last) - first) * Self.perMM - scroll.contentInset.left }
    private func reading(_ x: CGFloat) -> Double { first + Double((x + scroll.contentInset.left) / Self.perMM) }

    private func layOut() {
        guard bounds.width > 0 else { return }
        scroll.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height)
        scroll.contentInset = UIEdgeInsets(top: 0, left: bounds.width / 2, bottom: 0, right: bounds.width / 2)
        let len = CGFloat(last - first) * Self.perMM
        scroll.contentSize = CGSize(width: len, height: bounds.height)
        strip.frame = CGRect(x: 0, y: 0, width: len, height: bounds.height)
        strip.subviews.forEach { $0.removeFromSuperview() }
        // the tape runs past both ends under the edges of the screen
        let piece: CGFloat = 260, pad: CGFloat = bounds.width / 2 + 200
        var x = -pad
        while x < len + pad {
            let p = StripView(frame: CGRect(x: x, y: Self.band.minY, width: piece, height: Self.band.height))
            p.start = first + Double(x / Self.perMM); p.low = first; p.high = last; p.units = units; p.perMM = Self.perMM
            strip.addSubview(p)
            x += piece
        }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        shade.frame = bounds
        CATransaction.commit()
        pin.frame = CGRect(x: bounds.width / 2 - 12, y: 0, width: 24, height: bounds.height)
    }

    func scrollViewWillBeginDragging(_ s: UIScrollView) { driving = true; click.prepare() }
    func scrollViewDidScroll(_ s: UIScrollView) {
        guard driving, s.isTracking || s.isDragging || s.isDecelerating else { return }
        let raw = min(max(reading(s.contentOffset.x), first), last)
        let v = min(max(units.snap(raw), first), last)
        moving(raw)
        if abs(v - value) > 0.01 { value = v; click.selectionChanged(); click.prepare(); picked(v); accessibilityValue = units.text(v) }
    }
    func scrollViewWillEndDragging(_ s: UIScrollView, withVelocity v: CGPoint, targetContentOffset t: UnsafeMutablePointer<CGPoint>) {
        t.pointee.x = offset(units.snap(min(max(reading(t.pointee.x), first), last)))
    }
    func scrollViewDidEndDragging(_ s: UIScrollView, willDecelerate d: Bool) { if !d { rest() } }
    func scrollViewDidEndDecelerating(_ s: UIScrollView) { rest() }
    private func rest() { driving = false; moving(value); ended() }

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        let v = min(max(units.snap(reading(scroll.contentOffset.x + g.location(in: self).x - bounds.width / 2)), first), last)
        jump(v)
    }
    private func jump(_ v: Double) { set(v, range, units); click.selectionChanged(); picked(v); moving(v); ended() }
    override func accessibilityIncrement() { jump(min(value + units.tick, last)) }
    override func accessibilityDecrement() { jump(max(value - units.tick, first)) }
}

/// One stretch of printed tape.
private final class StripView: UIView {
    var start = 0.0, low = 0.0, high = 0.0, units = Units.cm, perMM: CGFloat = 1
    override init(frame: CGRect) { super.init(frame: frame); isOpaque = false; contentMode = .redraw; isUserInteractionEnabled = false }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ r: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        let h = bounds.height
        c.setFillColor(Ink(0xF7C52B).ui.cgColor); c.fill(bounds)
        c.setFillColor(UIColor(white: 1, alpha: 0.22).cgColor); c.fill(CGRect(x: 0, y: 0, width: bounds.width, height: 1.5))
        c.setFillColor(UIColor(red: 0.5, green: 0.3, blue: 0, alpha: 0.18).cgColor); c.fill(CGRect(x: 0, y: h - 2, width: bounds.width, height: 2))
        let whole = units == .cm ? 10.0 : 25.4, parts = units == .cm ? 10 : 8, fine = whole / Double(parts)
        let from = Int((start / fine).rounded(.down)) - parts, to = Int(((start + Double(bounds.width / perMM)) / fine).rounded(.up)) + parts
        for i in from...to where i >= 0 {
            let mm = Double(i) * fine, x = CGFloat(mm - start) * perMM, m = i % parts, on = mm >= low - 0.01 && mm <= high + 0.01
            let ink = Ink(0x20243A).ui.withAlphaComponent(on ? 1 : 0.22)
            let len: CGFloat = m == 0 ? 24 : (m == parts / 2 ? 17 : (units == .inch && m % 2 == 0 ? 12 : 8))
            c.setFillColor(ink.cgColor); c.fill(CGRect(x: x - (m == 0 ? 0.9 : 0.5), y: 0, width: m == 0 ? 1.8 : 1, height: len))
            guard m == 0, i > 0 else { continue }
            let n = i / parts, ten = units == .cm && n % 10 == 0
            let font = UIFont(name: "BagsmithDisplay-Regular", size: ten ? 23 : 16) ?? .boldSystemFont(ofSize: 16)
            let s = NSAttributedString(string: "\(n)", attributes: [.font: font, .foregroundColor: ten ? Ink(0xC8321F).ui.withAlphaComponent(on ? 1 : 0.3) : ink]), w = s.size()
            s.draw(at: CGPoint(x: x - w.width / 2, y: 27 + (h - 29 - w.height) / 2))
        }
    }
}

/// A dressmaker's pin holding the measurement.
private final class PinView: UIView {
    override init(frame: CGRect) { super.init(frame: frame); isOpaque = false; isUserInteractionEnabled = false; contentMode = .redraw }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ r: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        let x = bounds.midX
        c.setShadow(offset: CGSize(width: 2, height: 2), blur: 3, color: UIColor(white: 0, alpha: 0.3).cgColor)
        c.setFillColor(Ink(0x4A5063).ui.cgColor)
        c.move(to: CGPoint(x: x - 1.1, y: 14)); c.addLine(to: CGPoint(x: x + 1.1, y: 14)); c.addLine(to: CGPoint(x: x + 0.3, y: 62)); c.addLine(to: CGPoint(x: x - 0.3, y: 62)); c.closePath(); c.fillPath()
        c.setFillColor(Ink(0xD93A2B).ui.cgColor); c.fillEllipse(in: CGRect(x: x - 8, y: 2, width: 16, height: 16))
        c.setShadow(offset: .zero, blur: 0, color: nil)
        c.setFillColor(UIColor(white: 1, alpha: 0.6).cgColor); c.fillEllipse(in: CGRect(x: x - 4.5, y: 4.5, width: 5, height: 4))
    }
}
