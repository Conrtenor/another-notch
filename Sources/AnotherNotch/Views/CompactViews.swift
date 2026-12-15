import AnotherNotchCore
import SwiftUI

/// Compact state: content sits in the "wings" either side of the notch.
struct CompactContent: View {
    static let artworkSize: CGFloat = 20
    let activity: Activity
    /// Distance from the island's side to the artwork and the waveform.
    var edge: CGFloat = 12

    var body: some View {
        if case .nowPlaying(let info) = activity.payload {
            HStack {
                Artwork(data: info.artwork, size: Self.artworkSize, radius: 5)
                    .id(info.title) // a new track's artwork blurs in over the old one
                    .transition(.blurReplace)
                    .animation(IslandStyle.trackChange, value: info.title)
                Spacer(minLength: 0)
                Waveform(palette: ArtworkTint.palette(for: info.artwork), animating: info.isPlaying)
                    .frame(width: 18, height: 14)
            }
            .padding(.horizontal, edge)
        }
    }
}

/// Alert state: a label on the left wing, a value on the right, like the iPhone's charging alert.
struct AlertContent: View {
    let activity: Activity

    var body: some View {
        HStack(spacing: 8) {
            leading
            Spacer(minLength: 0)
            trailing
        }
        .font(IslandStyle.label)
        .foregroundStyle(IslandStyle.text)
        .padding(.horizontal, 14)
        .lineLimit(1)
    }

    @ViewBuilder private var leading: some View {
        switch activity.payload {
        case .charging:
            Text("Charging")
        case .focus(let name, _):
            HStack(spacing: 6) {
                Image(systemName: "moon.fill").foregroundStyle(IslandStyle.focus)
                Text(name)
            }
        case .nowPlaying(let info):
            Artwork(data: info.artwork, size: 20, radius: 5)
        }
    }

    @ViewBuilder private var trailing: some View {
        switch activity.payload {
        case .charging(let percent):
            HStack(spacing: 6) {
                Text("\(percent)%").foregroundStyle(IslandStyle.charging)
                ChargingBattery(percent: percent)
            }
        case .focus(_, let isOn):
            Text(isOn ? "On" : "Off").foregroundStyle(IslandStyle.secondaryText)
        case .nowPlaying(let info):
            Waveform(palette: ArtworkTint.palette(for: info.artwork), animating: info.isPlaying).frame(width: 18, height: 14)
        }
    }
}

/// The iOS 27 battery: a solid body with no outline, the charge as a brighter fill over a dim
/// track, and a small cap on the right. No bolt, as on the iPhone.
struct ChargingBattery: View {
    let percent: Int
    var color: Color = IslandStyle.charging

    var body: some View {
        HStack(spacing: 1.5) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4.5, style: .continuous).fill(color.opacity(0.35))
                GeometryReader { g in
                    Rectangle().fill(color)
                        .frame(width: g.size.width * CGFloat(min(100, max(0, percent))) / 100)
                }
            }
            .frame(width: 25, height: 12)
            .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
            UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0,
                                   bottomTrailingRadius: 1.5, topTrailingRadius: 1.5, style: .continuous)
                .fill(percent >= 100 ? color : color.opacity(0.35))
                .frame(width: 1.5, height: 4.5)
        }
        .accessibilityElement()
        .accessibilityLabel("Charging, \(percent) percent")
    }
}


/// The small circle beside the island in the split state.
struct BubbleContent: View {
    let activity: Activity

    var body: some View {
        if case .nowPlaying(let info) = activity.payload {
            Waveform(palette: ArtworkTint.palette(for: info.artwork), animating: info.isPlaying)
                .frame(width: 12, height: 10)
        }
    }
}

struct Artwork: View {
    let data: Data?
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        Group {
            if let data, let image = ArtworkImage.image(for: data) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.white.opacity(0.15)
                    Image(systemName: "music.note").font(.system(size: size * 0.5, weight: .semibold))
                        .foregroundStyle(IslandStyle.secondaryText)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Decoded artwork, kept for the last two tracks (the old one is still on screen while the
/// new one blurs in), so a redraw never decodes the JPEG again.
@MainActor
enum ArtworkImage {
    private static var recent: [(Data, NSImage)] = []

    static func image(for data: Data) -> NSImage? {
        if let hit = recent.first(where: { $0.0 == data }) { return hit.1 }
        guard let image = NSImage(data: data) else { return nil }
        recent.insert((data, image), at: 0)
        if recent.count > 2 { recent.removeLast() }
        return image
    }
}
