import Foundation
import Testing
@testable import AnotherNotchCore

private func playing(_ bundle: String?) -> NowPlayingInfo {
    NowPlayingInfo(title: "T", artist: "A", artwork: nil, isPlaying: true, duration: 100, elapsed: 1, bundleID: bundle)
}

@Test func musicAppsAreAllowed() {
    for id in ["com.spotify.client", "com.apple.Music", "com.apple.podcasts"] {
        #expect(MediaApps.allows(id, musicAppsOnly: true))
    }
}

@Test func browsersAndUnknownAppsAreNotWhenMusicOnly() {
    #expect(!MediaApps.allows("com.apple.Safari", musicAppsOnly: true))
    #expect(!MediaApps.allows("com.google.Chrome", musicAppsOnly: true))
    #expect(!MediaApps.allows(nil, musicAppsOnly: true))
}

@Test func anythingGoesWhenMusicOnlyIsOff() {
    #expect(MediaApps.allows("com.google.Chrome", musicAppsOnly: false))
    #expect(MediaApps.allows(nil, musicAppsOnly: false))
}

@MainActor @Test func coordinatorIgnoresMediaFromDisallowedApps() {
    let src = FakeSource()
    let h = Harness([src])
    h.coordinator.allowsApp = { MediaApps.allows($0, musicAppsOnly: true) }
    h.coordinator.start()
    src.onChange?(playing("com.google.Chrome"))
    #expect(h.events.isEmpty)
}

@MainActor @Test func coordinatorHidesWhenABrowserTakesOver() {
    let src = FakeSource()
    let h = Harness([src])
    h.coordinator.allowsApp = { MediaApps.allows($0, musicAppsOnly: true) }
    h.coordinator.start()
    src.onChange?(playing("com.spotify.client"))
    src.onChange?(playing("com.google.Chrome"))
    #expect(h.events.last == .ended(.nowPlaying))
}

@MainActor @Test func changingTheRuleReappliesToWhatIsPlaying() {
    let src = FakeSource()
    let h = Harness([src])
    h.coordinator.allowsApp = { MediaApps.allows($0, musicAppsOnly: true) }
    h.coordinator.start()
    src.onChange?(playing("com.google.Chrome"))
    h.coordinator.allowsApp = { MediaApps.allows($0, musicAppsOnly: false) }
    #expect(h.events.count == 1)
    if case .started = h.events.first {} else { Issue.record("expected the browser's media to start") }
}

@Test func helperLineCarriesThePlayingAppsPid() {
    let line = Data(#"{"title":"T","artist":"A","playing":1,"pid":4242}"#.utf8)
    let i = HelperNowPlayingSource.parse(line, bundleForPID: { $0 == 4242 ? "com.spotify.client" : nil })
    #expect(i?.bundleID == "com.spotify.client")
}
