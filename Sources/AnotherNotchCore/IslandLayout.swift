import CoreGraphics

/// Where the island is drawn, in screen coordinates, for each presentation.
public enum IslandLayout {
    /// Width added on each side of the notch for compact content (artwork, waveform).
    public static let wing: CGFloat = 44
    /// Width added on each side for alerts (label left, value right).
    public static let alertWing: CGFloat = 110
    public static let expandedSize = CGSize(width: 420, height: 190)
    /// Height of the island on displays without a notch.
    public static let pillHeight: CGFloat = 30
    /// Stand-in for the notch width on displays without one.
    public static let notchlessBaseWidth: CGFloat = 100
    public static let bubbleGap: CGFloat = 8
    /// Space between a corner pill and the screen's edges, as the iPhone Duo's island keeps.
    public static let cornerGap: CGFloat = 6
    /// Space above a corner pill, from the screen's top edge: small enough that a left pill
    /// covers all of the Apple logo, leaf included.
    public static let cornerTopGap: CGFloat = 5
    /// How far a flush island hangs below the notch when it shows something, so content and
    /// the split bubble sit clear of the screen's top edge instead of scraping it.
    public static let flushDrop: CGFloat = 4

    /// True when the island hangs flush from the top edge like a notch.
    public static func isFlush(origin: IslandOrigin, on s: ScreenInfo) -> Bool {
        s.hasNotch || origin == .topCenter
    }

    public static func size(for p: Presentation, on s: ScreenInfo) -> CGSize {
        let notch = IslandGeometry.notchRect(s)?.size
        let base = notch?.width ?? notchlessBaseWidth
        let h = notch?.height ?? pillHeight
        switch p {
        case .hidden, .tucked: return .zero
        case .idleNotch: return notch ?? .zero
        case .compact: return CGSize(width: base + 2 * wing, height: h)
        case .alert, .split: return CGSize(width: base + 2 * alertWing, height: h)
        case .expanded:
            return CGSize(width: max(expandedSize.width, base + 2 * wing), height: max(expandedSize.height, h))
        }
    }

    /// The main island's frame. Zero-sized presentations sit exactly on the anchor, so the
    /// island grows out of (and shrinks back into) its origin.
    public static func frame(for p: Presentation, origin: IslandOrigin, on s: ScreenInfo) -> CGRect {
        let a = IslandGeometry.anchor(for: origin, on: s)
        let size = size(for: p, on: s)
        if size == .zero { return CGRect(origin: a, size: .zero) }
        if isFlush(origin: origin, on: s) {
            let h = size.height + drop(for: p)
            return CGRect(x: a.x - size.width / 2, y: s.frame.maxY - h, width: size.width, height: h)
        }
        let g = cornerGap
        let y = s.frame.maxY - cornerTopGap - size.height
        switch origin {
        case .cornerLeft:
            return CGRect(x: a.x + g, y: y, width: size.width, height: size.height)
        case .cornerRight, .topCenter:
            return CGRect(x: a.x - g - size.width, y: y, width: size.width, height: size.height)
        }
    }

    /// Extra height a flush island gets below the notch for this presentation.
    public static func drop(for p: Presentation) -> CGFloat {
        switch p {
        case .compact, .alert, .split: flushDrop
        default: 0
        }
    }

    /// The small second bubble shown in the split state, or nil.
    public static func bubbleFrame(for p: Presentation, origin: IslandOrigin, on s: ScreenInfo) -> CGRect? {
        guard case .split = p else { return nil }
        let main = frame(for: p, origin: origin, on: s)
        let d = main.height - (isFlush(origin: origin, on: s) ? drop(for: p) : 0)
        let x = (origin == .cornerRight && !s.hasNotch) ? main.minX - bubbleGap - d : main.maxX + bubbleGap
        return CGRect(x: x, y: main.minY, width: d, height: d) // bottoms line up
    }

    /// The region the island can ever occupy for this screen and origin, used to size the window.
    public static func maxBounds(origin: IslandOrigin, on s: ScreenInfo) -> CGRect {
        let probe = Activity(kind: .charging, payload: .charging(percent: 0))
        let split = Presentation.split(main: probe, bubble: probe)
        var r = frame(for: .expanded(probe), origin: origin, on: s)
            .union(frame(for: split, origin: origin, on: s))
        if let b = bubbleFrame(for: split, origin: origin, on: s) { r = r.union(b) }
        return r.union(frame(for: .hidden, origin: origin, on: s))
    }
}
