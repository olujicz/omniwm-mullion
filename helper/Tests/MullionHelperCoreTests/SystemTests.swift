// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Darwin
import Testing

@testable import MullionHelperCore

@Test func resolvesThroughSymlinks() {
  // /tmp is a symlink to /private/tmp on macOS.
  #expect(resolvedPath("/tmp") == "/private/tmp")
  #expect(resolvedPath("/") == "/")
  #expect(resolvedPath("/no/such/path/for/mullion") == nil)
}

@Test func buildsANilTerminatedArgv() {
  let words = withCArgv(["omniwmctl", "shell", "", "é"]) { argv in
    argv.dropLast().compactMap { $0.map { String(cString: $0) } }
  }
  #expect(words == ["omniwmctl", "shell", "", "é"])
  #expect(withCArgv(["a", "b"]) { argv in argv.count == 3 && argv[2] == nil })
  #expect(withCArgv([]) { argv in argv.count == 1 && argv[0] == nil })
}

@Test func sleepsForTheTimeGivenAndNoneForBadValues() {
  func elapsed(_ seconds: Double) -> Double {
    let start = monotonicSeconds()
    sleep(seconds: seconds)
    return monotonicSeconds() - start
  }
  #expect(elapsed(0.02) >= 0.02)
  for bad: Double in [0, -1, .nan, -.infinity, .infinity] {
    // Well under the 1 s that -1 taken as its size would sleep, yet loose
    // enough for a loaded runner.
    #expect(elapsed(bad) < 0.5)
  }
}

@Test func asksNanosleepForADayAtMost() {
  let half = sleepTime(1.5)
  #expect(half?.tv_sec == 1 && half?.tv_nsec == 500_000_000)
  // Past what Int holds: capped, not a trap.
  for huge: Double in [1e300, .greatestFiniteMagnitude, 86_401] {
    let ts = sleepTime(huge)
    #expect(ts?.tv_sec == 86_400 && ts?.tv_nsec == 0, "\(huge)")
  }
  for bad: Double in [0, -1, -1e300, .nan, .infinity] {
    #expect(sleepTime(bad) == nil)
  }
}

@Test func stopsWatchingWhenAskedOrOrphaned() {
  #expect(!watcherShouldStop(parent: 500, current: 500, stopRequested: false))
  #expect(watcherShouldStop(parent: 500, current: 500, stopRequested: true))
  #expect(watcherShouldStop(parent: 500, current: 1, stopRequested: false))
  #expect(watcherShouldStop(parent: 500, current: 600, stopRequested: false))
  // Started with launchd as its parent: the same pid, but nothing to watch.
  #expect(watcherShouldStop(parent: 1, current: 1, stopRequested: false))
}

@Test func findsEveryOpenSSLVariable() {
  let entries = [
    "PATH=/usr/bin", "OPENSSL_CONF=/tmp/evil.cnf", "OPENSSL_MODULES=/tmp/mods",
    "OPENSSL_ENGINES=", "OPENSSL_CONF_INCLUDE=/tmp/inc", "SSL_CERT_FILE=/x",
    "XOPENSSL_CONF=/y", "OPENSSL_NOVALUE",
  ]
  #expect(
    openSSLVariables(in: entries) == [
      "OPENSSL_CONF", "OPENSSL_MODULES", "OPENSSL_ENGINES", "OPENSSL_CONF_INCLUDE",
      "OPENSSL_NOVALUE",
    ])
}
