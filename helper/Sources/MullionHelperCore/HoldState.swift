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
    if isHeld, !held {
      held = true
      showAt = now + delay
      return .armTimer(at: showAt)
    }
    if !isHeld, held {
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

  /// One round of polling the keyboard, with no timer to arm: update(held:)
  /// then tick(now:), reporting only a change to publish. Never returns
  /// `.armTimer`: the next poll is the timer.
  public mutating func poll(held isHeld: Bool, now: Double) -> Action {
    if update(held: isHeld, now: now) == .hide { return .hide }
    return tick(now: now) == .show ? .show : .none
  }
}

/// Whether watch-hyper stops: a signal asked it to (`stopRequested`), or
/// the parent it started under (`parent`) went away, as getppid
/// (`current`) tells: reparented, to launchd (pid 1) or otherwise. Under
/// launchd from the start it stops too: then there is no parent left to
/// watch.
public func watcherShouldStop(parent: Int32, current: Int32, stopRequested: Bool) -> Bool {
  stopRequested || current != parent || current == 1
}
