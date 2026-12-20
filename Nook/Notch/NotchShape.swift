import SwiftUI

/// Gerçek MacBook çentiği gibi üst köşelerinde içbükey "kulakları" olan şekil.
/// Çizim alanı genişliği = gövde + 2 * kulak.
struct NotchShape: InsettableShape {
    var ear: CGFloat
    var topRadius: CGFloat
    var bottomRadius: CGFloat
    var insetAmount: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(ear, .init(topRadius, bottomRadius)) }
        set {
            ear = newValue.first
            topRadius = newValue.second.first
            bottomRadius = newValue.second.second
        }
    }

    func inset(by amount: CGFloat) -> NotchShape {
        var s = self
        s.insetAmount += amount
        return s
    }

    func path(in rect: CGRect) -> Path {
        let e = max(0, ear)
        let b = CGRect(x: rect.minX + e, y: rect.minY, width: rect.width - 2 * e, height: rect.height)
            .insetBy(dx: insetAmount, dy: insetAmount)
        guard b.width > 0, b.height > 0 else { return Path() }

        let maxR = min(b.width, b.height) / 2
        let tr = min(max(0, topRadius - insetAmount), maxR)
        let br = min(max(0, bottomRadius - insetAmount), maxR)

        var p = Path()
        p.move(to: CGPoint(x: b.midX, y: b.minY))
        p.addArc(tangent1End: CGPoint(x: b.maxX, y: b.minY), tangent2End: CGPoint(x: b.maxX, y: b.maxY), radius: tr)
        p.addArc(tangent1End: CGPoint(x: b.maxX, y: b.maxY), tangent2End: CGPoint(x: b.minX, y: b.maxY), radius: br)
        p.addArc(tangent1End: CGPoint(x: b.minX, y: b.maxY), tangent2End: CGPoint(x: b.minX, y: b.minY), radius: br)
        p.addArc(tangent1End: CGPoint(x: b.minX, y: b.minY), tangent2End: CGPoint(x: b.maxX, y: b.minY), radius: tr)
        p.closeSubpath()

        // Kulaklar (sadece dış şekilde, iç dikiş çizgisinde değil)
        if e > 0.5 && insetAmount == 0 {
            let top = rect.minY
            p.move(to: CGPoint(x: b.minX - e, y: top))
            p.addQuadCurve(to: CGPoint(x: b.minX, y: top + e), control: CGPoint(x: b.minX, y: top))
            p.addLine(to: CGPoint(x: b.minX, y: top))
            p.closeSubpath()

            p.move(to: CGPoint(x: b.maxX + e, y: top))
            p.addQuadCurve(to: CGPoint(x: b.maxX, y: top + e), control: CGPoint(x: b.maxX, y: top))
            p.addLine(to: CGPoint(x: b.maxX, y: top))
            p.closeSubpath()
        }
        return p
    }
}
