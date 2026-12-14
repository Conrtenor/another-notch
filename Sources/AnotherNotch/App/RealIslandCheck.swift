import Darwin

/// Macs that ship with their own Dynamic Island. Another Notch stays off on these.
/// macOS has no API for this, so it goes by model identifier; add models as they're identified.
enum RealIslandCheck {
    /// The 14" and 16" MacBook Pro with PROLED XDR display (October 2026), per Apple's
    /// "Identify your MacBook Pro model" page (support.apple.com/108052).
    static let modelsWithIsland: Set<String> = ["Mac17,10", "Mac17,11", "Mac17,12", "Mac17,13"]

    static var currentModel: String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var buffer = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &buffer, &size, nil, 0)
        return String(cString: buffer)
    }

    static var hasRealIsland: Bool { modelsWithIsland.contains(currentModel) }
}
