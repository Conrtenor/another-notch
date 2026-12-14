import AppKit

/// The small menu bar icon with Settings and Quit.
@MainActor
final class MenuBarItem: NSObject {
    private var item: NSStatusItem?
    private let openSettings: () -> Void

    init(openSettings: @escaping () -> Void) {
        self.openSettings = openSettings
    }

    func setVisible(_ visible: Bool) {
        if visible, item == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.image = NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "Another Notch")
            let menu = NSMenu()
            let settings = NSMenuItem(title: "Settings…", action: #selector(settingsClicked), keyEquivalent: ",")
            settings.target = self
            menu.addItem(settings)
            menu.addItem(.separator())
            menu.addItem(NSMenuItem(title: "Quit Another Notch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
            item.menu = menu
            self.item = item
        } else if !visible, let item {
            NSStatusBar.system.removeStatusItem(item)
            self.item = nil
        }
    }

    @objc private func settingsClicked() { openSettings() }
}
