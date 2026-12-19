// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Testing

@testable import MullionHelperCore

@Test func waitStatusExitZeroSucceeds() {
  #expect(Exit.succeeded(waitStatus: 0))
}

@Test func waitStatusExitCodeFails() {
  #expect(!Exit.succeeded(waitStatus: 1 << 8))
  #expect(!Exit.succeeded(waitStatus: 69 << 8))
}

@Test func waitStatusSignalOrStopFails() {
  #expect(!Exit.succeeded(waitStatus: 9))  // killed by SIGKILL
  #expect(!Exit.succeeded(waitStatus: 15 | 0x80))  // SIGTERM, core dumped
  #expect(!Exit.succeeded(waitStatus: 0x7F | (17 << 8)))  // stopped by SIGSTOP
}

@Test func readsTheExitCodeOnlyAfterAnExit() {
  #expect(Exit.code(waitStatus: 0) == 0)
  #expect(Exit.code(waitStatus: 69 << 8) == 69)
  #expect(Exit.code(waitStatus: 9) == nil)  // killed by SIGKILL
  #expect(Exit.code(waitStatus: 0x7F | (17 << 8)) == nil)  // stopped
}
