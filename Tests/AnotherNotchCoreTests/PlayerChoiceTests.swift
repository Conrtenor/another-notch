import Testing
@testable import AnotherNotchCore

@Test func playingPlayerWinsOverPausedOne() {
    #expect(PlayerChoice.pick([("spotify", .paused), ("music", .playing)]) == "music")
}

@Test func pausedPlayerUsedWhenNothingPlays() {
    #expect(PlayerChoice.pick([("spotify", .stopped), ("music", .paused)]) == "music")
}

@Test func nothingWhenAllStopped() {
    #expect(PlayerChoice.pick([("spotify", .stopped)]) == nil)
    #expect(PlayerChoice.pick([]) == nil)
}
