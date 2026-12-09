// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Testing
@testable import MullionHelperCore

@Test func libDirFirstThenHomebrew() {
    #expect(LibraryPaths.candidates(libDir: "/x/lib") == ["/x/lib", "/opt/homebrew/lib", "/usr/local/lib"])
    #expect(LibraryPaths.candidates(libDir: "/opt/homebrew/lib") == ["/opt/homebrew/lib", "/usr/local/lib"])
    #expect(LibraryPaths.candidates(libDir: nil) == ["/opt/homebrew/lib", "/usr/local/lib"])
}
