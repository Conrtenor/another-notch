import Foundation
import Testing
@testable import AnotherNotchCore

private func info(_ title: String, playing: Bool = true) -> NowPlayingInfo {
    NowPlayingInfo(title: title, artist: "A", artwork: nil, isPlaying: playing, duration: 100, elapsed: 1, bundleID: nil)
}
private func act(_ i: NowPlayingInfo) -> Activity { Activity(kind: .nowPlaying, payload: .nowPlaying(i)) }

struct SourceFailed: Error {}

@MainActor final class FakeSource: NowPlayingSource {
    var onChange: ((NowPlayingInfo?) -> Void)?
    var onFailed: (() -> Void)?
    var fails = false
    var commands: [String] = []
    init(fails: Bool = false) { self.fails = fails }
    func start() throws { if fails { throw SourceFailed() } }
    func stop() {}
    func togglePlayPause() { commands.append("toggle") }
    func next() { commands.append("next") }
    func previous() { commands.append("previous") }
}

@MainActor final class Harness {
    var events: [IslandEvent] = []
    var scheduled: [@MainActor () -> Void] = []
    lazy var coordinator = NowPlayingCoordinator(sources: sources, send: { self.events.append($0) },
                                                 schedule: { _, f in self.scheduled.append(f) })
    let sources: [any NowPlayingSource]
    init(_ sources: [any NowPlayingSource]) { self.sources = sources }
}

@Test func bridgeStartsOnFirstInfo() {
    #expect(NowPlayingBridge.events(from: nil, to: info("x")) == [.started(act(info("x")))])
}

@Test func bridgeEndsOnNil() {
    #expect(NowPlayingBridge.events(from: info("x"), to: nil) == [.ended(.nowPlaying)])
}

@Test func bridgeUpdatesOnChange() {
    #expect(NowPlayingBridge.events(from: info("x"), to: info("y")) == [.updated(act(info("y")))])
}

@Test func bridgeSilentWhenUnchanged() {
    #expect(NowPlayingBridge.events(from: info("x"), to: info("x")).isEmpty)
    #expect(NowPlayingBridge.events(from: nil, to: nil).isEmpty)
}

@MainActor @Test func coordinatorFallsBackWhenFirstSourceFails() {
    let good = FakeSource()
    let h = Harness([FakeSource(fails: true), good])
    h.coordinator.start()
    #expect(h.coordinator.active === good)
}

@MainActor @Test func coordinatorSurvivesSourceFailure() {
    let h = Harness([FakeSource(fails: true)])
    h.coordinator.start()
    #expect(h.coordinator.active == nil)
    h.coordinator.togglePlayPause()
    #expect(h.events.isEmpty)
}

@MainActor @Test func pausedHidesAfterDelay() {
    let src = FakeSource()
    let h = Harness([src])
    h.coordinator.start()
    src.onChange?(info("x"))
    src.onChange?(info("x", playing: false))
    #expect(h.events == [.started(act(info("x"))), .updated(act(info("x", playing: false)))])
    h.scheduled.forEach { $0() }
    #expect(h.events.last == .ended(.nowPlaying))
}

@MainActor @Test func resumingBeforeDelayCancelsHide() {
    let src = FakeSource()
    let h = Harness([src])
    h.coordinator.start()
    src.onChange?(info("x")); src.onChange?(info("x", playing: false)); src.onChange?(info("x"))
    h.scheduled.forEach { $0() }
    #expect(!h.events.contains(.ended(.nowPlaying)))
}

@MainActor @Test func pausedAtLaunchShowsNothing() {
    let src = FakeSource()
    let h = Harness([src])
    h.coordinator.start()
    src.onChange?(info("x", playing: false))
    #expect(h.events.isEmpty)
}

@MainActor @Test func commandsGoToActiveSource() {
    let src = FakeSource()
    let h = Harness([src])
    h.coordinator.start()
    h.coordinator.next(); h.coordinator.togglePlayPause(); h.coordinator.previous()
    #expect(src.commands == ["next", "toggle", "previous"])
}

@Test func elapsedAdvancesWhilePlaying() {
    let at = Date(timeIntervalSinceReferenceDate: 0)
    let i = NowPlayingInfo(title: "x", artist: "", artwork: nil, isPlaying: true, duration: 100, elapsed: 10, bundleID: nil, elapsedAt: at)
    #expect(i.currentElapsed(at: at + 5) == 15)
    #expect(i.currentElapsed(at: at + 500) == 100)
}

@Test func elapsedFrozenWhilePaused() {
    let at = Date(timeIntervalSinceReferenceDate: 0)
    let i = NowPlayingInfo(title: "x", artist: "", artwork: nil, isPlaying: false, duration: 100, elapsed: 10, bundleID: nil, elapsedAt: at)
    #expect(i.currentElapsed(at: at + 5) == 10)
}

@MainActor @Test func coordinatorMovesToNextSourceWhenActiveFails() {
    let first = FakeSource(), second = FakeSource()
    let h = Harness([first, second])
    h.coordinator.start()
    first.onChange?(info("x"))
    first.onFailed?()
    #expect(h.coordinator.active === second)
    #expect(h.events.last == .ended(.nowPlaying))
}

@MainActor @Test func toggleFlipsAtOnceWithoutWaitingForTheApp() {
    let src = FakeSource()
    let h = Harness([src])
    h.coordinator.start()
    src.onChange?(info("x"))
    h.coordinator.togglePlayPause()
    #expect(src.commands == ["toggle"])
    guard case .updated(let a) = h.events.last, case .nowPlaying(let i) = a.payload else {
        Issue.record("no update"); return
    }
    #expect(i.isPlaying == false)
}

@MainActor @Test func staleReportDoesNotUndoTheToggle() {
    let src = FakeSource()
    var now = Date(timeIntervalSince1970: 0)
    let h = Harness([src])
    h.coordinator.now = { now }
    h.coordinator.start()
    src.onChange?(info("x"))
    h.coordinator.togglePlayPause()
    let count = h.events.count
    src.onChange?(info("x", playing: true)) // the app hadn't caught up yet
    #expect(h.events.count == count)
    now += NowPlayingCoordinator.toggleGrace + 0.1
    src.onChange?(info("x", playing: true)) // long after: the app really is playing
    guard case .updated(let a) = h.events.last, case .nowPlaying(let i) = a.payload else {
        Issue.record("no update"); return
    }
    #expect(i.isPlaying == true)
}

@MainActor @Test func confirmingReportEndsTheGrace() {
    let src = FakeSource()
    let h = Harness([src])
    h.coordinator.now = { Date(timeIntervalSince1970: 0) }
    h.coordinator.start()
    src.onChange?(info("x"))
    h.coordinator.togglePlayPause()
    src.onChange?(info("x", playing: false)) // the app confirms
    src.onChange?(info("x", playing: true))  // then really resumes, e.g. from its own window
    guard case .updated(let a) = h.events.last, case .nowPlaying(let i) = a.payload else {
        Issue.record("no update"); return
    }
    #expect(i.isPlaying == true)
}

@MainActor @Test func aNewTrackDuringTheGraceShowsAtOnce() {
    let src = FakeSource()
    let h = Harness([src])
    h.coordinator.now = { Date(timeIntervalSince1970: 0) }
    h.coordinator.start()
    src.onChange?(info("x", playing: false))
    src.onChange?(info("x"))
    h.coordinator.togglePlayPause()
    src.onChange?(info("y")) // skipped to the next song meanwhile
    #expect(h.events.last == .updated(act(info("y"))))
}
