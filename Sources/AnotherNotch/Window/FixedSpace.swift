import AppKit

/// A window-server space above every desktop. A window in it stays put while desktops slide
/// past (a window that only joins all Spaces slides out and back in with each switch), and it
/// stays above full-screen apps.
///
/// Uses private SkyLight calls, looked up at runtime: if a macOS release drops them, `shared`
/// is nil and the panel simply behaves like any all-Spaces window.
@MainActor
final class FixedSpace {
    static let shared = FixedSpace()

    private typealias DefaultConnection = @convention(c) () -> Int32
    private typealias SpaceCreate = @convention(c) (Int32, Int32, CFDictionary?) -> UInt64
    private typealias SpaceSetLevel = @convention(c) (Int32, UInt64, Int32) -> Int32
    private typealias SpacesCall = @convention(c) (Int32, CFArray) -> Int32
    private typealias WindowsSpacesCall = @convention(c) (Int32, CFArray, CFArray) -> Int32

    private let connection: Int32
    private let space: UInt64
    private let addWindows: WindowsSpacesCall

    private init?() {
        guard let lib = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY) else { return nil }
        func fn<T>(_ name: String, _: T.Type) -> T? {
            dlsym(lib, name).map { unsafeBitCast($0, to: T.self) }
        }
        guard let main = fn("SLSMainConnectionID", DefaultConnection.self),
              let create = fn("SLSSpaceCreate", SpaceCreate.self),
              let setLevel = fn("SLSSpaceSetAbsoluteLevel", SpaceSetLevel.self),
              let show = fn("SLSShowSpaces", SpacesCall.self),
              let add = fn("SLSAddWindowsToSpaces", WindowsSpacesCall.self)
        else { return nil }

        connection = main()
        space = create(connection, 1, nil)
        guard space != 0 else { return nil }
        _ = setLevel(connection, space, Int32.max)
        _ = show(connection, [NSNumber(value: space)] as CFArray)
        addWindows = add
    }

    /// Moves the window into the fixed space. Needs a window number, so call it each time
    /// the window is ordered in.
    func adopt(_ window: NSWindow) {
        guard window.windowNumber > 0 else { return }
        _ = addWindows(connection, [NSNumber(value: window.windowNumber)] as CFArray, [NSNumber(value: space)] as CFArray)
    }
}
