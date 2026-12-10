// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Testing
@testable import MullionHelperCore

@Test func homebrewFolders() {
    #expect(LibraryPaths.candidates == ["/opt/homebrew/lib", "/usr/local/lib"])
}

private let file: UInt16 = 0o100000

@Test func trustsFilesOfRootOrTheUser() {
    #expect(LibraryPaths.isTrusted(owner: 501, mode: file | 0o444, user: 501))
    #expect(LibraryPaths.isTrusted(owner: 501, mode: file | 0o755, user: 501))
    #expect(LibraryPaths.isTrusted(owner: 0, mode: file | 0o644, user: 501))
}

@Test func refusesOtherOwners() {
    #expect(!LibraryPaths.isTrusted(owner: 502, mode: file | 0o444, user: 501))
}

@Test func refusesGroupOrWorldWritable() {
    #expect(!LibraryPaths.isTrusted(owner: 501, mode: file | 0o664, user: 501))
    #expect(!LibraryPaths.isTrusted(owner: 0, mode: file | 0o646, user: 501))
    #expect(!LibraryPaths.isTrusted(owner: 501, mode: file | 0o777, user: 501))
}

@Test func refusesWhatIsNotARegularFile() {
    #expect(!LibraryPaths.isTrusted(owner: 501, mode: 0o040755, user: 501)) // directory
    #expect(!LibraryPaths.isTrusted(owner: 501, mode: 0o120755, user: 501)) // symlink
}
