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

/// CGEventFlags' raw values: maskShift, maskControl, maskAlternate,
/// maskCommand.
@Test func eventFlagsMatchCoreGraphics() {
    #expect(Modifiers.shift.eventFlags == 0x2_0000)
    #expect(Modifiers.control.eventFlags == 0x4_0000)
    #expect(Modifiers.option.eventFlags == 0x8_0000)
    #expect(Modifiers.command.eventFlags == 0x10_0000)
    #expect(Modifiers.defaultHyper.eventFlags == 0x1E_0000)
    #expect(Modifiers([]).eventFlags == 0)
}
