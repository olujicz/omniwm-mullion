// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// Where to look for libimobiledevice-1.0.dylib and libplist-2.0.dylib.
public enum LibraryPaths {
    static let defaults = ["/opt/homebrew/lib", "/usr/local/lib"]

    /// The folder given first, then Homebrew's, without repeats.
    public static func candidates(libDir: String?) -> [String] {
        var out: [String] = []
        for dir in [libDir].compactMap({ $0 }) + defaults where !out.contains(dir) {
            out.append(dir)
        }
        return out
    }
}
