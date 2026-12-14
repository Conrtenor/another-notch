import Foundation
import Testing
@testable import AnotherNotchCore

private func sine(_ hz: Double, seconds: Double = 0.2, rate: Double = 48000, amp: Float = 0.5) -> [Float] {
    (0..<Int(seconds * rate)).map { amp * Float(sin(2 * .pi * hz * Double($0) / rate)) }
}

private func levels(after samples: [Float]) -> [Float] {
    var b = AudioBands(sampleRate: 48000)
    samples.withUnsafeBufferPointer { b.process($0) }
    return b.takeLevels()
}

@Test func sixBands() {
    #expect(AudioBands.count == 6)
    #expect(levels(after: sine(60)).count == 6)
}

@Test func silenceIsAllZero() {
    #expect(levels(after: [Float](repeating: 0, count: 4800)) == [0, 0, 0, 0, 0, 0])
}

@Test func bassLightsTheLowestBand() {
    let l = levels(after: sine(60))
    #expect(l[0] == l.max())
    #expect(l[0] > 0.5)
}

@Test func trebleLightsAHighBand() {
    let l = levels(after: sine(3500))
    #expect(l[4] == l.max())
    #expect(l[0] < l[4])
}

@Test func levelsStayInRange() {
    let l = levels(after: sine(500, amp: 1))
    #expect(l.allSatisfy { $0 >= 0 && $0 <= 1 })
}

@Test func takingLevelsStartsAFreshWindow() {
    var b = AudioBands(sampleRate: 48000)
    sine(60).withUnsafeBufferPointer { b.process($0) }
    _ = b.takeLevels()
    #expect(b.takeLevels() == [0, 0, 0, 0, 0, 0])
}

@Test func barsPutBassInTheMiddle() {
    // Six bars, lowest band in the center, highest at the edges, like the iPhone's.
    #expect(AudioBands.barOrder == [4, 2, 0, 1, 3, 5])
}
