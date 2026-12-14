import Foundation

/// Now playing from a helper process that prints one JSON object per line
/// (in the app: MediaRemoteBridge hosted by /usr/bin/perl). Restarts the helper if it dies;
/// gives up and calls `onFailed` when it keeps dying without ever reporting anything.
@MainActor
public final class HelperNowPlayingSource: NowPlayingSource {
    public struct Unavailable: Error {}

    public var onChange: ((NowPlayingInfo?) -> Void)?
    public var onFailed: (() -> Void)?

    private let executable: URL
    private let streamArguments: [String]
    private let commandArguments: [String]
    private let bundleForPID: @Sendable (Int32) -> String?
    private let maxRestarts: Int
    private let restartDelay: TimeInterval
    private var helper: LineProcess?
    private var spawned: [LineProcess] = []
    private var restarts = 0
    private var stopped = true

    public init(executable: URL, streamArguments: [String], commandArguments: [String],
                maxRestarts: Int = 3, restartDelay: TimeInterval = 3,
                bundleForPID: @escaping @Sendable (Int32) -> String? = { _ in nil }) {
        self.bundleForPID = bundleForPID
        self.executable = executable
        self.streamArguments = streamArguments
        self.commandArguments = commandArguments
        self.maxRestarts = maxRestarts
        self.restartDelay = restartDelay
    }

    /// Helpers this source started that are still running (for tests).
    var runningHelpers: Int { spawned.filter(\.isRunning).count }

    public func start() throws {
        guard FileManager.default.isExecutableFile(atPath: executable.path) else { throw Unavailable() }
        stopped = false
        try launch()
    }

    public func stop() {
        stopped = true
        helper?.terminate()
        helper = nil
    }

    public func togglePlayPause() { send(2) }
    public func next() { send(4) }
    public func previous() { send(5) }

    private func launch() throws {
        let h = LineProcess(executable: executable, arguments: streamArguments)
        var artwork: Data? // what this helper last sent; it only resends artwork when it changes
        h.onLine = { [weak self] line in
            self?.restarts = 0 // it's working
            guard let self else { return }
            let info = Self.parse(line, bundleForPID: self.bundleForPID, previousArtwork: artwork)
            artwork = info?.artwork
            self.onChange?(info)
        }
        h.onExit = { [weak self, weak h] _ in
            guard let self, let h, h === self.helper else { return } // a stale helper; ignore
            self.helperDied()
        }
        try h.run()
        helper = h
        spawned.removeAll { !$0.isRunning }
        spawned.append(h)
    }

    private func helperDied() {
        helper = nil
        onChange?(nil)
        guard !stopped else { return }
        guard restarts < maxRestarts else { return fail() }
        restarts += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + restartDelay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.stopped, self.helper == nil else { return }
                do { try self.launch() } catch { self.fail() }
            }
        }
    }

    private func fail() {
        stopped = true
        onFailed?()
    }

    private func send(_ command: Int) {
        guard !commandArguments.isEmpty else { return }
        let p = Process()
        p.executableURL = executable
        p.arguments = commandArguments
        p.environment = ["ANOTCH_CMD": String(command)]
        p.standardOutput = FileHandle.nullDevice
        try? p.run()
    }

    /// `previousArtwork` stands in when the helper says the artwork hasn't changed, so the
    /// ~150 KB image isn't resent and re-decoded on every play, pause or seek.
    nonisolated public static func parse(_ line: Data, bundleForPID: (Int32) -> String? = { _ in nil },
                                         previousArtwork: Data? = nil) -> NowPlayingInfo? {
        guard let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let title = obj["title"] as? String, !title.isEmpty else { return nil }
        return NowPlayingInfo(
            title: title,
            artist: obj["artist"] as? String ?? "",
            artwork: obj["artworkUnchanged"] != nil ? previousArtwork
                : (obj["artwork"] as? String).flatMap { Data(base64Encoded: $0) },
            isPlaying: (obj["playing"] as? NSNumber)?.boolValue ?? false,
            duration: (obj["duration"] as? NSNumber)?.doubleValue,
            elapsed: (obj["elapsed"] as? NSNumber)?.doubleValue,
            bundleID: (obj["pid"] as? NSNumber).flatMap { bundleForPID($0.int32Value) },
            elapsedAt: Date())
    }
}
