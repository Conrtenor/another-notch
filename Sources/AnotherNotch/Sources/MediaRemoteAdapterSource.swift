import AnotherNotchCore
import AppKit

/// Now playing from MediaRemote, through the bundled helper hosted by /usr/bin/perl
/// (since macOS 15.4 MediaRemote only answers Apple-signed processes).
enum MediaRemoteAdapter {
    @MainActor static func makeSource() -> (any NowPlayingSource)? {
        guard let script = Bundle.main.url(forResource: "nowplaying", withExtension: "pl"),
              let helper = Bundle.main.url(forResource: "libMediaRemoteBridge", withExtension: "dylib") else { return nil }
        return HelperNowPlayingSource(
            executable: URL(fileURLWithPath: "/usr/bin/perl"),
            streamArguments: [script.path, helper.path, "anotch_stream"],
            commandArguments: [script.path, helper.path, "anotch_command"],
            bundleForPID: { pid in
                // Helpers (a browser's media process, an app's XPC service) report their own pid;
                // the app they belong to is what decides whether the island shows them.
                NSRunningApplication(processIdentifier: pid_t(pid))?.bundleIdentifier
            })
    }
}
