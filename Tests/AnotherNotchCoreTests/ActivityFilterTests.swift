import Testing
@testable import AnotherNotchCore

private let charge = Activity(kind: .charging, payload: .charging(percent: 10))

@Test func disabledActivitiesAreDropped() {
    #expect(!ActivityFilter.allows(.started(charge), enabled: [.nowPlaying]))
    #expect(!ActivityFilter.allows(.updated(charge), enabled: [.nowPlaying]))
}

@Test func enabledActivitiesPass() {
    #expect(ActivityFilter.allows(.started(charge), enabled: [.charging]))
}

@Test func endsAndInteractionAlwaysPass() {
    #expect(ActivityFilter.allows(.ended(.charging), enabled: []))
    #expect(ActivityFilter.allows(.clickedIsland, enabled: []))
    #expect(ActivityFilter.allows(.menuMode(true), enabled: []))
}

@Test func userFacingKindsExcludeFocus() {
    #expect(ActivityFilter.userFacingKinds == [.nowPlaying, .charging])
}
