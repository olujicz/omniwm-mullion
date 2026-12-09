// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Testing
@testable import MullionHelperCore

@Test func parsesOmniWMSpelling() {
    #expect(Modifiers.parse("Control+Option+Command") == [.control, .option, .command])
}

@Test func parsesShortNamesCaseInsensitive() {
    #expect(Modifiers.parse("cmd+CTRL+alt+Shift") == .defaultHyper)
}

@Test func emptyOrUnknownFallsBackToDefault() {
    #expect(Modifiers.parse(nil) == .defaultHyper)
    #expect(Modifiers.parse("") == .defaultHyper)
    #expect(Modifiers.parse("fn") == .defaultHyper)
}
