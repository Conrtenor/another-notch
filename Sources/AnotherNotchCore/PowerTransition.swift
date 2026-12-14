/// Decides when a power-source change deserves an island alert: only on plugging in.
public enum PowerTransition {
    public static func event(wasOnAC: Bool, isOnAC: Bool, percent: Int) -> IslandEvent? {
        guard !wasOnAC, isOnAC else { return nil }
        return .started(Activity(kind: .charging, payload: .charging(percent: percent)))
    }
}
