import AnotherNotchCore
import AppKit

/// `--demo`: cycles through every island state with fake data, for tuning the look.
@MainActor
final class DemoMode {
    private let controller: IslandController
    private var step = 0
    private var timer: Timer?

    init(controller: IslandController) { self.controller = controller }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance() }
        }
        advance()
    }

    private func advance() {
        let events: [IslandEvent] = [
            .started(Self.music),
            .started(Activity(kind: .charging, payload: .charging(percent: 76))),
            .clickedIsland,
            .clickedOutside,
            .menuMode(true),
            .menuMode(false),
            .ended(.nowPlaying),
            .started(Activity(kind: .focus, payload: .focus(name: "Do Not Disturb", isOn: true))),
        ]
        controller.send(events[step % events.count])
        step += 1
    }

    static let music = Activity(kind: .nowPlaying, payload: .nowPlaying(NowPlayingInfo(
        title: "Midnight City", artist: "Demo Artist", artwork: demoArtwork(), isPlaying: true,
        duration: 243, elapsed: 61, bundleID: nil)))

    private static func demoArtwork() -> Data? {
        let image = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
            NSGradient(starting: NSColor.systemPink, ending: NSColor.systemOrange)?.draw(in: rect, angle: 45)
            return true
        }
        return image.tiffRepresentation
    }
}
