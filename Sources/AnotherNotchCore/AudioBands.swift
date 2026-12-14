import Foundation

/// Splits sound into six bands, bass to treble, and measures how loud each is: what the
/// waveform's six bars show. Fed from the audio thread; `takeLevels()` is read about 20 times a
/// second and starts a fresh window each time. Plain band-pass filters, so a few hundred thousand
/// multiply-adds a second: nothing next to playing the music.
public struct AudioBands: Sendable {
    public static let count = 6
    /// Which band each bar shows, left to right: bass in the middle, treble at the edges.
    public static let barOrder = [4, 2, 0, 1, 3, 5]

    /// Band centers in Hz.
    static let centers: [Double] = [60, 180, 500, 1300, 3300, 8000]
    /// Treble carries less energy than bass; lift the higher bands so all bars move.
    static let gainDB: [Float] = [0, 1, 3, 5, 8, 11]
    /// Below this the bar is at rest; this much above it the bar is full.
    static let floorDB: Float = -54
    static let rangeDB: Float = 48

    private var filters: [Biquad]
    private var sums = [Float](repeating: 0, count: count)
    private var samples = 0

    public init(sampleRate: Double) {
        filters = Self.centers.map { Biquad(bandPassAt: $0, q: 1.1, sampleRate: sampleRate) }
    }

    /// Mono samples.
    public mutating func process(_ buffer: UnsafeBufferPointer<Float>) {
        for x in buffer { process(x) }
    }

    public mutating func process(_ x: Float) {
        for i in 0..<Self.count {
            let y = filters[i].run(x)
            sums[i] += y * y
        }
        samples += 1
    }

    /// Each band's loudness since the last call, 0…1.
    public mutating func takeLevels() -> [Float] {
        defer {
            sums = [Float](repeating: 0, count: Self.count)
            samples = 0
        }
        guard samples > 0 else { return [Float](repeating: 0, count: Self.count) }
        return (0..<Self.count).map { i in
            let rms = (sums[i] / Float(samples)).squareRoot()
            guard rms > 0 else { return 0 }
            let db = 20 * log10(rms) + Self.gainDB[i]
            return min(1, max(0, (db - Self.floorDB) / Self.rangeDB))
        }
    }
}

/// A band-pass filter with 0 dB at its center (RBJ cookbook).
struct Biquad: Sendable {
    private var b0, b1, b2, a1, a2: Float
    private var x1: Float = 0, x2: Float = 0, y1: Float = 0, y2: Float = 0

    init(bandPassAt hz: Double, q: Double, sampleRate: Double) {
        let w = 2 * Double.pi * hz / sampleRate
        let alpha = sin(w) / (2 * q)
        let a0 = 1 + alpha
        b0 = Float(alpha / a0)
        b1 = 0
        b2 = Float(-alpha / a0)
        a1 = Float(-2 * cos(w) / a0)
        a2 = Float((1 - alpha) / a0)
    }

    mutating func run(_ x: Float) -> Float {
        let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1; x1 = x
        y2 = y1; y1 = y
        return y
    }
}
