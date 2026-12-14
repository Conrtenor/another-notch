import CoreGraphics
import Testing
@testable import AnotherNotchCore

let notched = ScreenInfo(
    frame: CGRect(x: 0, y: 0, width: 1512, height: 982), safeTopInset: 32,
    auxLeft: CGRect(x: 0, y: 950, width: 661, height: 32),
    auxRight: CGRect(x: 851, y: 950, width: 661, height: 32),
    menuBarHeight: 32, cornerRadius: 10)

let flat = ScreenInfo(
    frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), safeTopInset: 0,
    auxLeft: nil, auxRight: nil, menuBarHeight: 24, cornerRadius: 10)

@Test func notchRectSpansGapBetweenAuxAreas() {
    #expect(IslandGeometry.notchRect(notched) == CGRect(x: 661, y: 950, width: 190, height: 32))
}

@Test func noNotchWithoutAuxAreas() {
    var s = notched; s.auxLeft = nil; s.auxRight = nil; s.safeTopInset = 0
    #expect(IslandGeometry.notchRect(s) == nil)
}

@Test func topCenterAnchorIsTopMiddle() {
    #expect(IslandGeometry.anchor(for: .topCenter, on: flat) == CGPoint(x: 960, y: 1080))
}

@Test func cornerLeftAnchorIsArcMidpoint() {
    let p = IslandGeometry.anchor(for: .cornerLeft, on: notchless(notched))
    #expect(abs(p.x - 2.9289) < 0.001 && abs(p.y - 979.0711) < 0.001)
}

@Test func cornerRightMirrorsCornerLeft() {
    let p = IslandGeometry.anchor(for: .cornerRight, on: notchless(notched))
    #expect(abs(p.x - (1512 - 2.9289)) < 0.001 && abs(p.y - 979.0711) < 0.001)
}

@Test(arguments: IslandOrigin.allCases)
func notchedScreenAnchorsAtNotchTopCenter(origin: IslandOrigin) {
    #expect(IslandGeometry.anchor(for: origin, on: notched) == CGPoint(x: 756, y: 982))
}

@Test func geometryFollowsScreenChange() {
    var s = notched
    s.frame.origin.x = 1920; s.auxLeft!.origin.x += 1920; s.auxRight!.origin.x += 1920
    #expect(IslandGeometry.notchRect(s)?.minX == 2581)
}

func notchless(_ s: ScreenInfo) -> ScreenInfo {
    var s = s; s.auxLeft = nil; s.auxRight = nil; s.safeTopInset = 0; return s
}

@Test func cornerOnANotchedScreenIgnoresTheNotch() {
    #expect(notched.forOrigin(.cornerLeft).hasNotch == false)
    #expect(notched.forOrigin(.cornerRight).hasNotch == false)
    #expect(notched.forOrigin(.topCenter) == notched)
}
