import AnotherNotchCore
import Foundation
import Observation
import ServiceManagement

/// User settings, saved in UserDefaults. `onChange` fires after any change.
@MainActor @Observable
final class SettingsStore {
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private let defaults = UserDefaults.standard

    /// Where the island lives; nil means the display's default (the notch, or the left corner).
    var origin: IslandOrigin? { didSet { defaults.set(origin?.rawValue, forKey: "origin"); onChange?() } }
    var enabled: Set<ActivityKind> {
        didSet { defaults.set(enabled.map(\.rawValue), forKey: "enabled"); onChange?() }
    }
    var showMenuBarIcon: Bool { didSet { defaults.set(showMenuBarIcon, forKey: "showMenuBarIcon"); onChange?() } }
    var musicAppsOnly: Bool { didSet { defaults.set(musicAppsOnly, forKey: "musicAppsOnly"); onChange?() } }
    /// The waveform follows the music's sound (macOS asks once to let the app hear other apps' audio).
    var waveformFollowsMusic: Bool { didSet { defaults.set(waveformFollowsMusic, forKey: "waveformFollowsMusic"); onChange?() } }
    var forceDisable: Bool { didSet { defaults.set(forceDisable, forKey: "forceDisable"); onChange?() } }
    var launchAtLogin: Bool {
        didSet {
            guard launchAtLogin != (SMAppService.mainApp.status == .enabled) else { return }
            do {
                if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Another Notch: launch at login change failed: \(error)")
                launchAtLogin = SMAppService.mainApp.status == .enabled
            }
        }
    }

    init() {
        origin = defaults.string(forKey: "origin").flatMap(IslandOrigin.init(rawValue:)) // the retired "appleLogo" reads as nil
        enabled = (defaults.stringArray(forKey: "enabled")?.compactMap(ActivityKind.init(rawValue:)))
            .map(Set.init) ?? Set(ActivityFilter.userFacingKinds)
        showMenuBarIcon = defaults.object(forKey: "showMenuBarIcon") as? Bool ?? true
        forceDisable = defaults.bool(forKey: "forceDisable")
        musicAppsOnly = defaults.object(forKey: "musicAppsOnly") as? Bool ?? true
        waveformFollowsMusic = defaults.object(forKey: "waveformFollowsMusic") as? Bool ?? true
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
