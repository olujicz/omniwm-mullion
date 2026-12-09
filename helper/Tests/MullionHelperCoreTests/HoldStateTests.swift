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
    #expect(s.tick(now: 0.07) == .none)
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
