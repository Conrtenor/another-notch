import CoreGraphics
import Testing
@testable import AnotherNotchCore

// A pill as it shows in the left corner: 188 × 30.
private let pill = CGRect(x: 10, y: 1000, width: 188, height: 30)
private let capLeft = CGPoint(x: 25, y: 1015)
private let capRight = CGPoint(x: 183, y: 1015)

@Test func emergeStartsAsAPointAtTheCap() {
    let r = IslandMotion.emerging(pill, from: .left, progress: 0)
    #expect(r.size == .zero)
    #expect(CGPoint(x: r.midX, y: r.midY) == capLeft)
}

@Test func emergeEndsAtThePill() {
    #expect(IslandMotion.emerging(pill, from: .left, progress: 1) == pill)
    #expect(IslandMotion.emerging(pill, from: .right, progress: 1) == pill)
}

@Test func emergeIsACircleFirst() {
    let r = IslandMotion.emerging(pill, from: .left, progress: 0.2)
    #expect(r.width > 0)
    #expect(r.width == r.height)
    #expect(CGPoint(x: r.midX, y: r.midY) == capLeft)
}

@Test func emergeStretchesAwayFromItsCap() {
    let l = IslandMotion.emerging(pill, from: .left, progress: 0.7)
    #expect(l.minX == pill.minX)
    #expect(l.midY == pill.midY)
    #expect(l.width > l.height && l.width < pill.width)
    let r = IslandMotion.emerging(pill, from: .right, progress: 0.7)
    #expect(r.maxX == pill.maxX)
    #expect(r.width == l.width)
}

@Test func emergeAddsNoOvershootOfItsOwn() {
    // The pill's own spring already bounces; the dot-to-pill growth must not add more.
    #expect(IslandMotion.emerging(pill, from: .left, progress: 1.1) == pill)
}

@Test func emergeUndershootIsNothing() {
    #expect(IslandMotion.emerging(pill, from: .right, progress: -0.1).size == .zero)
    #expect(CGPoint(x: IslandMotion.emerging(pill, from: .right, progress: 0).midX, y: 1015) == capRight)
}
