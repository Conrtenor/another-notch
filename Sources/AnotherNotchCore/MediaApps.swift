/// Which apps' media the island shows. By default only music apps: what plays in a browser
/// (videos, ads, previews) or any other app stays off the island.
public enum MediaApps {
    public static let music: Set<String> = [
        "com.spotify.client",
        "com.apple.Music",
        "com.apple.iTunes",
        "com.apple.podcasts",
        "com.tidal.desktop",
        "com.deezer.deezer-desktop",
        "com.amazon.music",
    ]

    /// An app that can't be identified counts as "not a music app".
    public static func allows(_ bundleID: String?, musicAppsOnly: Bool) -> Bool {
        guard musicAppsOnly else { return true }
        return bundleID.map(music.contains) ?? false
    }
}
