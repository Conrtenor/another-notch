import AnotherNotchCore
import AppKit

extension ScreenInfo {
    init(_ screen: NSScreen) {
        let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
        let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
        let builtIn = CGDisplayIsBuiltin(id) != 0
        self.init(
            frame: screen.frame,
            safeTopInset: screen.safeAreaInsets.top,
            auxLeft: screen.auxiliaryTopLeftArea,
            auxRight: screen.auxiliaryTopRightArea,
            menuBarHeight: menuBar > 0 ? menuBar : NSStatusBar.system.thickness,
            cornerRadius: builtIn ? 10 : 0)
    }
}

extension NSScreen {
    /// The one display the island lives on: the Mac's own screen. With the lid closed (clamshell) it is
    /// no longer listed, so the primary display takes over; other external displays never get one.
    static var forIsland: NSScreen? {
        screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber).map { CGDisplayIsBuiltin($0.uint32Value) != 0 } ?? false }
            ?? screens.first
    }
}
