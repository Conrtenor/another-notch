import Foundation
import Testing
@testable import AnotherNotchCore

private let sh = URL(fileURLWithPath: "/bin/sh")

@MainActor private func waitUntil(_ timeout: TimeInterval = 3, _ condition: () -> Bool) async {
    let end = Date() + timeout
    while !condition() && Date() < end { try? await Task.sleep(for: .milliseconds(20)) }
}

@MainActor @Test func linesArriveAndExitIsReported() async throws {
    let p = LineProcess(executable: sh, arguments: ["-c", "echo one; echo two"])
    var lines: [String] = []
    var exited = false
    p.onLine = { lines.append(String(decoding: $0, as: UTF8.self)) }
    p.onExit = { _ in exited = true }
    try p.run()
    await waitUntil { exited && lines.count == 2 }
    #expect(lines == ["one", "two"])
    #expect(exited)
}

@MainActor @Test func endOfFileDoesNotSpin() async throws {
    let p = LineProcess(executable: sh, arguments: ["-c", "exit 2"])
    var exited = false
    p.onExit = { _ in exited = true }
    try p.run()
    await waitUntil { exited }
    try await Task.sleep(for: .milliseconds(300))
    #expect(p.reads.load() < 10)
}

@MainActor @Test func helperSourceReportsFailureAfterRestartsRunOut() async throws {
    let src = HelperNowPlayingSource(executable: sh, streamArguments: ["-c", "exit 2"], commandArguments: [],
                                     maxRestarts: 1, restartDelay: 0.05)
    var failed = false
    src.onFailed = { failed = true }
    try src.start()
    await waitUntil { failed }
    #expect(failed)
}

@MainActor @Test func healthyHelperKeepsRestarting() async throws {
    let src = HelperNowPlayingSource(executable: sh, streamArguments: ["-c", "echo '{}'; exit 0"], commandArguments: [],
                                     maxRestarts: 1, restartDelay: 0.05)
    var failed = false
    var changes = 0
    src.onFailed = { failed = true }
    src.onChange = { _ in changes += 1 }
    try src.start()
    await waitUntil { changes >= 6 }
    src.stop()
    #expect(!failed)
}

@MainActor @Test func stopThenStartKeepsTheNewHelper() async throws {
    let src = HelperNowPlayingSource(executable: sh, streamArguments: ["-c", "sleep 5"], commandArguments: [],
                                     maxRestarts: 3, restartDelay: 0.05)
    try src.start()
    src.stop()
    try src.start()
    try await Task.sleep(for: .milliseconds(400))
    #expect(src.runningHelpers == 1)
    src.stop()
}

@Test func parsesHelperLine() {
    let line = Data(#"{"title":"T","artist":"A","playing":1,"duration":10,"elapsed":2}"#.utf8)
    let i = HelperNowPlayingSource.parse(line)
    #expect(i?.title == "T" && i?.isPlaying == true && i?.duration == 10 && i?.elapsed == 2)
    #expect(HelperNowPlayingSource.parse(Data("{}".utf8)) == nil)
}

@Test func splitterJoinsALineThatArrivesInManyChunks() {
    var s = LineSplitter()
    let line = Data(repeating: 0x41, count: 150_000)
    var out: [Data] = []
    var rest = line + Data([0x0A])
    while !rest.isEmpty {
        let n = min(16_384, rest.count)
        out += s.append(rest.prefix(n))
        rest = rest.dropFirst(n)
    }
    #expect(out == [line])
    #expect(s.remainder() == nil)
}

@Test func splitterHandlesSeveralLinesAndKeepsThePartialOne() {
    var s = LineSplitter()
    #expect(s.append(Data("a\nbb\ncc".utf8)) == [Data("a".utf8), Data("bb".utf8)])
    #expect(s.append(Data("c\n".utf8)) == [Data("ccc".utf8)])
    #expect(s.append(Data("tail".utf8)).isEmpty)
    #expect(s.remainder() == Data("tail".utf8))
}

@Test func unchangedArtworkReusesThePreviousOne() {
    let art = Data([1, 2, 3])
    let line = Data(#"{"title":"T","artist":"A","playing":1,"artworkUnchanged":1}"#.utf8)
    #expect(HelperNowPlayingSource.parse(line, previousArtwork: art)?.artwork == art)
    let plain = Data(#"{"title":"T","artist":"A","playing":1}"#.utf8)
    #expect(HelperNowPlayingSource.parse(plain, previousArtwork: art)?.artwork == nil)
}
