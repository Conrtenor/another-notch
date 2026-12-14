public enum PlayerState: Sendable { case playing, paused, stopped }

/// When several players are open, show the one that's playing; else one that's paused.
public enum PlayerChoice {
    public static func pick(_ players: [(String, PlayerState)]) -> String? {
        players.first { $0.1 == .playing }?.0 ?? players.first { $0.1 == .paused }?.0
    }
}
