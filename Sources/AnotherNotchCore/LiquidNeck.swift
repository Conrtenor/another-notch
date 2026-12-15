import CoreGraphics
import Foundation

/// The liquid neck between two circles as they part or meet (the "metaball" curve):
/// two curves that leave the first circle and reach the second, pinched in the middle.
/// It thins as the circles move apart and is gone past `reach`, so the bubble seems to
/// stretch off the island and snap free. Pure geometry: drawing it costs one path.
public struct LiquidNeck: Equatable, Sendable {
    public var upperStart: CGPoint, upperStartHandle: CGPoint
    public var upperEndHandle: CGPoint, upperEnd: CGPoint
    public var lowerEnd: CGPoint, lowerEndHandle: CGPoint
    public var lowerStartHandle: CGPoint, lowerStart: CGPoint

    /// How far apart (edge to edge) the circles can be before the neck snaps.
    public static let reach: CGFloat = 6
    /// How far the neck clings along each circle: 0 hugs the centre line, 1 the full spread.
    static let spread: CGFloat = 0.7
    static let handleSize: CGFloat = 2.4

    public init?(from c1: CGPoint, radius r1: CGFloat, to c2: CGPoint, radius r2: CGFloat,
                 reach: CGFloat = LiquidNeck.reach) {
        let d = hypot(c2.x - c1.x, c2.y - c1.y)
        guard r1 > 0, r2 > 0, d > abs(r1 - r2), d < r1 + r2 + reach else { return nil }

        var u1: CGFloat = 0, u2: CGFloat = 0
        if d < r1 + r2 { // overlapping: start the curves where the circles cross
            u1 = acos((r1 * r1 + d * d - r2 * r2) / (2 * r1 * d))
            u2 = acos((r2 * r2 + d * d - r1 * r1) / (2 * r2 * d))
        }
        // Viscous: full at first, then a smooth pinch that tapers to nothing at `reach` (smoothstep, so
        // there is no last-frame drop).
        let parting = d < r1 + r2 ? 0 : min(1, (d - r1 - r2) / reach)
        let v = Self.spread * (1 - parting * parting * (3 - 2 * parting))
        let between = atan2(c2.y - c1.y, c2.x - c1.x)
        let maxSpread = acos((r1 - r2) / d)
        let a1 = between + u1 + (maxSpread - u1) * v
        let a2 = between - u1 - (maxSpread - u1) * v
        let a3 = between + .pi - u2 - (.pi - u2 - maxSpread) * v
        let a4 = between - .pi + u2 + (.pi - u2 - maxSpread) * v

        func on(_ c: CGPoint, _ r: CGFloat, _ a: CGFloat) -> CGPoint { CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a)) }
        let p1 = on(c1, r1, a1), p2 = on(c1, r1, a2), p3 = on(c2, r2, a3), p4 = on(c2, r2, a4)

        // Handles shorten as the circles part, which is what pinches the waist.
        let total = r1 + r2
        let k = min(v * Self.handleSize, hypot(p3.x - p1.x, p3.y - p1.y) / total) * min(1, d * 2 / total)
        let h1 = on(p1, r1 * k, a1 - .pi / 2), h2 = on(p2, r1 * k, a2 + .pi / 2)
        let h3 = on(p3, r2 * k, a3 + .pi / 2), h4 = on(p4, r2 * k, a4 - .pi / 2)

        upperStart = p1; upperStartHandle = h1; upperEndHandle = h3; upperEnd = p3
        lowerEnd = p4; lowerEndHandle = h4; lowerStartHandle = h2; lowerStart = p2
    }
}
