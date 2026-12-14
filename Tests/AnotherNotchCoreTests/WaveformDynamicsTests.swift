import Testing
@testable import AnotherNotchCore

private func run(_ d: inout WaveformDynamics, _ levels: [Float], times: Int = 60) -> [Float] {
    var h: [Float] = []
    for _ in 0..<times { h = d.step(levels) }
    return h
}

@Test func silenceRestsLow() {
    var d = WaveformDynamics()
    let h = run(&d, [0, 0, 0, 0, 0, 0])
    #expect(h.count == 6)
    #expect(h.allSatisfy { $0 <= WaveformDynamics.minHeight + 0.01 })
}

@Test func sideBarsStayLow() {
    var d = WaveformDynamics()
    let h = run(&d, [1, 1, 1, 1, 1, 1])
    #expect(h[0] <= WaveformDynamics.caps[0] + 0.001)
    #expect(h[5] <= WaveformDynamics.caps[5] + 0.001)
    #expect(h[0] < 0.5 && h[5] < 0.5)
}

@Test func middleBarsReachFullHeight() {
    var d = WaveformDynamics()
    let h = run(&d, [0.8, 0.8, 0.8, 0.8, 0.8, 0.8])
    #expect(h[2] > 0.95 && h[3] > 0.95)
}

@Test func middleBarsAreMoreSensitiveThanSides() {
    // The same small rise in every band moves the middle bars much further.
    var d = WaveformDynamics()
    _ = run(&d, [0.6, 0.6, 0.6, 0.6, 0.6, 0.6])
    let low = run(&d, [0.45, 0.45, 0.45, 0.45, 0.45, 0.45], times: 1)
    let high = run(&d, [0.6, 0.6, 0.6, 0.6, 0.6, 0.6], times: 1)
    #expect(high[2] - low[2] > 2 * (high[0] - low[0]))
}

@Test func quietSongsStillMoveTheBars() {
    // Adapts to the song: a quiet track uses the full range once its peak is learned.
    var d = WaveformDynamics()
    _ = run(&d, [0.3, 0.3, 0.3, 0.3, 0.3, 0.3], times: 120)
    let dip = run(&d, [0.15, 0.15, 0.15, 0.15, 0.15, 0.15], times: 1)
    let peak = run(&d, [0.3, 0.3, 0.3, 0.3, 0.3, 0.3], times: 1)
    #expect(peak[2] > 0.9)
    #expect(dip[2] < 0.5)
}
