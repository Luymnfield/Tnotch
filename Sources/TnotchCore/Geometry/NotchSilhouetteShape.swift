import SwiftUI

/// Continuous top-flush notch silhouette with concave outward top ears and smooth bottom corners,
/// or a floating capsule/squircle when detached from the top bezel.
public struct NotchSilhouetteShape: InsettableShape {
    public var topEarRadius: CGFloat
    public var bottomCornerRadius: CGFloat
    public var isTopFlush: Bool
    private var insetAmount: CGFloat = 0

    public init(
        topEarRadius: CGFloat = 11,
        bottomCornerRadius: CGFloat = 18,
        isTopFlush: Bool = true
    ) {
        self.topEarRadius = topEarRadius
        self.bottomCornerRadius = bottomCornerRadius
        self.isTopFlush = isTopFlush
    }

    public var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topEarRadius, bottomCornerRadius) }
        set {
            topEarRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    public func inset(by amount: CGFloat) -> NotchSilhouetteShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    public func path(in rect: CGRect) -> Path {
        let rRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard isTopFlush else {
            let r = min(max(2, bottomCornerRadius - insetAmount), min(rRect.width, rRect.height) / 2.0)
            return RoundedRectangle(cornerRadius: r, style: .continuous).path(in: rRect)
        }

        let w = rRect.width
        let h = rRect.height
        let ear = max(0, min(topEarRadius, min(w * 0.14, h * 0.45)))
        let br = max(4, min(bottomCornerRadius - insetAmount, min((w - ear * 2) / 2.0, max(4, h - ear))))

        var p = Path()
        p.move(to: CGPoint(x: rRect.minX, y: rRect.minY))
        p.addLine(to: CGPoint(x: rRect.maxX, y: rRect.minY))

        p.addQuadCurve(
            to: CGPoint(x: rRect.maxX - ear, y: rRect.minY + ear),
            control: CGPoint(x: rRect.maxX - ear, y: rRect.minY)
        )

        p.addLine(to: CGPoint(x: rRect.maxX - ear, y: rRect.maxY - br))

        p.addCurve(
            to: CGPoint(x: rRect.maxX - ear - br, y: rRect.maxY),
            control1: CGPoint(x: rRect.maxX - ear, y: rRect.maxY - br * 0.35),
            control2: CGPoint(x: rRect.maxX - ear - br * 0.35, y: rRect.maxY)
        )

        p.addLine(to: CGPoint(x: rRect.minX + ear + br, y: rRect.maxY))

        p.addCurve(
            to: CGPoint(x: rRect.minX + ear, y: rRect.maxY - br),
            control1: CGPoint(x: rRect.minX + ear + br * 0.35, y: rRect.maxY),
            control2: CGPoint(x: rRect.minX + ear, y: rRect.maxY - br * 0.35)
        )

        p.addLine(to: CGPoint(x: rRect.minX + ear, y: rRect.minY + ear))

        p.addQuadCurve(
            to: CGPoint(x: rRect.minX, y: rRect.minY),
            control: CGPoint(x: rRect.minX + ear, y: rRect.minY)
        )

        p.closeSubpath()
        return p
    }
}
