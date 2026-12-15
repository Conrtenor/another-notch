# Another Notch

**The Dynamic Island, on the Mac you already have.** Free, open source and native, written
in SwiftUI.

<p align="center"><img src="media/notch.gif" width="600" alt="The island growing out of a MacBook notch, playing music"></p>

Another Notch turns your MacBook's notch into a Dynamic Island. It grows out of the notch with
the same spring motion as Apple's island, shows what's going on, then tucks itself away again.
It doesn't try to be a dashboard: it does what the iPhone's island does, and tries to look
exactly like it.

## What it shows

- **Now playing.** Album artwork on the left and a six-bar waveform on the right, tinted with
  the artwork's colors. The bars move with the music itself: bass in the middle, treble at the
  edges. Click the island for full controls: play/pause, skip and a progress bar. Click
  anywhere else on the open island to jump to the app that's playing, even if it's hidden.
- **Charging.** A short alert when you plug in, with the battery level and the new solid
  battery icon.
- **Two at once.** When something happens while music plays, the island splits into an island
  and a small bubble, like on iPhone.

It works with Spotify, Music, Podcasts, TIDAL, Deezer and Amazon Music. Videos and sound from
browsers are left out unless you turn off **Only Music Apps**.

## Any Mac, notch or not

| Your Mac | Where the island lives |
|---|---|
| MacBook with a notch | Grows out of the notch. |
| Mac without a notch | Hidden in the top-left or top-right corner until something happens, then grows out of it like the island on iPhone Duo: a dot, a circle, then the pill. Or hangs from the top center. |

Notched Macs can use a corner too: pick it under **Position** in Settings.

<p align="center"><img src="media/corner.gif" width="600" alt="The island in the top-left corner of a Mac without a notch"></p>

## Light on your Mac

No Dock icon. It uses about 20 MB of memory and practically no CPU when idle. While the
waveform follows music it uses about 35 MB and about 1% CPU.

## Install

1. Download `Another-Notch.zip` from [Releases](../../releases) and unzip it.
2. Move **Another Notch** to your Applications folder.
3. Open it. Releases aren't notarized by Apple yet, so the first time macOS says it can't check
   the app. Click **Done**, then open **System Settings → Privacy & Security**, scroll down and
   click **Open Anyway** next to Another Notch. You only do this once.

Requires macOS 14 Sonoma or later, on Apple Silicon or Intel. The waveform following the music needs macOS 14.2 or later;
on older versions the bars bounce on their own.

### Permissions

Another Notch asks for as little as it can:

- **Audio capture** (macOS 14.2+), so the waveform moves with the music. It listens only to
  the app that's playing, never records or saves anything, and doesn't change what you hear.
  If you'd rather not, turn off **Waveform Follows the Music** in Settings.
- **Automation (Music or Spotify)**, only if the main way of reading what's playing stops
  working; Another Notch then asks Music or Spotify directly.

## Settings

Click the capsule icon in the menu bar and choose **Settings…**.

- **Position**: Notch (or Top Center), Left Corner or Right Corner.
- **Show on the Island**: Now Playing, Charging, Only Music Apps, Waveform Follows the Music.
- **Open at Login**, **Show in Menu Bar**, and **Turn Off Another Notch** to hide the island
  without quitting.

If you hide the menu bar icon, open the app again to get back to Settings.

## Build from source

You need Xcode 16 or later (Swift 6).

```bash
git clone https://github.com/Conrtenor/another-notch.git
cd another-notch
swift test
scripts/bundle.sh release
open "build/Another Notch.app"
```

`scripts/bundle.sh debug` builds a debug copy. Launch flags for development:

| Flag | What it does |
|---|---|
| `--demo` | Cycles through every island state with sample music. |
| `--no-notch` | Pretends the display has no notch. |
| `--origin=topCenter`, `cornerLeft` or `cornerRight` | Overrides the position. |

### How it's put together

| Folder | What's inside |
|---|---|
| `Sources/AnotherNotchCore` | The logic: island states, layout, motion, the waveform's sound analysis. No UI, unit tested. |
| `Sources/AnotherNotch` | The app: the island window, SwiftUI views, settings and the sources that feed it. |
| `Sources/MediaRemoteBridge` | A tiny helper that reads what's playing (see below). |

**Now playing.** Since macOS 15.4, Apple's MediaRemote framework only answers Apple-signed
processes. Another Notch ships a small helper that runs inside the system's `/usr/bin/perl`
and streams what's playing back to the app. If that ever stops working, it falls back to
asking Music and Spotify over AppleScript.

**The waveform.** A private Core Audio process tap (macOS 14.2+) listens to the playing app
only. Six band-pass filters split the sound from bass to treble, and each band is measured
against its own recent peak, so quiet and loud songs both move the bars fully.

**Clicks under the notch.** If another app keeps a small window over the notch, the island
lifts itself just above it when your pointer gets there, so your clicks still reach it.

## Contributing

Issues and pull requests are welcome. Please run `swift test` before sending a change. For
anything visual, the goal is to match Apple's island as closely as possible, so a screenshot or
recording of the iPhone or Mac behavior you're matching helps a lot.

## Credits

Built with the help of [Claude](https://claude.ai), Anthropic's AI assistant.

## License

MIT. See [LICENSE](LICENSE). Not affiliated with Apple. Dynamic Island is a trademark of
Apple Inc.
