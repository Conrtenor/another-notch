import Foundation

/// Something that knows what's playing on the Mac and can control it.
@MainActor
public protocol NowPlayingSource: AnyObject {
    /// Called with the latest state; nil means nothing is playing.
    var onChange: ((NowPlayingInfo?) -> Void)? { get set }
    /// Called when the source has stopped working for good, so the next one can take over.
    var onFailed: (() -> Void)? { get set }
    func start() throws
    func stop()
    func togglePlayPause()
    func next()
    func previous()
}

/// Turns a change in what's playing into island events.
public enum NowPlayingBridge {
    public static func events(from old: NowPlayingInfo?, to new: NowPlayingInfo?) -> [IslandEvent] {
        switch (old, new) {
        case (nil, nil): return []
        case (nil, let n?): return [.started(activity(n))]
        case (_?, nil): return [.ended(.nowPlaying)]
        case (let o?, let n?): return o == n ? [] : [.updated(activity(n))]
        }
    }

    static func activity(_ i: NowPlayingInfo) -> Activity {
        Activity(kind: .nowPlaying, payload: .nowPlaying(i))
    }
}

/// Picks the first now-playing source that starts, and keeps the island in step with it.
/// Paused playback stays on the island for `pauseHideDelay`, then hides.
@MainActor
public final class NowPlayingCoordinator {
    public static let pauseHideDelay: TimeInterval = 10
    /// After a click on play/pause the button flips at once; for this long, reports that still
    /// say the old state are the app catching up, not a real change.
    public static let toggleGrace: TimeInterval = 1.5

    public private(set) var active: (any NowPlayingSource)?
    private let sources: [any NowPlayingSource]
    private let send: (IslandEvent) -> Void
    private let schedule: (TimeInterval, @escaping @MainActor () -> Void) -> Void
    private var shown: NowPlayingInfo?
    /// The last thing the source reported, before filtering, so a rule change can be re-applied.
    private var reported: NowPlayingInfo?
    /// Whose media the island may show (see `MediaApps`). Changing it re-applies to what's playing.
    public var allowsApp: (String?) -> Bool = { _ in true } {
        didSet { handle(reported) }
    }
    private var pauseToken = 0
    /// The state a play/pause click asked for, until the app confirms it or the grace runs out.
    private var pending: (playing: Bool, until: Date)?
    public var now: () -> Date = Date.init

    public init(sources: [any NowPlayingSource],
                send: @escaping (IslandEvent) -> Void,
                schedule: @escaping (TimeInterval, @escaping @MainActor () -> Void) -> Void) {
        self.sources = sources
        self.send = send
        self.schedule = schedule
    }

    public func start() { start(from: 0) }

    private func start(from index: Int) {
        for (i, source) in sources.enumerated() where i >= index {
            do {
                source.onChange = { [weak self] in self?.handle($0) }
                source.onFailed = { [weak self] in self?.failed(at: i) }
                try source.start()
                active = source
                return
            } catch {
                source.onChange = nil
                source.onFailed = nil
                NSLog("Another Notch: now-playing source \(type(of: source)) unavailable: \(error)")
            }
        }
        active = nil
    }

    private func failed(at index: Int) {
        let source = sources[index]
        source.onChange = nil
        source.onFailed = nil
        source.stop()
        emit(nil)
        start(from: index + 1)
    }

    public func stop() {
        active?.stop()
        active = nil
    }

    public func togglePlayPause() {
        guard let active else { return }
        active.togglePlayPause()
        guard var info = shown else { return }
        let t = now()
        info.elapsed = info.currentElapsed(at: t)
        info.elapsedAt = t
        info.isPlaying.toggle()
        pending = (info.isPlaying, t + Self.toggleGrace)
        handle(info, fromSource: false)
    }
    public func next() { active?.next() }
    public func previous() { active?.previous() }

    func handle(_ info: NowPlayingInfo?) { handle(info, fromSource: true) }

    private func handle(_ info: NowPlayingInfo?, fromSource: Bool) {
        if fromSource, let p = pending, let info {
            if info.isPlaying == p.playing || now() >= p.until || info.title != shown?.title {
                pending = nil
            } else {
                reported = info
                return // the app hasn't caught up with the click yet
            }
        }
        reported = info
        guard let info, allowsApp(info.bundleID) else { return emit(nil) }
        if info.isPlaying {
            pauseToken += 1
            return emit(info)
        }
        // Paused: never pop up for something that was already paused; otherwise hide after a while.
        guard shown != nil else { return }
        let wasPlaying = shown?.isPlaying == true
        emit(info)
        if wasPlaying {
            pauseToken += 1
            let token = pauseToken
            schedule(Self.pauseHideDelay) { [weak self] in
                guard let self, self.pauseToken == token, self.shown?.isPlaying == false else { return }
                self.emit(nil)
            }
        }
    }

    private func emit(_ info: NowPlayingInfo?) {
        let events = NowPlayingBridge.events(from: shown, to: info)
        shown = info
        events.forEach(send)
    }
}
