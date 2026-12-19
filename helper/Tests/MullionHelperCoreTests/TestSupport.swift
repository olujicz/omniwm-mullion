// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Darwin
import Foundation

@testable import MullionHelperCore

/// A new empty folder under the temporary folder, removed after `body`.
func withTemporaryFolder(_ body: (String) throws -> Void) throws {
  let base = FileManager.default.temporaryDirectory.path + "/mullion-test.XXXXXX"
  var template = Array(base.utf8CString)
  guard let made = mkdtemp(&template) else { throw CocoaError(.fileWriteUnknown) }
  let folder = String(cString: made)
  defer { try? FileManager.default.removeItem(atPath: folder) }
  try body(folder)
}

/// How `path` run with `args` (ChildSpawn, quiet) exits, or nil when it
/// did not start or did not exit.
func exitCode(_ path: String, _ args: [String]) -> Int32? {
  let (status, pid) = ChildSpawn.spawn(path, [path] + args, .quiet)
  guard status == 0 else { return nil }
  var wait: Int32 = 0
  guard waitpid(pid, &wait, 0) == pid else { return nil }
  return Exit.code(waitStatus: wait)
}
