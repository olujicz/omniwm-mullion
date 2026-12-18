// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz
//
// mullion-helper idevices …: replaces this process with
// mullion-helper-idevices from the same folder, with the same arguments
// after `idevices`. Same pid, so the provider's timeout and exit code
// (69 included) apply to it unchanged.
//
// macOS checks privacy permissions (TCC) against the responsible process:
// the app that started the provider, OmniWM. mullion-helper-idevices loads
// Homebrew's libraries, so it disclaims that: it becomes responsible for
// itself, and holds none of OmniWM's permissions (ChildSpawn), nor any of
// its open files or environment beyond what it needs.

import Darwin
import MachO
import MullionHelperCore

/// This executable's own path, through any symlinks (Homebrew's bin links
/// into its Cellar), or nil.
private func ownExecutable() -> String? {
  var size: UInt32 = 0
  _ = unsafe _NSGetExecutablePath(nil, &size)
  var buffer = [CChar](repeating: 0, count: Int(size) + 1)
  guard unsafe _NSGetExecutablePath(&buffer, &size) == 0,
    let resolved = unsafe realpath(buffer, nil)
  else { return nil }
  defer { unsafe free(resolved) }
  return unsafe String(cString: resolved)
}

func launchIDevices(_ args: [String]) -> Never {
  guard let own = ownExecutable() else {
    fail("mullion-helper: cannot find its own executable\n", Exit.unavailable)
  }
  let sibling = IDevicesCommand.siblingPath(of: own)
  guard unsafe access(sibling, X_OK) == 0 else {
    fail("mullion-helper: \(sibling) is missing: reinstall mullion-helper\n", Exit.unavailable)
  }
  // SETEXEC: replace this process, as execv does, keeping the pid; it
  // returns only when it failed.
  let status = ChildSpawn.spawn(sibling, [sibling] + args, .replace).status
  let reason = unsafe String(cString: strerror(status))
  fail("mullion-helper: cannot run \(sibling): \(reason)\n", Exit.unavailable)
}
