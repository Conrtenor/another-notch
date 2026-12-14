import CoreGraphics
import Testing
@testable import AnotherNotchCore

private let island = CGRect(x: 500, y: 0, width: 500, height: 214) // top-left coordinates, like the window list
private let base = 26

@Test func noCoverKeepsTheBaseLevel() {
    let menuBar = WindowLevel.Window(layer: 24, bounds: CGRect(x: 0, y: 0, width: 1512, height: 33), ownedByUs: false)
    #expect(WindowLevel.level(base: base, island: island, windows: [menuBar]) == base)
}

@Test func liftsAboveASmallWindowOverTheNotch() {
    let cover = WindowLevel.Window(layer: 1000, bounds: CGRect(x: 653, y: 0, width: 205, height: 37), ownedByUs: false)
    #expect(WindowLevel.level(base: base, island: island, windows: [cover]) == 1001)
}

@Test func ignoresOurOwnAndFarAwayWindows() {
    let ours = WindowLevel.Window(layer: 2000, bounds: island, ownedByUs: true)
    let elsewhere = WindowLevel.Window(layer: 1000, bounds: CGRect(x: 1200, y: 0, width: 100, height: 30), ownedByUs: false)
    #expect(WindowLevel.level(base: base, island: island, windows: [ours, elsewhere]) == base)
}

@Test func neverLiftsAboveFullScreenWindowsLikeTheScreenSaver() {
    let saver = WindowLevel.Window(layer: 1000, bounds: CGRect(x: 0, y: 0, width: 1512, height: 982), ownedByUs: false)
    #expect(WindowLevel.level(base: base, island: island, windows: [saver]) == base)
}
