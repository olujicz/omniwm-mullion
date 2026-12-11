// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Darwin

/// Writes `message` to stderr and exits with `code`.
public func fail(_ message: String, _ code: Int32) -> Never {
    unsafe fputs(message, stderr)
    exit(code)
}

/// The file a path names, through any symlinks (Homebrew links into its
/// Cellar), or nil when there is none.
public func resolvedPath(_ path: String) -> String? {
    guard let resolved = unsafe realpath(path, nil) else { return nil }
    defer { unsafe free(resolved) }
    return unsafe String(cString: resolved)
}

/// Calls `body` with `words` as a C argv (strdup'd strings, then a nil),
/// freed when it returns. For posix_spawn, which wants that, not [String].
public func withCArgv<R>(_ words: [String], _ body: ([UnsafeMutablePointer<CChar>?]) throws -> R) rethrows -> R {
    let argv: [UnsafeMutablePointer<CChar>?] = unsafe words.map { unsafe strdup($0) } + [nil]
    defer {
        for unsafe word in unsafe argv { unsafe free(word) }
    }
    return try unsafe body(argv)
}

/// Sleeps for `seconds` (none when not positive or not finite), with
/// nanosleep, which, unlike usleep's 32-bit microseconds, holds any delay.
/// A signal ends it early.
public func sleep(seconds: Double) {
    guard seconds.isFinite, seconds > 0 else { return }
    let whole = seconds.rounded(.down)
    // Past what time_t holds: a day is plenty for any caller here.
    let capped = min(whole, 86_400)
    var ts = timespec(tv_sec: Int(capped), tv_nsec: whole > capped ? 0 : Int((seconds - whole) * 1e9))
    _ = unsafe nanosleep(&ts, nil)
}

/// `--version` handling shared by both executables: alone, prints the
/// version and exits 0; with anything after it, a usage error. Returns
/// when the first argument is not `--version`.
public func handleVersion(_ args: [String], usage: String) {
    guard args.first == "--version" else { return }
    guard args.count == 1 else { fail(usage, Exit.usage) }
    print(Capabilities.version)
    exit(Exit.ok)
}
