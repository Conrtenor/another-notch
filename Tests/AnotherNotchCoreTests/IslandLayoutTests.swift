import CoreGraphics
import Testing
@testable import AnotherNotchCore

private let flatNoNotch = ScreenInfo(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), safeTopInset: 0,
                                     auxLeft: nil, auxRight: nil, menuBarHeight: 24, cornerRadius: 10)
private let charge = Activity(kind: .charging, payload: .charging(percent: 50))

@Test func idleNotchMatchesHardwareNotch() {
    #expect(IslandLayout.frame(for: .idleNotch, origin: .topCenter, on: notched) == IslandGeometry.notchRect(notched))
}

@Test func compactOnNotchAddsWingsAndStaysFlushTop() {
    let w = 190 + 2 * IslandLayout.wing
    #expect(IslandLayout.frame(for: .compact(music), origin: .topCenter, on: notched)
            == CGRect(x: 756 - w / 2, y: 950 - IslandLayout.flushDrop, width: w, height: 32 + IslandLayout.flushDrop))
}

@Test func splitBubbleClearsTheScreenEdge() {
    let p = Presentation.split(main: charge, bubble: music)
    let main = IslandLayout.frame(for: p, origin: .topCenter, on: notched)
    let b = IslandLayout.bubbleFrame(for: p, origin: .topCenter, on: notched)!
    #expect(main.maxY == 982 && main.height == 32 + IslandLayout.flushDrop)
    // The bubble keeps the notch's height but sits flushDrop below the top edge.
    #expect(b.height == 32 && b.maxY == 982 - IslandLayout.flushDrop && b.minY == main.minY)
}

@Test func expandedOnNotchIsFlushTopAndCentered() {
    let s = IslandLayout.expandedSize
    #expect(IslandLayout.frame(for: .expanded(music), origin: .topCenter, on: notched)
            == CGRect(x: 756 - s.width / 2, y: 982 - s.height, width: s.width, height: s.height))
}

@Test(arguments: [Presentation.hidden, .tucked])
func hiddenAndTuckedCollapseToAnchor(p: Presentation) {
    let r = IslandLayout.frame(for: p, origin: .cornerLeft, on: flatNoNotch)
    #expect(r.size == .zero)
    #expect(r.origin == IslandGeometry.anchor(for: .cornerLeft, on: flatNoNotch))
}

@Test func cornerLeftPillSitsAGapInFromAnchor() {
    let a = IslandGeometry.anchor(for: .cornerLeft, on: flatNoNotch)
    let r = IslandLayout.frame(for: .alert(charge), origin: .cornerLeft, on: flatNoNotch)
    #expect(IslandLayout.cornerGap == 6)
    #expect(IslandLayout.cornerTopGap == 5) // the Apple logo's leaf starts ~7.8 pt down: keep it covered
    #expect(r.minX == a.x + IslandLayout.cornerGap && r.maxY == flatNoNotch.frame.maxY - IslandLayout.cornerTopGap)
}

@Test func cornerRightPillSitsAGapInFromAnchor() {
    let a = IslandGeometry.anchor(for: .cornerRight, on: flatNoNotch)
    let r = IslandLayout.frame(for: .alert(charge), origin: .cornerRight, on: flatNoNotch)
    #expect(r.maxX == a.x - IslandLayout.cornerGap && r.maxY == flatNoNotch.frame.maxY - IslandLayout.cornerTopGap)
}

@Test func topCenterWithoutNotchIsFlushTopCentered() {
    let r = IslandLayout.frame(for: .compact(music), origin: .topCenter, on: flatNoNotch)
    #expect(r.midX == 960 && r.maxY == 1080)
}

@Test func splitMainIsAlertAndBubbleSitsAfterIt() {
    let p = Presentation.split(main: charge, bubble: music)
    let main = IslandLayout.frame(for: p, origin: .topCenter, on: notched)
    #expect(main == IslandLayout.frame(for: .alert(charge), origin: .topCenter, on: notched))
    let b = IslandLayout.bubbleFrame(for: p, origin: .topCenter, on: notched)!
    #expect(b.minX == main.maxX + IslandLayout.bubbleGap && b.width == b.height && b.minY == main.minY)
}

@Test func splitBubbleGoesLeftForCornerRight() {
    let p = Presentation.split(main: charge, bubble: music)
    let main = IslandLayout.frame(for: p, origin: .cornerRight, on: flatNoNotch)
    let b = IslandLayout.bubbleFrame(for: p, origin: .cornerRight, on: flatNoNotch)!
    #expect(b.maxX == main.minX - IslandLayout.bubbleGap)
}

@Test func noBubbleOutsideSplit() {
    #expect(IslandLayout.bubbleFrame(for: .compact(music), origin: .topCenter, on: notched) == nil)
}
