// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Testing

@testable import MullionHelperCore

@Test func shortTapNeverShows() {
  var s = HoldState()
  #expect(s.update(held: true, now: 0) == .armTimer(at: 0.08))
  #expect(s.update(held: false, now: 0.05) == .none)
  #expect(s.tick(now: 0.08) == .none)
}

@Test func holdShowsAfterDelayThenHides() {
  var s = HoldState()
  _ = s.update(held: true, now: 0)
  #expect(s.tick(now: 0.08) == .show)
  #expect(s.tick(now: 0.09) == .none)
  #expect(s.update(held: true, now: 0.5) == .none)
  #expect(s.update(held: false, now: 0.6) == .hide)
  #expect(s.update(held: false, now: 0.7) == .none)
}

@Test func showingReportsWhetherShown() {
  var s = HoldState()
  #expect(!s.shown)
  _ = s.update(held: true, now: 0)
  _ = s.tick(now: 0.1)
  #expect(s.shown)
}

@Test func earlyTickWhileHeldArmsAgain() {
  var s = HoldState()
  _ = s.update(held: true, now: 0)
  #expect(s.tick(now: 0.0799) == .armTimer(at: 0.08))
  #expect(!s.shown)
  #expect(s.tick(now: 0.08) == .show)
}

@Test func holdReleaseHoldShowsAgain() {
  var s = HoldState()
  _ = s.update(held: true, now: 0)
  #expect(s.tick(now: 0.1) == .show)
  #expect(s.update(held: false, now: 0.2) == .hide)
  #expect(s.update(held: true, now: 1) == .armTimer(at: 1.08))
  #expect(s.tick(now: 1.05) == .armTimer(at: 1.08))
  #expect(s.tick(now: 1.08) == .show)
  #expect(s.shown)
}

@Test func pollShowsAfterDelayThenHides() {
  var s = HoldState()
  #expect(s.poll(held: true, now: 0) == .none)
  #expect(s.poll(held: true, now: 0.05) == .none)
  #expect(s.poll(held: true, now: 0.08) == .show)
  #expect(s.poll(held: true, now: 0.1) == .none)
  #expect(s.poll(held: false, now: 0.2) == .hide)
  #expect(s.poll(held: false, now: 0.3) == .none)
  #expect(!s.shown)
}

@Test func pollShortTapNeverShows() {
  var s = HoldState()
  #expect(s.poll(held: true, now: 0) == .none)
  #expect(s.poll(held: false, now: 0.05) == .none)
  #expect(s.poll(held: false, now: 0.2) == .none)
  #expect(!s.shown)
}

@Test func pollAfterTheDelayShowsAtOnce() {
  // A poll that first sees Hyper held still waits the full delay.
  var s = HoldState()
  #expect(s.poll(held: true, now: 1) == .none)
  #expect(s.poll(held: true, now: 1.2) == .show)
}

@Test func stopsWatchingWhenAskedOrOrphaned() {
  #expect(!watcherShouldStop(parent: 500, current: 500, stopRequested: false))
  #expect(watcherShouldStop(parent: 500, current: 500, stopRequested: true))
  #expect(watcherShouldStop(parent: 500, current: 1, stopRequested: false))
  #expect(watcherShouldStop(parent: 500, current: 600, stopRequested: false))
  // Started with launchd as its parent: the same pid, but nothing to watch.
  #expect(watcherShouldStop(parent: 1, current: 1, stopRequested: false))
}
