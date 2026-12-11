import Foundation

/// Decides when the screen should frost over because nobody has used the Mac
/// for a while, and when to thaw it again once they're back.
public struct IdleFreeze: Equatable {
    /// Minutes of inactivity before the screen freezes. 0 turns it off.
    public var minutes: Int
    /// Melt the frost by itself when you come back (otherwise you scrape it).
    public var thawOnReturn: Bool
    /// The current frost was started by us (not by the menu or the window).
    public private(set) var froze = false

    public enum Action: Equatable { case none, freeze, thaw }

    public init(minutes: Int = 5, thawOnReturn: Bool = true) {
        self.minutes = minutes
        self.thawOnReturn = thawOnReturn
    }

    /// Call about once a second with how long the Mac has been idle and whether
    /// the screen is frozen right now.
    public mutating func update(idleSeconds: Double, frozen: Bool) -> Action {
        if froze {
            if !frozen {
                froze = false                    // thawed some other way
                return .none
            }
            if idleSeconds < 2 {                 // someone touched the mouse or keyboard
                froze = false
                return thawOnReturn ? .thaw : .none
            }
            return .none
        }
        guard minutes > 0, !frozen, idleSeconds >= Double(minutes) * 60 else { return .none }
        froze = true
        return .freeze
    }
}
