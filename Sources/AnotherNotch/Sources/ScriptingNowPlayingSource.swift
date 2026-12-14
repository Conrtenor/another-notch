import AnotherNotchCore
import AppKit

/// Fallback: asks Music and Spotify over AppleScript once a second, while one of them is open.
/// Scripts run through osascript off the main thread with a timeout, so a hung player
/// can't freeze the island, and never launch a player that isn't running.
@MainActor
final class ScriptingNowPlayingSource: NowPlayingSource {
    var onChange: ((NowPlayingInfo?) -> Void)?
    var onFailed: (() -> Void)?
    private var timer: Timer?
    private var inFlight = false
    private var chosen: String?

    private static let spotify = "com.spotify.client"
    private static let music = "com.apple.Music"
    nonisolated private static let timeout: TimeInterval = 3

    private static let query = """
    set out to ""
    if application id "com.spotify.client" is running then
        tell application id "com.spotify.client"
            set s to player state as string
            if s is "stopped" then
                set out to out & "com.spotify.client" & tab & s & linefeed
            else
                set t to current track
                set out to out & "com.spotify.client" & tab & s & tab & (name of t) & tab & (artist of t) & tab & ((duration of t) / 1000) & tab & player position & linefeed
            end if
        end tell
    end if
    if application id "com.apple.Music" is running then
        tell application id "com.apple.Music"
            set s to player state as string
            if s is "stopped" then
                set out to out & "com.apple.Music" & tab & s & linefeed
            else
                set t to current track
                set out to out & "com.apple.Music" & tab & s & tab & (name of t) & tab & (artist of t) & tab & (duration of t) & tab & player position & linefeed
            end if
        end tell
    end if
    return out
    """

    func start() throws {
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        poll()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func togglePlayPause() { tell("playpause") }
    func next() { tell("next track") }
    func previous() { tell("previous track") }

    private var anyPlayerRunning: Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == Self.spotify || $0.bundleIdentifier == Self.music
        }
    }

    private func poll() {
        guard anyPlayerRunning else { chosen = nil; onChange?(nil); return }
        guard !inFlight else { return }
        inFlight = true
        Self.run(Self.query) { [weak self] output in
            guard let self else { return }
            self.inFlight = false
            self.onChange?(self.parse(output ?? ""))
        }
    }

    private func parse(_ output: String) -> NowPlayingInfo? {
        var players: [(String, PlayerState)] = []
        var details: [String: [String]] = [:]
        for line in output.split(separator: "\n") {
            let f = line.components(separatedBy: "\t")
            guard f.count >= 2 else { continue }
            let state: PlayerState = f[1] == "playing" ? .playing : f[1] == "paused" ? .paused : .stopped
            players.append((f[0], state))
            if f.count == 6 { details[f[0]] = f }
        }
        chosen = PlayerChoice.pick(players)
        guard let chosen, let f = details[chosen] else { return nil }
        let number = { (s: String) in Double(s.replacingOccurrences(of: ",", with: ".")) }
        return NowPlayingInfo(title: f[2], artist: f[3], artwork: nil, isPlaying: f[1] == "playing",
                              duration: number(f[4]), elapsed: number(f[5]), bundleID: chosen, elapsedAt: Date())
    }

    private func tell(_ command: String) {
        guard let chosen else { return }
        Self.run("if application id \"\(chosen)\" is running then tell application id \"\(chosen)\" to \(command)") { _ in }
    }

    /// Runs AppleScript via osascript on a background queue; kills it after `timeout`.
    private static func run(_ source: String, completion: @escaping @MainActor (String?) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", source]
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = FileHandle.nullDevice
            var output: String?
            if (try? p.run()) != nil {
                let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                killer.cancel()
                if p.terminationStatus == 0 { output = String(decoding: data, as: UTF8.self) }
            }
            let result = output
            DispatchQueue.main.async { MainActor.assumeIsolated { completion(result) } }
        }
    }
}
