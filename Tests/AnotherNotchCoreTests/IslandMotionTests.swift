import CoreGraphics
import Testing
@testable import AnotherNotchCore

private let song = Activity(kind: .nowPlaying, payload: .nowPlaying(NowPlayingInfo(
    title: "T", artist: "A", artwork: nil, isPlaying: true, duration: 10, elapsed: 1, bundleID: nil)))
private let power = Activity(kind: .charging, payload: .charging(percent: 50))

@Test func expandingAndAlertingCountAsGrowing() {
    #expect(IslandMotion.grows(from: .compact(song), to: .expanded(song)))
    #expect(IslandMotion.grows(from: .idleNotch, to: .alert(power)))
    #expect(IslandMotion.grows(from: .idleNotch, to: .compact(song)))
    #expect(IslandMotion.grows(from: .compact(song), to: .split(main: power, bubble: song)))
}

@Test func collapsingCountsAsShrinking() {
    #expect(!IslandMotion.grows(from: .expanded(song), to: .compact(song)))
    #expect(!IslandMotion.grows(from: .alert(power), to: .idleNotch))
    #expect(!IslandMotion.grows(from: .compact(song), to: .tucked))
}

@Test func drawnRectNeverSmallerThanHardwareNotch() {
    let notch = CGRect(x: 100, y: 0, width: 180, height: 32)
    // A spring undershoot during collapse: thinner than the notch.
    let squashed = CGRect(x: 110, y: 0, width: 160, height: 14)
    #expect(IslandMotion.drawnRect(squashed, floor: notch) == notch)
    let wide = CGRect(x: 50, y: 0, width: 280, height: 32)
    #expect(IslandMotion.drawnRect(wide, floor: notch) == wide)
    #expect(IslandMotion.drawnRect(squashed, floor: nil) == squashed)
}
