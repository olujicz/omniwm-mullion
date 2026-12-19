// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Darwin
import Testing

@testable import MullionHelperCore

/// The folder swift test builds into: the one holding this test bundle
/// (….xctest/Contents/MacOS/<image>), where mullion-helper is built too.
private func buildFolder() -> String {
  var info = Dl_info()
  guard dladdr(#dsohandle, &info) != 0, let image = info.dli_fname else { return "" }
  var path = String(cString: image)
  for _ in 0..<4 { path = String(path[..<(path.lastIndex(of: "/") ?? path.startIndex)]) }
  return path
}

@Test func launcherRefusesBadIDevicesArgumentsFirst() throws {
  let built = buildFolder() + "/mullion-helper"
  try #require(access(built, X_OK) == 0, "\(built) is not built")
  // A copy without mullion-helper-idevices beside it: a broken install.
  try withTemporaryFolder { folder in
    let alone = folder + "/mullion-helper"
    #expect(exitCode("/bin/cp", [built, alone]) == 0)
    for helper in [built, alone] {
      for args in [["idevices"], ["idevices", "--route", "bluetooth"], ["idevices", "--version"]] {
        #expect(exitCode(helper, args) == Exit.usage, "\(helper) \(args)")
      }
    }
    // Well-formed, but nothing to run: not a missing library (69).
    #expect(exitCode(alone, ["idevices", "--route", "usb"]) == Exit.incomplete)
  }
}
