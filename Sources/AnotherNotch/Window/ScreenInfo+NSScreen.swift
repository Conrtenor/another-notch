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
