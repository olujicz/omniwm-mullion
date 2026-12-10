// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// Whether Hyper's hints show: only once Hyper has been held for `delay`
/// seconds, so a quick Hyper+2 never flashes them. Times are seconds on
/// any steady clock.
public struct HoldState: Sendable {
    public enum Action: Equatable, Sendable {
        case none
        /// Hints are now shown: publish true.
        case show
        /// Hints are now hidden: publish false.
        case hide
        /// Call tick(now:) at this time.
        case armTimer(at: Double)
    }

    public let delay: Double
    public private(set) var shown = false
    private var held = false
    private var showAt = 0.0

    public init(delay: Double = 0.08) {
        self.delay = delay
    }

    /// Hyper is now held or not.
    public mutating func update(held isHeld: Bool, now: Double) -> Action {
        if isHeld && !held {
            held = true
            showAt = now + delay
            return .armTimer(at: showAt)
        }
        if !isHeld && held {
            held = false
            if shown {
                shown = false
                return .hide
            }
        }
        return .none
    }

    /// The hold timer fired, or a poll came round. A timer that fires a
    /// little early, while Hyper is still held, gets `.armTimer` again.
    public mutating func tick(now: Double) -> Action {
        guard held, !shown else { return .none }
        guard now >= showAt else { return .armTimer(at: showAt) }
        shown = true
        return .show
    }
}
