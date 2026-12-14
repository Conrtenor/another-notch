import AnotherNotchCore
import AppKit
import SwiftUI

struct SettingsView: View {
    @Bindable var settings: SettingsStore
    let screenHasNotch: Bool

    var body: some View {
        Form {
            Section {
                Picker("Position", selection: Binding(
                    get: { settings.origin ?? IslandOrigin.preferred(hasNotch: screenHasNotch) },
                    set: { settings.origin = $0 })) {
                    Text(screenHasNotch ? "Notch" : "Top Center").tag(IslandOrigin.topCenter)
                    Text("Left Corner").tag(IslandOrigin.cornerLeft)
                    Text("Right Corner").tag(IslandOrigin.cornerRight)
                }
            } footer: {
                Text(screenHasNotch
                     ? "In a corner the island hides until something happens, and grows out of the corner like on iPhone Duo."
                     : "This display has no notch, so the island hides until something happens.")
                    .foregroundStyle(.secondary)
            }
            Section {
                ForEach(ActivityFilter.userFacingKinds, id: \.self) { kind in
                    Toggle(Self.title(kind), isOn: Binding(
                        get: { settings.enabled.contains(kind) },
                        set: { on in
                            if on { settings.enabled.insert(kind) } else { settings.enabled.remove(kind) }
                        }))
                }
                Toggle("Only Music Apps", isOn: $settings.musicAppsOnly)
                    .disabled(!settings.enabled.contains(.nowPlaying))
                Toggle("Waveform Follows the Music", isOn: $settings.waveformFollowsMusic)
                    .disabled(!settings.enabled.contains(.nowPlaying))
            } header: {
                Text("Show on the Island")
            } footer: {
                Text("Shows what plays in Spotify, Music, Podcasts, TIDAL, Deezer and Amazon Music, not videos or sound from browsers and other apps. To follow the music, the waveform listens to the playing app only, never records it; macOS asks once.")
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle("Open at Login", isOn: $settings.launchAtLogin)
                Toggle("Show in Menu Bar", isOn: $settings.showMenuBarIcon)
                Toggle("Turn Off Another Notch", isOn: $settings.forceDisable)
            } footer: {
                if !settings.showMenuBarIcon {
                    Text("Open Another Notch again to return to these settings.").foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }

    static func title(_ kind: ActivityKind) -> String {
        switch kind {
        case .nowPlaying: "Now Playing"
        case .charging: "Charging"
        case .focus: "Focus"
        }
    }
}

/// The Settings window, created on demand.
@MainActor
final class SettingsWindow {
    private var window: NSWindow?

    func show(settings: SettingsStore, screenHasNotch: Bool) {
        if window == nil {
            let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "Another Notch Settings"
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: SettingsView(settings: settings, screenHasNotch: screenHasNotch))
            w.center()
            window = w
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
