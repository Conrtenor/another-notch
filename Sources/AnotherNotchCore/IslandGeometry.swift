import CoreGraphics

/// Where the island lives: the notch (or the top center on a display without one), or a
/// top corner, where it hides until needed like the iPhone Duo's.
public enum IslandOrigin: String, Codable, CaseIterable, Sendable {
    case topCenter, cornerLeft, cornerRight

    /// The notch where there is one, the left corner otherwise.
    public static func preferred(hasNotch: Bool) -> IslandOrigin { hasNotch ? .topCenter : .cornerLeft }
}

/// The facts about a display the island needs, in AppKit coordinates (origin bottom-left).
public struct ScreenInfo: Equatable, Sendable {
    public var frame: CGRect
    public var safeTopInset: CGFloat
    public var auxLeft: CGRect?
    public var auxRight: CGRect?
    public var menuBarHeight: CGFloat
    public var cornerRadius: CGFloat

    public init(frame: CGRect, safeTopInset: CGFloat, auxLeft: CGRect?, auxRight: CGRect?,
                menuBarHeight: CGFloat, cornerRadius: CGFloat) {
        self.frame = frame
        self.safeTopInset = safeTopInset
        self.auxLeft = auxLeft
        self.auxRight = auxRight
        self.menuBarHeight = menuBarHeight
        self.cornerRadius = cornerRadius
    }

    public var hasNotch: Bool { IslandGeometry.notchRect(self) != nil }

    /// The display as the island sees it: a corner island ignores the notch, so it behaves
    /// exactly as on a display without one.
    public func forOrigin(_ origin: IslandOrigin) -> ScreenInfo {
        guard origin != .topCenter else { return self }
        var s = self
        s.auxLeft = nil
        s.auxRight = nil
        s.safeTopInset = 0
        return s
    }
}

public enum IslandGeometry {
    /// The hardware notch's rectangle, or nil when the display has none.
    public static func notchRect(_ s: ScreenInfo) -> CGRect? {
        guard s.safeTopInset > 0, let l = s.auxLeft, let r = s.auxRight, r.minX > l.maxX else { return nil }
        return CGRect(x: l.maxX, y: s.frame.maxY - s.safeTopInset, width: r.minX - l.maxX, height: s.safeTopInset)
    }

    /// The point the island grows out of and stays anchored to.
    public static func anchor(for origin: IslandOrigin, on s: ScreenInfo) -> CGPoint {
        if let notch = notchRect(s) {
            return CGPoint(x: notch.midX, y: s.frame.maxY)
        }
        let inset = s.cornerRadius * (1 - 2.0.squareRoot() / 2)
        switch origin {
        case .topCenter:
            return CGPoint(x: s.frame.midX, y: s.frame.maxY)
        case .cornerLeft:
            return CGPoint(x: s.frame.minX + inset, y: s.frame.maxY - inset)
        case .cornerRight:
            return CGPoint(x: s.frame.maxX - inset, y: s.frame.maxY - inset)
        }
    }
}
