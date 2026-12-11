// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Testing

@testable import MullionHelperCore

@Test func deadline() {
    let d = Deadline(seconds: 8, start: 100)
    #expect(d.remaining(now: 103) == 5)
    #expect(d.remaining(now: 108) == 0)
    #expect(d.remaining(now: 200) == 0)
}
