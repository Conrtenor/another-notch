/// Drops events for activities the user switched off in Settings.
public enum ActivityFilter {
    /// The activities v1 can actually show, in Settings order. (Focus has no source yet.)
    public static let userFacingKinds: [ActivityKind] = [.nowPlaying, .charging]

    public static func allows(_ event: IslandEvent, enabled: Set<ActivityKind>) -> Bool {
        switch event {
        case .started(let a), .updated(let a): enabled.contains(a.kind)
        default: true
        }
    }
}
