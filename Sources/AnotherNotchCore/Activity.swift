import Foundation

public enum ActivityKind: String, Hashable, Codable, CaseIterable, Sendable {
    case nowPlaying, charging, focus
}

public struct NowPlayingInfo: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var artwork: Data?
    public var isPlaying: Bool
    public var duration: TimeInterval?
    public var elapsed: TimeInterval?
    public var bundleID: String?
    /// When `elapsed` was measured, so the progress bar can keep moving between updates.
    public var elapsedAt: Date?

    public init(title: String, artist: String, artwork: Data?, isPlaying: Bool,
                duration: TimeInterval?, elapsed: TimeInterval?, bundleID: String?, elapsedAt: Date? = nil) {
        self.title = title
        self.artist = artist
        self.artwork = artwork
        self.isPlaying = isPlaying
        self.duration = duration
        self.elapsed = elapsed
        self.bundleID = bundleID
        self.elapsedAt = elapsedAt
    }

    /// Elapsed time now, extrapolated while playing.
    public func currentElapsed(at now: Date) -> TimeInterval? {
        guard let elapsed else { return nil }
        guard isPlaying, let elapsedAt else { return elapsed }
        let e = elapsed + now.timeIntervalSince(elapsedAt)
        return duration.map { min(e, $0) } ?? e
    }
}

public enum ActivityPayload: Equatable, Sendable {
    case nowPlaying(NowPlayingInfo)
    case charging(percent: Int)
    case focus(name: String, isOn: Bool)
}

public struct Activity: Equatable, Sendable {
    public var kind: ActivityKind
    public var payload: ActivityPayload
    /// Persistent activities stay on screen while live; the rest are brief alerts.
    public var isPersistent: Bool { kind == .nowPlaying }

    public init(kind: ActivityKind, payload: ActivityPayload) {
        self.kind = kind
        self.payload = payload
    }
}
