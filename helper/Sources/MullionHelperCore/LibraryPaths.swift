// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// Where to look for libimobiledevice-1.0.dylib and libplist-2.0.dylib, and
/// which files there are safe to load.
public enum LibraryPaths {
    /// Homebrew's folders, Apple Silicon first.
    public static let candidates = ["/opt/homebrew/lib", "/usr/local/lib"]

    /// Whether a library file, by its stat (owner and st_mode), may be
    /// loaded by a process whose user is `user`. The signed binary turns
    /// library validation off and may hold Input Monitoring, so it loads
    /// only a regular file that root or the user owns and that neither the
    /// group nor others can write: no one else can have swapped it.
    public static func isTrusted(owner: UInt32, mode: UInt16, user: UInt32) -> Bool {
        let regularFile: UInt16 = 0o100000 // S_IFREG
        let typeMask: UInt16 = 0o170000 // S_IFMT
        let groupOrOtherWrite: UInt16 = 0o022 // S_IWGRP | S_IWOTH
        return mode & typeMask == regularFile
            && mode & groupOrOtherWrite == 0
            && (owner == 0 || owner == user)
    }
}
