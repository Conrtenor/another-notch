import Foundation

/// Turns six band levels into six bar heights with some drama: each band is measured against its
/// own recent peak, so quiet and loud songs both use the full range; the middle bars react
/// strongly and can reach full height, while the side bars stay low and calm.
public struct WaveformDynamics: Sendable {
    /// The shortest a bar gets, as a fraction of the full height.
    public static let minHeight: Float = 0.18
    /// Per bar, left to right: the tallest it can get,
    public static let caps: [Float] = [0.42, 0.72, 1, 1, 0.72, 0.42]
    /// how much it amplifies,
    static let gains: [Float] = [0.8, 1, 1.25, 1.25, 1, 0.8]
    /// and its response curve: below 1 jumps at small changes, above 1 needs a real hit.
    static let curves: [Float] = [1.6, 1.15, 0.9, 0.9, 1.15, 1.6]
    /// A band's level is read within this window below its recent peak (≈ 10 dB).
    static let window: Float = 0.2
    /// The remembered peak fades by this much each step (≈ 8 s to halve at 20 steps a second).
    static let peakDecay: Float = 0.9955
    static let peakFloor: Float = 0.05

    private var peaks = [Float](repeating: peakFloor, count: AudioBands.count)

    public init() {}

    /// Band levels (as `AudioBands` gives them) in; bar heights, left to right, out.
    public mutating func step(_ levels: [Float]) -> [Float] {
        var norm = [Float](repeating: 0, count: AudioBands.count)
        for i in 0..<AudioBands.count {
            let l = i < levels.count ? levels[i] : 0
            peaks[i] = max(l, max(Self.peakFloor, peaks[i] * Self.peakDecay))
            let lo = max(0, peaks[i] - Self.window)
            norm[i] = min(1, max(0, (l - lo) / max(peaks[i] - lo, 0.001)))
        }
        return (0..<AudioBands.count).map { bar in
            let n = norm[AudioBands.barOrder[bar]]
            let shaped = min(1, Self.gains[bar] * pow(n, Self.curves[bar]))
            return Self.minHeight + (Self.caps[bar] - Self.minHeight) * shaped
        }
    }
}
