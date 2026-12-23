import SwiftUI
import UIKit

/// Draws `Ink` pages with Core Graphics. One unit is a millimetre once the context is scaled.
enum InkPen {
    static let pt = 72.0 / 25.4

    private static func styled(_ s: String, _ size: Double, _ bold: Bool, _ ink: Ink, _ a: InkItem.Align, _ display: Bool) -> NSAttributedString {
        let p = NSMutableParagraphStyle()
        p.alignment = a == .left ? .natural : (a == .center ? .center : .right)
        p.lineHeightMultiple = 1.08
        let pts = CGFloat(size * pt)
        let font = display ? (UIFont(name: "BagsmithDisplay-Regular", size: pts) ?? .boldSystemFont(ofSize: pts)) : UIFont.systemFont(ofSize: pts, weight: bold ? .bold : .regular)
        return NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: ink.ui, .paragraphStyle: p])
    }

    static func height(_ s: String, _ size: Double, _ bold: Bool, _ width: Double) -> Double {
        let r = styled(s, size, bold, .black, .left, false).boundingRect(with: CGSize(width: width * pt, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        return Double(r.height.rounded(.up)) / pt
    }

    static func draw(_ items: [InkItem], in c: CGContext, images: [String: UIImage] = [:]) {
        for i in items { draw(i, c, images) }
    }

    private static func draw(_ item: InkItem, _ c: CGContext, _ images: [String: UIImage]) {
        switch item {
        case let .path(p, closed, fill, stroke, width, dash):
            guard p.count > 1 else { return }
            c.beginPath()
            c.addLines(between: p.map { CGPoint(x: $0.x, y: $0.y) })
            if closed { c.closePath() }
            if let f = fill { c.setFillColor(f.ui.cgColor) }
            if let s = stroke { c.setStrokeColor(s.ui.cgColor); c.setLineWidth(width); c.setLineJoin(.round); c.setLineDash(phase: 0, lengths: dash.map { CGFloat($0) }) }
            switch (fill, stroke) { case (nil, nil): break; case (_, nil): c.fillPath(); case (nil, _): c.strokePath(); default: c.drawPath(using: .fillStroke) }
        case let .text(t, at, size, bold, ink, align, width, angle, display):
            let s = styled(t, size, bold, ink, align, display)
            let need = s.boundingRect(with: CGSize(width: width.map { $0 * pt } ?? 10_000, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            let w = width.map { CGFloat($0 * pt) } ?? need.width.rounded(.up) + 1
            c.saveGState()
            c.translateBy(x: at.x, y: at.y)
            if angle != 0 { c.rotate(by: angle * .pi / 180) }
            c.scaleBy(x: 1 / pt, y: 1 / pt)
            UIGraphicsPushContext(c)
            s.draw(with: CGRect(x: align == .left ? 0 : (align == .center ? -w / 2 : -w), y: 0, width: w, height: need.height.rounded(.up) + 2), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            UIGraphicsPopContext()
            c.restoreGState()
        case let .image(n, b):
            guard let img = images[n] else { return }
            UIGraphicsPushContext(c)
            img.draw(in: CGRect(x: b.minX, y: b.minY, width: b.w, height: b.h))
            UIGraphicsPopContext()
        case let .clip(b, items):
            c.saveGState(); c.clip(to: CGRect(x: b.minX, y: b.minY, width: b.w, height: b.h))
            draw(items, in: c, images: images)
            c.restoreGState()
        }
    }

    static func pdf(_ pages: [InkPage], title: String, images: [String: UIImage]) -> Data {
        let f = UIGraphicsPDFRendererFormat()
        f.documentInfo = [kCGPDFContextTitle as String: title, kCGPDFContextCreator as String: "Bagsmith"]
        return UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842), format: f).pdfData { r in
            for p in pages {
                r.beginPage(withBounds: CGRect(x: 0, y: 0, width: p.w * pt, height: p.h * pt), pageInfo: [:])
                r.cgContext.scaleBy(x: pt, y: pt)
                draw(p.items, in: r.cgContext, images: images)
            }
        }
    }
}

/// A drawing in millimetres, fitted to the view.
struct InkView: View {
    var size: V2
    var items: [InkItem]
    var images: [String: UIImage] = [:]
    var body: some View {
        Canvas { g, s in
            g.withCGContext { c in
                let k = min(s.width / max(size.x, 1), s.height / max(size.y, 1))
                c.translateBy(x: (s.width - size.x * k) / 2, y: (s.height - size.y * k) / 2)
                c.scaleBy(x: k, y: k)
                InkPen.draw(items, in: c, images: images)
            }
        }
        .aspectRatio(size.x / max(size.y, 1), contentMode: .fit)
        .accessibilityHidden(true)
    }
}
