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
