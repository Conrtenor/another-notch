import Testing
@testable import AnotherNotchCore

@Test func pluggingInStartsChargingAlert() {
    #expect(PowerTransition.event(wasOnAC: false, isOnAC: true, percent: 64)
            == .started(Activity(kind: .charging, payload: .charging(percent: 64))))
}

@Test(arguments: [(true, true), (true, false), (false, false)])
func otherTransitionsAreSilent(was: Bool, now: Bool) {
    #expect(PowerTransition.event(wasOnAC: was, isOnAC: now, percent: 50) == nil)
}
