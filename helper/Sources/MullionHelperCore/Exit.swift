// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// Exit codes shared by every command of both executables.
public enum Exit {
    public static let ok: Int32 = 0
    public static let usage: Int32 = 64  // EX_USAGE
    public static let unavailable: Int32 = 69  // EX_UNAVAILABLE: a library or program is missing or untrusted

    /// Whether a waitpid status says the child exited with 0: WIFEXITED
    /// and WEXITSTATUS, which Swift does not import. A signal or a stop is
    /// not success.
    public static func succeeded(waitStatus status: Int32) -> Bool {
        status & 0x7F == 0 && (status >> 8) & 0xFF == 0
    }
}
