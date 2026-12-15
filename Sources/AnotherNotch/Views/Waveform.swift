import AnotherNotchCore
import AppKit
import SwiftUI

/// Six bars like the island's music visualizer: they follow the music's sound when they can
/// (see `MusicLevels`), and otherwise bounce on their own. Still when paused.
///
/// Like the iPhone's, the bars aren't one flat color: the artwork's colors run across them as a
/// soft gradient, and each bar is a little lighter down its middle.
///
/// The bounce runs as Core Animation: the render server plays it, so the app does no
/// work per frame while music plays (a SwiftUI timeline cost a steady few percent CPU).
struct Waveform: NSViewRepresentable {
    let palette: ArtworkTint.Palette
    let animating: Bool

    func makeNSView(context: Context) -> WaveformView { WaveformView() }

    func updateNSView(_ view: WaveformView, context: Context) {
        view.update(palette: palette, animating: animating)
    }
}

final class WaveformView: NSView {
    private let bars = (0..<AudioBands.count).map { _ in CALayer() }
    /// The artwork's colors, left to right, shown through the bars.
    private let tint = CAGradientLayer()
    /// Holds the bars; it masks the colors, so the bars cut the gradient out.
    private let barMask = CALayer()
    private var animating = false
    /// True while the bars follow the music's real sound instead of bouncing on their own.
    private var following = false
    /// Per bar: how long one bounce takes, so the bars never move in step.
    private static let periods: [CFTimeInterval] = [0.55, 0.43, 0.62, 0.37, 0.51, 0.47]
    private static let rest: CGFloat = 0.3

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        tint.startPoint = CGPoint(x: 0, y: 0.5)
        tint.endPoint = CGPoint(x: 1, y: 0.5)
        let colors = CALayer()
        colors.opacity = 1 // the softness is in the palette itself
        colors.addSublayer(tint)
        colors.mask = barMask
        layer?.addSublayer(colors)
        for bar in bars {
            bar.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            bar.backgroundColor = NSColor.black.cgColor
            barMask.addSublayer(bar)
        }
        MainActor.assumeIsolated { MusicLevels.shared.register(self) }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layout() {
        super.layout()
        let w = bounds.width, h = bounds.height
        let n = CGFloat(bars.count)
        let gap = w / (2 * n - 1) // bars as wide as the gaps between them, like the iPhone
        let barWidth = gap
        self.barWidth = barWidth
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for l in [tint.superlayer, tint, barMask].compactMap({ $0 }) { l.frame = bounds }
        for (i, bar) in bars.enumerated() {
            bar.bounds = CGRect(x: 0, y: 0, width: barWidth, height: height(Self.rest))
            bar.position = CGPoint(x: CGFloat(i) * (barWidth + gap) + barWidth / 2, y: h / 2)
            bar.cornerRadius = barWidth * 0.3 // softly squared ends
        }
        CATransaction.commit()
        if animating && !following { bounce() }
    }

    private var barWidth: CGFloat = 0
    /// A bar's height for a level (0…1). Heights, not a vertical scale, so the ends stay round and the
    /// quietest bar is a dot, as on the iPhone.
    private func height(_ level: CGFloat) -> CGFloat { max(barWidth, bounds.height * level) }

    func update(palette: ArtworkTint.Palette, animating: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tint.colors = [palette.leading, palette.trailing].map { NSColor($0).cgColor } // lighter left, deeper right
        CATransaction.commit()
        guard animating != self.animating else { return }
        self.animating = animating
        if following { return }
        animating ? bounce() : settle()
    }

    /// Bar heights from the music (left to right, 0…1), or nil to bounce on their own.
    func show(levels: [Float]?) {
        if let levels {
            if !following {
                following = true
                bars.forEach { $0.removeAllAnimations() }
            }
            CATransaction.begin()
            CATransaction.setAnimationDuration(1.0 / 20) // one tick: the bars glide from update to update
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .linear))
            for (i, bar) in bars.enumerated() where i < levels.count {
                bar.bounds.size.height = height(CGFloat(levels[i]))
            }
            CATransaction.commit()
        } else if following {
            following = false
            animating ? bounce() : settle()
        }
    }

    private func bounce() {
        for (i, bar) in bars.enumerated() {
            let bounce = CABasicAnimation(keyPath: "bounds.size.height")
            bounce.fromValue = height(0.25)
            bounce.toValue = height(1)
            bounce.duration = Self.periods[i]
            bounce.autoreverses = true
            bounce.repeatCount = .infinity
            bounce.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            bounce.timeOffset = Double(i) * 0.17 // start each bar at a different point
            bar.add(bounce, forKey: "bounce")
        }
    }

    /// Settle to rest from wherever each bar is.
    private func settle() {
        for bar in bars {
            let now = bar.presentation()?.bounds.height ?? height(Self.rest)
            bar.removeAllAnimations()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            bar.bounds.size.height = height(Self.rest)
            CATransaction.commit()
            let settle = CABasicAnimation(keyPath: "bounds.size.height")
            settle.fromValue = now
            settle.toValue = height(Self.rest)
            settle.duration = 0.25
            bar.add(settle, forKey: "settle")
        }
    }
}

/// The artwork's colors for the waveform: the average of its left and right halves, brightened
/// so they read on black.
@MainActor
enum ArtworkTint {
    struct Palette: Equatable {
        var leading: Color
        var trailing: Color
        static let plain = Palette(leading: .white, trailing: .white)
    }

    private static var cache: (Data, Palette)?

    static func palette(for data: Data?) -> Palette {
        guard let data else { return .plain }
        if let cache, cache.0 == data { return cache.1 }
        let palette = halves(of: data) ?? .plain
        cache = (data, palette)
        return palette
    }

    /// The artwork's most vivid color, like the iPhone's waveform: each pixel counts by how colorful
    /// and bright it is, so a few vivid pixels win over a large dull or dark area.
    private static func halves(of data: Data) -> Palette? {
        guard let image = NSImage(data: data),
              let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let n = 12
        var pixels = [UInt8](repeating: 0, count: n * n * 4)
        guard let ctx = CGContext(data: &pixels, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
        var r = 0.0, g = 0.0, b = 0.0, total = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let pr = Double(pixels[i]) / 255, pg = Double(pixels[i + 1]) / 255, pb = Double(pixels[i + 2]) / 255
            let hi = max(pr, pg, pb), lo = min(pr, pg, pb)
            let sat = hi > 0 ? (hi - lo) / hi : 0
            let w = sat * sat * hi + 0.002 // a grey or black cover still averages to its own grey
            r += pr * w; g += pg * w; b += pb * w; total += w
        }
        let ns = NSColor(red: r / total, green: g / total, blue: b / total, alpha: 1)
        // Muted, like the iPhone's: a soft wash of the cover's color, fading a little deeper to the right.
        let h = ns.hueComponent, sat = min(ns.saturationComponent * 0.55, 0.4)
        return Palette(leading: Color(nsColor: NSColor(hue: h, saturation: sat * 0.85, brightness: 0.72, alpha: 1)),
                       trailing: Color(nsColor: NSColor(hue: h, saturation: min(sat * 1.1, 0.45), brightness: 0.53, alpha: 1)))
    }
}
