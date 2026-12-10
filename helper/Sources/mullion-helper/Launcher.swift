// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz
//
// mullion-helper idevices …: replaces this process with
// mullion-helper-idevices from the same folder, with the same arguments
// after `idevices`. Same pid, so the provider's timeout and exit code
// (69 included) apply to it unchanged.

import Darwin
import MachO
import MullionHelperCore

/// This executable's own path, through any symlinks (Homebrew's bin links
/// into its Cellar), or nil.
private func ownExecutable() -> String? {
    var size: UInt32 = 0
    _ = _NSGetExecutablePath(nil, &size)
    var buffer = [CChar](repeating: 0, count: Int(size) + 1)
    guard _NSGetExecutablePath(&buffer, &size) == 0 else { return nil }
    guard let resolved = realpath(buffer, nil) else { return nil }
    defer { free(resolved) }
    return String(cString: resolved)
}

func launchIDevices(_ args: [String]) -> Never {
    guard let own = ownExecutable() else {
        fail("mullion-helper: cannot find its own executable\n", Exit.unavailable)
    }
    let sibling = IDevicesCommand.siblingPath(of: own)
    guard access(sibling, X_OK) == 0 else {
        fail("mullion-helper: \(sibling) is missing: reinstall mullion-helper\n", Exit.unavailable)
    }
    let words: [String] = [sibling] + args
    let argv: [UnsafeMutablePointer<CChar>?] = words.map { strdup($0) } + [nil]
    execv(sibling, argv)
    let reason = String(cString: strerror(errno))
    fail("mullion-helper: cannot run \(sibling): \(reason)\n", Exit.unavailable)
}
