import Foundation

public enum Presentation: Equatable, Sendable {
    case hidden, idleNotch, tucked
    case compact(Activity), expanded(Activity), alert(Activity)
    case split(main: Activity, bubble: Activity)
}

public enum IslandEvent: Equatable, Sendable {
    case started(Activity), updated(Activity), ended(ActivityKind)
    case clickedIsland, clickedOutside, pointerLeft, pointerEntered
    case menuMode(Bool), tick
}

/// The island's state machine. Pure: the app feeds it events and the current time.
public struct IslandModel: Sendable {
    public static let alertDuration: TimeInterval = 2.5
    public static let collapseDelay: TimeInterval = 1.0

    public private(set) var hasNotch: Bool
    public private(set) var origin: IslandOrigin

    private var persistent: Activity?
    private var alert: Activity?
    private var alertDeadline: Date?
    private var expanded = false
    private var collapseDeadline: Date?
    private var inMenuMode = false

    public init(hasNotch: Bool, origin: IslandOrigin) {
        self.hasNotch = hasNotch
        self.origin = origin
    }

    /// Moves the island to another display or origin without losing what's live.
    public mutating func reconfigure(hasNotch: Bool, origin: IslandOrigin) {
        self.hasNotch = hasNotch
        self.origin = origin
    }

    public var nextDeadline: Date? {
        [alertDeadline, collapseDeadline].compactMap { $0 }.min()
    }

    /// Always derived from live state, so it can never go stale.
    public var presentation: Presentation {
        let somethingLive = persistent != nil || alert != nil
        if tucksInMenuMode && inMenuMode && somethingLive { return .tucked }
        if let alert {
            if let persistent { return .split(main: alert, bubble: persistent) }
            return .alert(alert)
        }
        if let persistent { return expanded ? .expanded(persistent) : .compact(persistent) }
        return hasNotch ? .idleNotch : .hidden
    }

    /// Only a corner island on a notchless display tucks away while a menu is open.
    public var tucksInMenuMode: Bool { !hasNotch && origin != .topCenter }

    public mutating func apply(_ e: IslandEvent, now: Date) {
        switch e {
        case .started(let a):
            if a.isPersistent {
                persistent = a
            } else {
                alert = a
                alertDeadline = now + Self.alertDuration
            }
        case .updated(let a):
            // An update for something persistent that isn't showing (e.g. just re-enabled) starts it.
            if a.isPersistent { persistent = a }
            if alert?.kind == a.kind { alert = a }
        case .ended(let kind):
            if persistent?.kind == kind {
                persistent = nil
                collapse()
            }
            if alert?.kind == kind {
                alert = nil
                alertDeadline = nil
            }
        case .clickedIsland:
            if case .compact = presentation { expanded = true }
        case .clickedOutside:
            collapse()
        case .pointerLeft:
            if expanded { collapseDeadline = now + Self.collapseDelay }
        case .pointerEntered:
            collapseDeadline = nil
        case .menuMode(let on):
            inMenuMode = on
        case .tick:
            if let d = alertDeadline, now >= d {
                alert = nil
                alertDeadline = nil
            }
            if let d = collapseDeadline, now >= d { collapse() }
        }
    }

    private mutating func collapse() {
        expanded = false
        collapseDeadline = nil
    }
}
