import AnotherNotchCore
import AppKit
import Observation
import SwiftUI

enum MediaCommand { case previous, togglePlayPause, next }

extension IslandEvent {
    var name: String { String(String(describing: self).prefix { $0 != "(" }) }
}

/// Owns the island's state, its window, and the timers and mouse tracking around it.
/// Every activity source talks to the island through `send(_:)`.
@MainActor @Observable
final class IslandController {
    private(set) var model: IslandModel
    private(set) var screen: ScreenInfo
    /// The panel's frame in screen coordinates; views position the island relative to it.
    private(set) var panelFrame: CGRect = .zero
    /// The user's choice; nil means the display's default.
    var originChoice: IslandOrigin? { didSet { rebuild() } }
    private(set) var origin: IslandOrigin
    /// Whether the display itself has a notch (the island ignores it when it lives in a corner).
    private(set) var displayHasNotch: Bool
    var forceNoNotch: Bool
    var onMediaCommand: ((MediaCommand) -> Void)?
    /// Activities the user has switched on; events for the rest are dropped.
    var enabledKinds: Set<ActivityKind> = Set(ActivityKind.allCases) {
        didSet {
            for kind in oldValue.subtracting(enabledKinds) { model.apply(.ended(kind), now: Date()) }
        }
    }
    /// When false the island is not shown at all.
    var isEnabled = true {
        didSet {
            guard isEnabled != oldValue else { return }
            if isEnabled { show() } else { panel?.orderOut(nil) }
        }
    }

    @ObservationIgnored private var panel: IslandPanel?
    @ObservationIgnored private var tickTimer: Timer?
    @ObservationIgnored private var monitors: [Any] = []
    /// The pointer is over the island (drives the hover lift).
    private(set) var pointerInside = false

    var presentation: Presentation { model.presentation }
    @ObservationIgnored private static let logEvents = ProcessInfo.processInfo.environment["ANOTCH_LOG"] != nil
    var isFlush: Bool { IslandLayout.isFlush(origin: origin, on: screen) }

    init(origin: IslandOrigin?, forceNoNotch: Bool) {
        self.originChoice = origin
        self.forceNoNotch = forceNoNotch
        let raw = Self.currentScreenInfo(forceNoNotch: forceNoNotch)
        let resolved = origin ?? .preferred(hasNotch: raw.hasNotch)
        self.displayHasNotch = raw.hasNotch
        self.origin = resolved
        let info = raw.forOrigin(resolved)
        self.screen = info
        self.model = IslandModel(hasNotch: info.hasNotch, origin: resolved)
    }

    func start() {
        rebuild()
        installMouseMonitors()
    }

    func send(_ event: IslandEvent) {
        guard ActivityFilter.allows(event, enabled: enabledKinds) else { return }
        if Self.logEvents { NSLog("Another Notch event: %@", Self.describe(event)) }
        model.apply(event, now: Date())
        switch event {
        case .started(let a), .updated(let a):
            if case .nowPlaying(let info) = a.payload { MusicLevels.shared.follow(bundleID: info.bundleID, playing: info.isPlaying) }
        case .ended(.nowPlaying):
            MusicLevels.shared.follow(bundleID: nil, playing: false)
        default: break
        }
        scheduleTick()
        updateMousePassthrough()
    }

    /// Re-reads the display and rebuilds the window. Called on display changes and origin changes.
    func rebuild() {
        let raw = Self.currentScreenInfo(forceNoNotch: forceNoNotch)
        displayHasNotch = raw.hasNotch
        origin = originChoice ?? .preferred(hasNotch: raw.hasNotch)
        screen = raw.forOrigin(origin)
        model.reconfigure(hasNotch: screen.hasNotch, origin: origin)
        let bounds = IslandLayout.maxBounds(origin: origin, on: screen)
            .insetBy(dx: -24, dy: -24)
            .intersection(screen.frame)
        panelFrame = bounds

        if let panel {
            panel.setFrame(bounds, display: true)
        } else {
            let panel = IslandPanel(contentRect: bounds)
            panel.contentView = IslandHostingView(rootView: IslandView(controller: self))
            self.panel = panel
            if isEnabled { show() }
        }
        liftAboveNotchCovers()
        updateMousePassthrough()
    }

    /// Orders the panel in, into the space above all desktops so it doesn't slide when they switch.
    private func show() {
        guard let panel else { return }
        panel.orderFrontRegardless()
        FixedSpace.shared?.adopt(panel)
    }

    /// Converts a screen-space rect to the panel's top-left-origin SwiftUI space.
    func local(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX - panelFrame.minX, y: panelFrame.maxY - r.maxY, width: r.width, height: r.height)
    }

    /// The menu bar's strip at the top of the island's screen.
    var menuBarBand: CGRect {
        CGRect(x: screen.frame.minX, y: screen.frame.maxY - screen.menuBarHeight,
               width: screen.frame.width, height: screen.menuBarHeight)
    }

    /// Where a compact pill sits, for a hidden corner island that hasn't shown anything yet.
    var restingPillFrame: CGRect {
        IslandLayout.frame(for: .compact(Activity(kind: .charging, payload: .charging(percent: 0))), origin: origin, on: screen)
    }
    var mainFrame: CGRect { IslandLayout.frame(for: presentation, origin: origin, on: screen) }
    var bubbleFrame: CGRect? { IslandLayout.bubbleFrame(for: presentation, origin: origin, on: screen) }

    private var hitRect: CGRect? {
        switch presentation {
        case .hidden, .idleNotch, .tucked: return nil
        default:
            var r = mainFrame
            if let b = bubbleFrame { r = r.union(b) }
            return r.insetBy(dx: -2, dy: -2)
        }
    }

    private func scheduleTick() {
        tickTimer?.invalidate()
        guard let deadline = model.nextDeadline else { return }
        let timer = Timer(fire: deadline, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.send(.tick) }
        }
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func installMouseMonitors() {
        let moved: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: moved, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.updateMousePassthrough() }
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: moved, handler: { [weak self] e in
            MainActor.assumeIsolated { self?.updateMousePassthrough() }
            return e
        }) { monitors.append(m) }
        // Clicks anywhere outside our app collapse the expanded island.
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .leftMouseUp, .rightMouseUp], handler: { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, case .expanded = self.presentation else { return }
                // A click on the wallpaper starts macOS's reveal-desktop slide when the button comes up, and
                // the window server holds our frames for its first ~0.3 s: a collapse started then freezes and
                // jumps to the end. Starting after it lets the whole collapse play.
                if event.type == .leftMouseDown || event.type == .rightMouseDown {
                    self.desktopClick = Self.clickIsOnDesktop()
                    if !self.desktopClick { self.send(.clickedOutside) }
                    return
                }
                guard self.desktopClick else { return }
                self.desktopClick = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                    MainActor.assumeIsolated {
                        guard let self, case .expanded = self.presentation else { return }
                        self.send(.clickedOutside)
                    }
                }
            }
        }) { monitors.append(m) }
    }

    private var desktopClick = false

    /// True when the pointer is over the wallpaper or desktop icons, not over any app's window.
    private static func clickIsOnDesktop() -> Bool {
        let n = NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0)
        guard n > 0, let info = (CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(n)) as? [[String: Any]])?.first,
              let layer = info[kCGWindowLayer as String] as? Int else { return true }
        return layer < Int(CGWindowLevelForKey(.normalWindow))
    }

    /// Brings the app that's playing to the front, unhiding it (or launching it), and closes the island.
    func openPlayingApp() {
        guard case .expanded(let a) = presentation, case .nowPlaying(let info) = a.payload,
              let id = info.bundleID,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
        NSRunningApplication.runningApplications(withBundleIdentifier: id).forEach { $0.unhide() }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config)
        send(.clickedOutside)
    }

    /// Goes above any small window another app keeps over the notch, so clicks there reach the island.
    private func liftAboveNotchCovers() {
        guard let panel, let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                                kCGNullWindowID) as? [[String: Any]] else { return }
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        let island = CGRect(x: panel.frame.minX, y: top - panel.frame.maxY, width: panel.frame.width, height: panel.frame.height)
        let me = ProcessInfo.processInfo.processIdentifier
        let windows = list.compactMap { w -> AnotherNotchCore.WindowLevel.Window? in
            guard let layer = w[kCGWindowLayer as String] as? Int,
                  let b = w[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: b) else { return nil }
            return AnotherNotchCore.WindowLevel.Window(layer: layer, bounds: bounds, ownedByUs: (w[kCGWindowOwnerPID as String] as? pid_t) == me)
        }
        let level = AnotherNotchCore.WindowLevel.level(base: Int(NSWindow.Level.statusBar.rawValue) + 1, island: island, windows: windows)
        if panel.level.rawValue != level { panel.level = NSWindow.Level(rawValue: level) }
    }

    private func updateMousePassthrough() {
        let inside = isEnabled && (hitRect?.contains(NSEvent.mouseLocation) ?? false)
        // Only on change: setting it is a window-server round trip, and this runs on every mouse move.
        if let panel, panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
        if inside != pointerInside {
            if inside { liftAboveNotchCovers() }
            pointerInside = inside
            model.apply(inside ? .pointerEntered : .pointerLeft, now: Date())
            scheduleTick()
        }
    }

    private static func describe(_ e: IslandEvent) -> String {
        switch e {
        case .started(let a), .updated(let a):
            if case .nowPlaying(let i) = a.payload { return "\(e.name) nowPlaying '\(i.title)' playing=\(i.isPlaying)" }
            return "\(e.name) \(a.kind)"
        default: return e.name
        }
    }

    private static func currentScreenInfo(forceNoNotch: Bool) -> ScreenInfo {
        guard let screen = NSScreen.forIsland else {
            return ScreenInfo(frame: .zero, safeTopInset: 0, auxLeft: nil, auxRight: nil, menuBarHeight: 24, cornerRadius: 0)
        }
        var info = ScreenInfo(screen)
        if forceNoNotch {
            info.auxLeft = nil
            info.auxRight = nil
            info.safeTopInset = 0
        }
        return info
    }
}
