import CoreGraphics

/// Decisions behind how the island moves: which spring a change gets, and the
/// smallest shape it may draw.
public enum IslandMotion {
    /// How much a presentation asks of the screen. Growing changes get the livelier spring.
    static func prominence(_ p: Presentation) -> Int {
        switch p {
        case .hidden, .tucked: 0
        case .idleNotch: 1
        case .compact: 2
        case .alert, .split: 3
        case .expanded: 4
        }
    }

    public static func grows(from old: Presentation, to new: Presentation) -> Bool {
        prominence(new) >= prominence(old)
    }

    /// On a notched Mac the island can't look smaller than the hardware notch, even while
    /// a spring undershoots on its way back: draw at least the notch.
    public static func drawnRect(_ r: CGRect, floor: CGRect?) -> CGRect {
        guard let floor else { return r }
        return r.union(floor)
    }

    public enum PillEnd: Sendable { case left, right }

    /// A corner pill coming out of nothing, as the iPhone Duo's island does: a dot appears where
    /// the pill's rounded end will be, inflates into a circle, then stretches into the pill while
    /// that end stays put. Played backwards it pulls in and shrinks away. `progress` runs 0…1 on a
    /// spring; it adds no overshoot of its own (the pill's spring already bounces), and below 0 there's nothing.
    public static func emerging(_ pill: CGRect, from end: PillEnd, progress: CGFloat) -> CGRect {
        let h = pill.height, w = pill.width
        let cap = CGPoint(x: end == .left ? pill.minX + h / 2 : pill.maxX - h / 2, y: pill.midY)
        let p = min(1, max(0, progress))
        let size = h * min(1, p / circlePhase)
        let length = size + max(0, w - h) * max(0, (p - stretchStart) / (1 - stretchStart))
        let x = end == .left ? cap.x - size / 2 : cap.x + size / 2 - length
        return CGRect(x: x, y: cap.y - size / 2, width: length, height: size)
    }

    /// The circle reaches full height at this progress.
    static let circlePhase: CGFloat = 0.45
    /// The pill starts stretching out of its circle here.
    static let stretchStart: CGFloat = 0.25
}

