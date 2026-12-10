// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// Exit codes shared by every command of both executables.
public enum Exit {
    public static let ok: Int32 = 0
    public static let usage: Int32 = 64 // EX_USAGE
    public static let unavailable: Int32 = 69 // EX_UNAVAILABLE: a library or program is missing or untrusted
}
