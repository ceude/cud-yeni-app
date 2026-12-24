import UIKit

/// Something that can be turned and looked at closely.
protocol Handled: AnyObject {
    func grab()
    func drag(_ dx: Float, _ dy: Float)
    func release(_ vx: Float, _ vy: Float)
    /// Two fingers have come down around this spot.
    func takeHold(at spot: CGPoint)
    /// They are now apart by `s`, and have gone from `a` to `b`.
    func pinch(_ s: Float, _ a: CGPoint, _ b: CGPoint, in size: CGSize)
    /// They have gone. `still`: one of them is still there.
    func letGo(still: Bool)
    func twice(at spot: CGPoint)
}

/// One finger turns, two bring nearer and move, two taps go close to a spot and back.
final class Hands: NSObject, UIGestureRecognizerDelegate {
    private let stage: any Handled
    private var pair: Set<ObjectIdentifier> = [], turning = false
    init(_ s: any Handled) { stage = s }

    func hold(_ v: UIView) {
        let turn = UIPanGestureRecognizer(target: self, action: #selector(turn(_:))); turn.maximumNumberOfTouches = 1
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:)))
        let slide = UIPanGestureRecognizer(target: self, action: #selector(slide(_:))); slide.minimumNumberOfTouches = 2; slide.maximumNumberOfTouches = 2
        let twice = UITapGestureRecognizer(target: self, action: #selector(twice(_:))); twice.numberOfTapsRequired = 2
        for g in [turn, pinch, slide, twice] { g.delegate = self; v.addGestureRecognizer(g) }
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { g.view === other.view }
    /// Fingers on the bag belong to the bag. The system closes a page that has grown out of a tile when one finger pulls it down; that has to wait here.
    /// The way back from the edge of the screen stays.
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        guard let mine = g.view, let outer = other.view, mine !== outer, mine.isDescendant(of: outer) else { return false }
        return !(other is UIScreenEdgePanGestureRecognizer) && (other is UIPanGestureRecognizer || Self.closes(other))
    }
    /// It also closes the page when two fingers come together on it, even if one of them rests on a button. Here two fingers size the bag.
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var at: UIView? = g.view?.superview
        while let v = at {
            for o in v.gestureRecognizers ?? [] where o.isEnabled && Self.closes(o) { o.isEnabled = false }
            at = v.superview
        }
        return true
    }
    private static func closes(_ g: UIGestureRecognizer) -> Bool { g.name?.hasSuffix("DismissPinch") == true }

    /// Keeps count of the two gestures that belong together; true while both fingers are down.
    private func held(_ g: UIGestureRecognizer) -> Bool {
        let id = ObjectIdentifier(g)
        switch g.state {
        case .began:
            if pair.isEmpty { stage.takeHold(at: g.location(in: g.view)) }
            pair.insert(id)
        case .changed: break
        default:
            if pair.remove(id) != nil, pair.isEmpty { stage.letGo(still: turning) }
            return false
        }
        return g.numberOfTouches > 1 && pair.contains(id)
    }

    @objc private func turn(_ g: UIPanGestureRecognizer) {
        turning = g.state == .began || g.state == .changed
        guard pair.isEmpty else { g.setTranslation(.zero, in: g.view); return }
        switch g.state {
        case .began: stage.grab()
        case .changed: let t = g.translation(in: g.view); g.setTranslation(.zero, in: g.view); stage.drag(Float(t.x), Float(t.y))
        default: let v = g.velocity(in: g.view); stage.release(Float(v.x), Float(v.y))
        }
    }
    @objc private func pinch(_ g: UIPinchGestureRecognizer) {
        if held(g), let v = g.view { let p = g.location(in: v); stage.pinch(Float(g.scale), p, p, in: v.bounds.size) }
        g.scale = 1
    }
    @objc private func slide(_ g: UIPanGestureRecognizer) {
        if held(g), let v = g.view { let p = g.location(in: v), t = g.translation(in: v); stage.pinch(1, CGPoint(x: p.x - t.x, y: p.y - t.y), p, in: v.bounds.size) }
        g.setTranslation(.zero, in: g.view)
    }
    @objc private func twice(_ g: UITapGestureRecognizer) { stage.twice(at: g.location(in: g.view)) }
}
