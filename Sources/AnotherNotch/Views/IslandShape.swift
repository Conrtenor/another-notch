import AnotherNotchCore
import SwiftUI

/// The notch silhouette: flush with the top edge, small outward fillets at the top
/// corners (like the hardware notch), rounded bottom corners.
struct NotchShape: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set { topRadius = newValue.first; bottomRadius = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let t = min(topRadius, rect.width / 4, rect.height / 2)
        let b = min(bottomRadius, (rect.width - 2 * t) / 2, rect.height - t)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.minX + t, y: rect.minY + t), control: CGPoint(x: rect.minX + t, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + t, y: rect.maxY - b))
        p.addQuadCurve(to: CGPoint(x: rect.minX + t + b, y: rect.maxY), control: CGPoint(x: rect.minX + t, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - t - b, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - t, y: rect.maxY - b), control: CGPoint(x: rect.maxX - t, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - t, y: rect.minY + t))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.maxX - t, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

/// The island's outline, drawn inside the whole panel. Its rect and corner radius animate;
/// `floor` (the hardware notch, if any) is the least it ever draws, so a spring that
/// undershoots on the way back never makes the island look thinner than the real notch.
struct IslandOutline: Shape {
    var rect: CGRect
    var radius: CGFloat
    var flush: Bool
    var floor: CGRect?
    /// For a corner pill: 0 is hidden, 1 is the full pill (see `IslandMotion.emerging`).
    var emerge: CGFloat = 1
    /// The pill's rounded end it grows out of; nil for an island that hangs from the top.
    var end: IslandMotion.PillEnd?

    var animatableData: AnimatablePair<AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat>>, CGFloat> {
        get {
            AnimatablePair(AnimatablePair(AnimatablePair(rect.minX, rect.minY),
                                          AnimatablePair(AnimatablePair(rect.width, rect.height), radius)), emerge)
        }
        set {
            let v = newValue.first
            rect = CGRect(x: v.first.first, y: v.first.second,
                          width: max(0, v.second.first.first), height: max(0, v.second.first.second))
            radius = v.second.second
            emerge = newValue.second
        }
    }

    func path(in _: CGRect) -> Path {
        let shaped = end.map { IslandMotion.emerging(rect, from: $0, progress: emerge) } ?? rect
        let r = IslandMotion.drawnRect(shaped, floor: floor)
        guard r.width > 0, r.height > 0 else { return Path() }
        if flush {
            return NotchShape(topRadius: IslandStyle.notchTopRadius, bottomRadius: radius).path(in: r)
        }
        return RoundedRectangle(cornerRadius: min(radius, r.height / 2, r.width / 2), style: .continuous).path(in: r)
    }
}

/// The liquid bridge between the island and the split bubble: a neck that stretches as the
/// bubble moves away and snaps, and fills back in as it returns (see `LiquidNeck`). The
/// island's end counts as a circle as tall as the island. Drawn under the crisp island and
/// bubble, so only the neck in the gap ever shows. Plain geometry, nothing is blurred:
/// a blur-and-threshold version cost about 100 MB of render buffers while a bubble was out.
struct LiquidBridge: Shape {
    var island: CGRect
    var bubble: CGRect
    /// How far the island's solid edge sits inside its rect (a notch's top fillets flare out past it).
    var inset: CGFloat = 0

    var animatableData: AnimatablePair<AnimatablePair<CGPoint.AnimatableData, CGSize.AnimatableData>,
                                       AnimatablePair<CGPoint.AnimatableData, CGSize.AnimatableData>> {
        get {
            AnimatablePair(AnimatablePair(island.origin.animatableData, island.size.animatableData),
                           AnimatablePair(bubble.origin.animatableData, bubble.size.animatableData))
        }
        set {
            island = CGRect(origin: CGPoint(x: newValue.first.first.first, y: newValue.first.first.second),
                            size: CGSize(width: newValue.first.second.first, height: newValue.first.second.second))
            bubble = CGRect(origin: CGPoint(x: newValue.second.first.first, y: newValue.second.first.second),
                            size: CGSize(width: newValue.second.second.first, height: newValue.second.second.second))
        }
    }

    func path(in _: CGRect) -> Path {
        let r1 = island.height / 2, r2 = bubble.width / 2
        guard r2 > 0.5 else { return Path() } // no bubble, no neck
        let toRight = bubble.midX >= island.midX
        let end = CGPoint(x: toRight ? island.maxX - inset - r1 : island.minX + inset + r1, y: island.midY)
        // Breaks at 3/4 of the resting gap: a spring settling snaps to its end value, so a neck still
        // alive at rest would vanish in one frame.
        guard let n = LiquidNeck(from: end, radius: r1, to: CGPoint(x: bubble.midX, y: bubble.midY), radius: r2,
                                 reach: (IslandLayout.bubbleGap + inset) * 0.75)
        else { return Path() }
        var p = Path()
        p.move(to: n.upperStart)
        p.addCurve(to: n.upperEnd, control1: n.upperStartHandle, control2: n.upperEndHandle)
        p.addLine(to: n.lowerEnd)
        p.addCurve(to: n.lowerStart, control1: n.lowerEndHandle, control2: n.lowerStartHandle)
        p.closeSubpath()
        return p
    }
}

/// The island, the split bubble and the neck between them as one outline, for the key line.
struct IslandSilhouette: Shape {
    var island: IslandOutline
    var bubble: CGRect
    var neck: Bool

    var animatableData: AnimatablePair<IslandOutline.AnimatableData, AnimatablePair<CGPoint.AnimatableData, CGSize.AnimatableData>> {
        get { AnimatablePair(island.animatableData, AnimatablePair(bubble.origin.animatableData, bubble.size.animatableData)) }
        set {
            island.animatableData = newValue.first
            bubble = CGRect(origin: CGPoint(x: newValue.second.first.first, y: newValue.second.first.second),
                            size: CGSize(width: max(0, newValue.second.second.first), height: max(0, newValue.second.second.second)))
        }
    }

    func path(in rect: CGRect) -> Path {
        var shape = island.path(in: rect).cgPath
        if bubble.width > 0.5 { shape = shape.union(Path(ellipseIn: bubble).cgPath) }
        if neck {
            let bridge = LiquidBridge(island: island.rect, bubble: bubble, inset: island.flush ? IslandStyle.notchTopRadius : 0).path(in: rect)
            if !bridge.isEmpty { shape = shape.union(bridge.cgPath) }
        }
        return Path(shape)
    }
}
