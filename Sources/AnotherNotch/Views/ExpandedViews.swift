import AnotherNotchCore
import SwiftUI

/// Expanded state: the full now-playing card.
struct ExpandedContent: View {
    let activity: Activity
    let topInset: CGFloat
    let command: (MediaCommand) -> Void
    /// A click anywhere on the card but its buttons brings up the app that's playing.
    let openApp: () -> Void

    var body: some View {
        if case .nowPlaying(let info) = activity.payload {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    HStack(spacing: 12) {
                        Artwork(data: info.artwork, size: 52, radius: 10)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(info.title).font(IslandStyle.title).foregroundStyle(IslandStyle.text)
                            Text(info.artist).font(IslandStyle.subtitle).foregroundStyle(IslandStyle.secondaryText)
                        }
                        .lineLimit(1)
                    }
                    .id(info.title) // a new track blurs in over the old one; the island stays put
                    .transition(.blurReplace)
                    .animation(IslandStyle.trackChange, value: info.title)
                    Spacer(minLength: 0)
                    Waveform(palette: ArtworkTint.palette(for: info.artwork), animating: info.isPlaying)
                        .frame(width: 24, height: 14)
                }
                Progress(info: info)
                HStack(spacing: 36) {
                    control("backward.fill", 18, .previous)
                    control(info.isPlaying ? "pause.fill" : "play.fill", 24, .togglePlayPause)
                    control("forward.fill", 18, .next)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, max(topInset, 14))
            .padding(.bottom, 14)
            .contentShape(Rectangle())
            .onTapGesture(perform: openApp) // the buttons inside take their own clicks first
        }
    }

    private func control(_ symbol: String, _ size: CGFloat, _ c: MediaCommand) -> some View {
        Button { command(c) } label: {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(IslandStyle.text)
                .frame(width: 36, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct Progress: View {
    let info: NowPlayingInfo

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            bar(elapsed: info.currentElapsed(at: context.date))
        }
    }

    private func bar(elapsed: TimeInterval?) -> some View {
        let fraction: CGFloat = {
            guard let d = info.duration, d > 0, let e = elapsed else { return 0 }
            return CGFloat(min(max(e / d, 0), 1))
        }()
        return HStack(spacing: 8) {
            Text(format(elapsed))
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.2))
                    Capsule().fill(Color.white).frame(width: geo.size.width * fraction)
                }
            }
            .frame(height: 4)
            Text("-" + format(info.duration.map { $0 - (elapsed ?? 0) }))
        }
        .font(.system(size: 10, weight: .medium).monospacedDigit())
        .foregroundStyle(IslandStyle.secondaryText)
    }

    private func format(_ t: TimeInterval?) -> String {
        guard let t, t.isFinite else { return "--:--" }
        let s = max(Int(t), 0)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
