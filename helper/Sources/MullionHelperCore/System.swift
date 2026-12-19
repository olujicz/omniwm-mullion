// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Darwin

/// The file a path names, through any symlinks (Homebrew links into its
/// Cellar), or nil when there is none.
public func resolvedPath(_ path: String) -> String? {
  guard let resolved = unsafe realpath(path, nil) else { return nil }
  defer { unsafe free(resolved) }
  return unsafe String(cString: resolved)
}

/// Calls `body` with `words` as a C argv (strdup'd strings, then a nil),
/// freed when it returns. For posix_spawn, which wants that, not [String].
public func withCArgv<R>(_ words: [String], _ body: ([UnsafeMutablePointer<CChar>?]) throws -> R)
  rethrows -> R
{
  let argv: [UnsafeMutablePointer<CChar>?] = unsafe words.map { unsafe strdup($0) } + [nil]
  defer {
    for unsafe word in unsafe argv { unsafe free(word) }
  }
  return try unsafe body(argv)
}

/// Sleeps for `seconds` (none when not positive or not finite), with
/// nanosleep. A signal ends it early.
public func sleep(seconds: Double) {
  guard var ts = sleepTime(seconds) else { return }
  _ = unsafe nanosleep(&ts, nil)
}

/// What sleep(seconds:) asks nanosleep for: nil when not positive or not
/// finite, and at most a day.
func sleepTime(_ seconds: Double) -> timespec? {
  guard seconds.isFinite, seconds > 0 else { return nil }
  let whole = seconds.rounded(.down)
  // Past what Int holds: a day is plenty for any caller here.
  let capped = min(whole, 86_400)
  return timespec(tv_sec: Int(capped), tv_nsec: whole > capped ? 0 : Int((seconds - whole) * 1e9))
}

/// The names of the OPENSSL_* variables among `entries` (NAME=value, as
/// in environ), which mullion-helper-idevices unsets before OpenSSL loads:
/// every one, so one a later OpenSSL adds goes too.
public func openSSLVariables(in entries: [String]) -> [String] {
  entries.filter { $0.hasPrefix("OPENSSL_") }.map { String($0.prefix { $0 != "=" }) }
}
