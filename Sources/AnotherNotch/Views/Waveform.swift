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
    /// A faint light band down the middle of every bar.
    private let sheen = CAGradientLayer()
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
        sheen.startPoint = CGPoint(x: 0, y: 0.5)
        sheen.endPoint = CGPoint(x: 1, y: 0.5)
        sheen.compositingFilter = "screenBlendMode"
        let colors = CALayer()
        colors.addSublayer(tint)
        colors.addSublayer(sheen)
        colors.mask = barMask
        layer?.addSublayer(colors)
        for bar in bars {
            bar.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            bar.transform = CATransform3DMakeScale(1, Self.rest, 1)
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
        let gap = w * 0.09
        let barWidth = (w - (n - 1) * gap) / n
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for l in [tint.superlayer, tint, barMask].compactMap({ $0 }) { l.frame = bounds }
        // One light band per bar: clear at its edges, lighter at its center.
        sheen.frame = bounds
        var stops: [NSNumber] = [], colors: [CGColor] = []
        for i in 0..<bars.count {
            let x0 = CGFloat(i) * (barWidth + gap)
            for (dx, a) in [(0.0, 0.0), (0.5, 0.28), (1.0, 0.0)] as [(CGFloat, CGFloat)] {
                stops.append(NSNumber(value: Double((x0 + dx * barWidth) / max(w, 1))))
                colors.append(NSColor(white: 1, alpha: a).cgColor)
            }
        }
        sheen.locations = stops
        sheen.colors = colors
        for (i, bar) in bars.enumerated() {
            bar.bounds = CGRect(x: 0, y: 0, width: barWidth, height: h)
            bar.position = CGPoint(x: CGFloat(i) * (barWidth + gap) + barWidth / 2, y: h / 2)
            bar.cornerRadius = barWidth / 2
        }
        CATransaction.commit()
    }

    func update(palette: ArtworkTint.Palette, animating: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tint.colors = [palette.leading, palette.trailing].map { NSColor($0).cgColor }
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
                bar.transform = CATransform3DMakeScale(1, CGFloat(levels[i]), 1)
            }
            CATransaction.commit()
        } else if following {
            following = false
            animating ? bounce() : settle()
        }
    }

    private func bounce() {
        for (i, bar) in bars.enumerated() {
            let bounce = CABasicAnimation(keyPath: "transform.scale.y")
            bounce.fromValue = 0.25
            bounce.toValue = 1.0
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
            let now = bar.presentation()?.value(forKeyPath: "transform.scale.y") as? CGFloat ?? Self.rest
            bar.removeAllAnimations()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            bar.transform = CATransform3DMakeScale(1, Self.rest, 1)
            CATransaction.commit()
            let settle = CABasicAnimation(keyPath: "transform.scale.y")
            settle.fromValue = now
            settle.toValue = Self.rest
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

    private static func halves(of data: Data) -> Palette? {
        guard let image = NSImage(data: data),
              let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        var pixels = [UInt8](repeating: 0, count: 8)
        guard let ctx = CGContext(data: &pixels, width: 2, height: 1, bitsPerComponent: 8, bytesPerRow: 8,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 2, height: 1))
        func color(at i: Int) -> Color {
            let ns = NSColor(red: CGFloat(pixels[i]) / 255, green: CGFloat(pixels[i + 1]) / 255,
                             blue: CGFloat(pixels[i + 2]) / 255, alpha: 1)
            return Color(nsColor: NSColor(hue: ns.hueComponent, saturation: min(ns.saturationComponent, 0.8),
                                          brightness: max(ns.brightnessComponent, 0.85), alpha: 1))
        }
        return Palette(leading: color(at: 0), trailing: color(at: 4))
    }
}
