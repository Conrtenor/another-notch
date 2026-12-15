import AnotherNotchCore
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: IslandController?
    private var demo: DemoMode?
    private var nowPlaying: NowPlayingCoordinator?
    private var power: PowerSource?
    private var menuMode: MenuModeSource?
    private let settings = SettingsStore()
    private let settingsWindow = SettingsWindow()
    private lazy var menuBarItem = MenuBarItem { [weak self] in self?.openSettings() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = LaunchOptions(CommandLine.arguments)
        let controller = IslandController(origin: args.origin ?? settings.origin, forceNoNotch: args.noNotch)
        self.controller = controller
        applySettings()
        controller.start()
        settings.onChange = { [weak self] in self?.applySettings() }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak controller] _ in
            MainActor.assumeIsolated { controller?.rebuild() }
        }

        menuMode = MenuModeSource(menuBarBand: { [weak controller] in controller?.menuBarBand ?? .zero },
                                  isNeeded: { [weak controller] in controller?.model.tucksInMenuMode ?? false }) { [weak controller] in
            controller?.send($0)
        }
        menuMode?.start()

        if args.demo {
            controller.enabledKinds = Set(ActivityKind.allCases)
            let demo = DemoMode(controller: controller)
            self.demo = demo
            demo.start()
            return
        }

        let nowPlaying = NowPlayingCoordinator(
            sources: [MediaRemoteAdapter.makeSource(), ScriptingNowPlayingSource()].compactMap { $0 },
            send: { [weak controller] in controller?.send($0) },
            schedule: { delay, work in
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { MainActor.assumeIsolated { work() } }
            })
        self.nowPlaying = nowPlaying
        let musicOnly = settings.musicAppsOnly
        nowPlaying.allowsApp = { MediaApps.allows($0, musicAppsOnly: musicOnly) }
        controller.onMediaCommand = { [weak nowPlaying] command in
            switch command {
            case .previous: nowPlaying?.previous()
            case .togglePlayPause: nowPlaying?.togglePlayPause()
            case .next: nowPlaying?.next()
            }
        }
        nowPlaying.start()

        let send: (IslandEvent) -> Void = { [weak controller] in controller?.send($0) }
        power = PowerSource(send: send)
        power?.start()
    }

    /// Opening the app again (e.g. from Finder) shows Settings, which matters when the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return false
    }

    private func openSettings() {
        settingsWindow.show(settings: settings, screenHasNotch: controller?.displayHasNotch ?? false)
    }

    private func applySettings() {
        guard let controller else { return }
        if controller.originChoice != settings.origin, !LaunchOptions(CommandLine.arguments).hasOriginOverride {
            controller.originChoice = settings.origin
        }
        controller.enabledKinds = settings.enabled
        controller.isEnabled = !settings.forceDisable && !RealIslandCheck.hasRealIsland
        menuBarItem.setVisible(settings.showMenuBarIcon)
        // Setting the rule re-applies it to whatever is playing now.
        let musicOnly = settings.musicAppsOnly
        nowPlaying?.allowsApp = { MediaApps.allows($0, musicAppsOnly: musicOnly) }
        MusicLevels.shared.enabled = settings.waveformFollowsMusic
    }
}

/// Debug launch flags: --demo, --no-notch, --origin=<topCenter|cornerLeft|cornerRight>.
struct LaunchOptions {
    var demo = false
    var noNotch = false
    var origin: IslandOrigin?
    var hasOriginOverride: Bool { origin != nil }

    init(_ args: [String]) {
        for a in args {
            if a == "--demo" { demo = true }
            if a == "--no-notch" { noNotch = true }
            if a.hasPrefix("--origin=") { origin = IslandOrigin(rawValue: String(a.dropFirst(9))) }
        }
    }
}
