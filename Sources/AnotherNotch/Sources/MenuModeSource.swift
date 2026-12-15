import AnotherNotchCore
import AppKit

/// Detects "menu mode": a menu bar menu is open and the user is moving between menus.
/// It only looks while the pointer is in the menu bar or a menu is already open,
/// so it costs nothing while you work in windows.
@MainActor
final class MenuModeSource {
    private let send: (IslandEvent) -> Void
    private let menuBarBand: () -> CGRect
    /// Menu mode changes nothing on a notched Mac, so there it never looks at the windows.
    private let isNeeded: () -> Bool
    private var monitor: Any?
    private var timer: Timer?
    private var inMenuMode = false

    init(menuBarBand: @escaping () -> CGRect, isNeeded: @escaping () -> Bool, send: @escaping (IslandEvent) -> Void) {
        self.menuBarBand = menuBarBand
        self.isNeeded = isNeeded
        self.send = send
    }

    func start() {
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }
    }

    private func pointerMoved() {
        guard timer == nil, isNeeded(), menuBarBand().contains(NSEvent.mouseLocation) else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        check()
    }

    private func check() {
        let open = Self.menuIsOpen()
        if open != inMenuMode {
            inMenuMode = open
            send(.menuMode(open))
        }
        if !open, !menuBarBand().contains(NSEvent.mouseLocation) {
            timer?.invalidate()
            timer = nil
        }
    }

    /// True when any app shows a window at the pop-up menu level (an open menu bar menu).
    static func menuIsOpen() -> Bool {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return false }
        let menuLevel = Int(CGWindowLevelForKey(.popUpMenuWindow))
        return windows.contains { ($0[kCGWindowLayer as String] as? Int) == menuLevel }
    }
}
