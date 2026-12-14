import Foundation
import Testing
@testable import AnotherNotchCore

let music = Activity(kind: .nowPlaying, payload: .nowPlaying(NowPlayingInfo(
    title: "Song", artist: "Artist", artwork: nil, isPlaying: true, duration: 200, elapsed: 10, bundleID: nil)))
let music2 = Activity(kind: .nowPlaying, payload: .nowPlaying(NowPlayingInfo(
    title: "Next", artist: "Artist", artwork: nil, isPlaying: true, duration: 180, elapsed: 0, bundleID: nil)))
func charging(_ p: Int) -> Activity { Activity(kind: .charging, payload: .charging(percent: p)) }
let t0 = Date(timeIntervalSinceReferenceDate: 1000)

@Test func idleIsNotchWhenScreenHasNotch() {
    #expect(IslandModel(hasNotch: true, origin: .topCenter).presentation == .idleNotch)
}

@Test func idleIsHiddenWithoutNotch() {
    #expect(IslandModel(hasNotch: false, origin: .cornerLeft).presentation == .hidden)
}

@Test func nowPlayingStartShowsCompact() {
    var m = IslandModel(hasNotch: true, origin: .topCenter)
    m.apply(.started(music), now: t0)
    #expect(m.presentation == .compact(music))
}

@Test func nowPlayingEndReturnsToIdle() {
    var m = IslandModel(hasNotch: false, origin: .cornerLeft)
    m.apply(.started(music), now: t0); m.apply(.ended(.nowPlaying), now: t0)
    #expect(m.presentation == .hidden)
}

@Test func eventShowsAlertThenCollapsesAfterDeadline() {
    var m = IslandModel(hasNotch: true, origin: .topCenter)
    m.apply(.started(charging(80)), now: t0)
    #expect(m.presentation == .alert(charging(80)))
    #expect(m.nextDeadline == t0 + IslandModel.alertDuration)
    m.apply(.tick, now: t0 + 2.4)
    #expect(m.presentation == .alert(charging(80)))
    m.apply(.tick, now: t0 + 2.5)
    #expect(m.presentation == .idleNotch)
    #expect(m.nextDeadline == nil)
}

@Test func eventDuringMusicSplitsThenReturnsToCompact() {
    var m = IslandModel(hasNotch: true, origin: .topCenter)
    m.apply(.started(music), now: t0); m.apply(.started(charging(50)), now: t0)
    #expect(m.presentation == .split(main: charging(50), bubble: music))
    m.apply(.tick, now: t0 + 3)
    #expect(m.presentation == .compact(music))
}

@Test func rapidChargingEventsLatestWins() {
    var m = IslandModel(hasNotch: true, origin: .topCenter)
    m.apply(.started(charging(80)), now: t0)
    m.apply(.ended(.charging), now: t0 + 0.1)
    m.apply(.started(charging(81)), now: t0 + 0.2)
    #expect(m.presentation == .alert(charging(81)))
    #expect(m.nextDeadline == t0 + 0.2 + 2.5)
    m.apply(.tick, now: t0 + 3)
    #expect(m.presentation == .idleNotch)
}

@Test func clickOnCompactExpands() {
    var m = IslandModel(hasNotch: true, origin: .topCenter)
    m.apply(.started(music), now: t0); m.apply(.clickedIsland, now: t0)
    #expect(m.presentation == .expanded(music))
}

@Test func clickOutsideCollapses() {
    var m = IslandModel(hasNotch: true, origin: .topCenter)
    m.apply(.started(music), now: t0); m.apply(.clickedIsland, now: t0); m.apply(.clickedOutside, now: t0)
    #expect(m.presentation == .compact(music))
}

@Test func pointerLeavingCollapsesAfterDelay() {
    var m = IslandModel(hasNotch: true, origin: .topCenter)
    m.apply(.started(music), now: t0); m.apply(.clickedIsland, now: t0)
    m.apply(.pointerLeft, now: t0)
    #expect(m.nextDeadline == t0 + IslandModel.collapseDelay)
    m.apply(.tick, now: t0 + 0.5)
    #expect(m.presentation == .expanded(music))
    m.apply(.tick, now: t0 + 1.0)
    #expect(m.presentation == .compact(music))
}

@Test func pointerReenteringCancelsCollapse() {
    var m = IslandModel(hasNotch: true, origin: .topCenter)
    m.apply(.started(music), now: t0); m.apply(.clickedIsland, now: t0)
    m.apply(.pointerLeft, now: t0); m.apply(.pointerEntered, now: t0 + 0.5)
    m.apply(.tick, now: t0 + 2)
    #expect(m.presentation == .expanded(music))
    #expect(m.nextDeadline == nil)
}

@Test func menuModeTucksIntoAppleLogo() {
    var m = IslandModel(hasNotch: false, origin: .cornerLeft)
    m.apply(.started(music), now: t0); m.apply(.menuMode(true), now: t0)
    #expect(m.presentation == .tucked)
}

@Test func menuModeWhileIdleStaysHidden() {
    var m = IslandModel(hasNotch: false, origin: .cornerLeft)
    m.apply(.menuMode(true), now: t0)
    #expect(m.presentation == .hidden)
}

@Test func leavingMenuModeShowsCurrentStateNotStale() {
    var m = IslandModel(hasNotch: false, origin: .cornerLeft)
    m.apply(.started(music), now: t0); m.apply(.started(charging(50)), now: t0)
    m.apply(.menuMode(true), now: t0)
    #expect(m.presentation == .tucked)
    m.apply(.tick, now: t0 + 3); m.apply(.menuMode(false), now: t0 + 3)
    #expect(m.presentation == .compact(music))
}

@Test func topCenterIgnoresMenuMode() {
    var m = IslandModel(hasNotch: false, origin: .topCenter)
    m.apply(.started(music), now: t0); m.apply(.menuMode(true), now: t0)
    #expect(m.presentation == .compact(music))
}

@Test func notchedScreenIgnoresMenuMode() {
    var m = IslandModel(hasNotch: true, origin: .topCenter)
    m.apply(.started(music), now: t0); m.apply(.menuMode(true), now: t0)
    #expect(m.presentation == .compact(music))
}

@Test func updateSwapsPayloadAndKeepsExpanded() {
    var m = IslandModel(hasNotch: true, origin: .topCenter)
    m.apply(.started(music), now: t0); m.apply(.clickedIsland, now: t0)
    m.apply(.updated(music2), now: t0)
    #expect(m.presentation == .expanded(music2))
}

@Test func endingMusicWhileExpandedDoesNotReexpandNextTrack() {
    var m = IslandModel(hasNotch: true, origin: .topCenter)
    m.apply(.started(music), now: t0); m.apply(.clickedIsland, now: t0)
    m.apply(.ended(.nowPlaying), now: t0); m.apply(.started(music2), now: t0)
    #expect(m.presentation == .compact(music2))
}

@Test func reconfiguringKeepsLiveActivities() {
    var m = IslandModel(hasNotch: true, origin: .topCenter)
    m.apply(.started(music), now: t0)
    m.reconfigure(hasNotch: false, origin: .cornerLeft)
    m.apply(.menuMode(true), now: t0)
    #expect(m.presentation == .tucked)
    m.apply(.menuMode(false), now: t0)
    #expect(m.presentation == .compact(music))
}

@Test func updateForPersistentWithNothingLiveStartsIt() {
    var m = IslandModel(hasNotch: true, origin: .topCenter)
    m.apply(.updated(music), now: t0)
    #expect(m.presentation == .compact(music))
}

@Test func updateForEventWithNoAlertDoesNotShowIt() {
    var m = IslandModel(hasNotch: true, origin: .topCenter)
    m.apply(.updated(charging(10)), now: t0)
    #expect(m.presentation == .idleNotch)
}
