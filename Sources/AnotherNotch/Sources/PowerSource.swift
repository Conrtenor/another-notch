import AnotherNotchCore
import Foundation
import IOKit.ps

/// Watches the power adapter and sends a charging alert when the Mac is plugged in.
@MainActor
final class PowerSource {
    private let send: (IslandEvent) -> Void
    private var onAC: Bool
    private var runLoopSource: CFRunLoopSource?

    init(send: @escaping (IslandEvent) -> Void) {
        self.send = send
        self.onAC = Self.read().onAC
    }

    func start() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let me = Unmanaged<PowerSource>.fromOpaque(ctx).takeUnretainedValue()
            MainActor.assumeIsolated { me.changed() }
        }, context)?.takeRetainedValue() else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        runLoopSource = source
    }

    private func changed() {
        let now = Self.read()
        if let event = PowerTransition.event(wasOnAC: onAC, isOnAC: now.onAC, percent: now.percent) {
            send(event)
        }
        onAC = now.onAC
    }

    private static func read() -> (onAC: Bool, percent: Int) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return (true, 100) }
        let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?
        let onAC = type == kIOPMACPowerKey
        var percent = 100
        if let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] {
            for ps in list {
                guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                      let cur = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0
                else { continue }
                percent = cur * 100 / max
            }
        }
        return (onAC, percent)
    }
}
