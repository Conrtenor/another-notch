import SwiftUI

/// Every visual constant in one place, so the look can be tuned without hunting.
enum IslandStyle {
    /// Growing (expanding, an alert arriving): settles with only a trace of overshoot.
    static let grow = Animation.spring(duration: 0.5, bounce: 0.05)
    /// Shrinking back: calmer, settles almost without bouncing.
    static let shrink = Animation.spring(duration: 0.35, bounce: 0.08)
    /// A split ending, the bubble fusing back into the island: slow enough to see the merge.
    static let retreat = Animation.spring(duration: 0.55, bounce: 0)
    /// New content appears once the shape is past its overshoot; old content leaves at once.
    /// Apple's Mac island brings content in sooner (~0.17 s), but riding the overshoot makes the
    /// bounce read as too much, so we wait for the shape.
    static let contentIn = Animation.smooth(duration: 0.3).delay(0.12)
    static let contentOut = Animation.easeOut(duration: 0.12)

    /// Outward fillet at the top corners of the hardware notch.
    static let notchTopRadius: CGFloat = 6
    /// On a notch the key line fades in over this band below the screen's top edge, so it never
    /// draws along the edge or the top fillets, where it would clash with the real screen border.
    static let keyLineFadeStart: CGFloat = notchTopRadius + 2
    static let keyLineFadeEnd: CGFloat = 18
    /// Bottom corner radius of the hardware notch (measured on a 14" MacBook Pro).
    static let notchBottomRadius: CGFloat = 10
    static let expandedRadius: CGFloat = 28

    static let text = Color.white
    static let secondaryText = Color.white.opacity(0.6)
    static let charging = Color(red: 0.2, green: 0.84, blue: 0.29)
    static let focus = Color(red: 0.36, green: 0.35, blue: 0.84)

    static let label = Font.system(size: 13, weight: .semibold)
    static let title = Font.system(size: 14, weight: .semibold)
    static let subtitle = Font.system(size: 12, weight: .regular)

    /// Mouse down on the island: a quick squish, like touching the iPhone's island.
    static let press = Animation.spring(duration: 0.25, bounce: 0.15)
    static let pressedScale: CGFloat = 0.96
    /// Pointer over the compact island: a small lift that says it can be clicked.
    static let hoverScale: CGFloat = 1.03
    /// Reduce Motion: no bounce, no scale effects.
    static let reduced = Animation.smooth(duration: 0.3)
    /// A new track inside the same presentation.
    static let trackChange = Animation.smooth(duration: 0.35)
    /// Dark Mode key line around the island, tinted to what it shows (Apple HIG, Live Activities).
    static let keyLineWidth: CGFloat = 1
    /// One neutral color whatever the content, like the system keyline the Dynamic Island draws
    /// when a Live Activity sets no `keylineTint`: it marks the edge without drawing attention.
    static let keyLine = Color(white: 1, opacity: 0.14)
}
