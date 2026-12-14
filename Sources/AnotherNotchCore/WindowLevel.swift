import CoreGraphics

/// Picks the island's window level. Normally just above the menu bar; but some apps lay their own
/// small window over the notch (to paint it black, say), which would take every click meant for the
/// island there. Then the island goes just above that window. Full-screen windows (a screen saver)
/// never count: the island must not float over them.
public enum WindowLevel {
    public struct Window: Equatable, Sendable {
        public var layer: Int
        /// In the window list's top-left coordinates.
        public var bounds: CGRect
        public var ownedByUs: Bool
        public init(layer: Int, bounds: CGRect, ownedByUs: Bool) {
            self.layer = layer
            self.bounds = bounds
            self.ownedByUs = ownedByUs
        }
    }

    /// Taller than this, a window is a screen, not a strip over the notch.
    static let maxCoverHeight: CGFloat = 100

    public static func level(base: Int, island: CGRect, windows: [Window]) -> Int {
        let covers = windows.filter {
            !$0.ownedByUs && $0.layer >= base && $0.bounds.height <= maxCoverHeight && $0.bounds.intersects(island)
        }
        return max(base, (covers.map(\.layer).max() ?? base - 1) + 1)
    }
}
