import CoreGraphics
import Testing
@testable import AnotherNotchCore

// Island end approximated by a circle of radius 18; bubble radius 14 (flush layout sizes).
private func neck(gap: CGFloat) -> LiquidNeck? {
    let r1: CGFloat = 18, r2: CGFloat = 14
    return LiquidNeck(from: CGPoint(x: 0, y: 20), radius: r1,
                      to: CGPoint(x: r1 + r2 + gap, y: 20), radius: r2)
}

@Test func noNeckAtRestGap() {
    #expect(neck(gap: 8) == nil)
}

@Test func noNeckWhenFarApart() {
    #expect(neck(gap: 40) == nil)
}

@Test func neckFormsWhenClose() {
    #expect(neck(gap: 3) != nil)
    #expect(neck(gap: -4) != nil) // overlapping, still budding
}

@Test func neckIsSymmetricAboutTheCenterLine() throws {
    let n = try #require(neck(gap: 2))
    #expect(abs((n.upperStart.y - 20) + (n.lowerStart.y - 20)) < 0.001)
    #expect(abs((n.upperEnd.y - 20) + (n.lowerEnd.y - 20)) < 0.001)
}

@Test func neckThinsAsTheGapGrows() throws {
    let near = try #require(neck(gap: 0))
    let far = try #require(neck(gap: 5))
    // The waist: the distance between the midpoints of the upper and lower curves.
    func mid(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint) -> CGFloat { (a.y + 3 * b.y + 3 * c.y + d.y) / 8 }
    let waist = { (n: LiquidNeck) in
        abs(mid(n.upperStart, n.upperStartHandle, n.upperEndHandle, n.upperEnd)
            - mid(n.lowerStart, n.lowerStartHandle, n.lowerEndHandle, n.lowerEnd))
    }
    #expect(waist(far) < waist(near))
}

@Test func noNeckWhenOneCircleIsInsideTheOther() {
    #expect(LiquidNeck(from: .zero, radius: 18, to: CGPoint(x: 2, y: 0), radius: 4) == nil)
    #expect(LiquidNeck(from: .zero, radius: 18, to: CGPoint(x: 30, y: 0), radius: 0) == nil)
}
