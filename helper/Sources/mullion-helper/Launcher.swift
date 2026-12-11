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
// itself, and holds none of OmniWM's permissions.

import Darwin
import MachO
import MullionHelperCore

/// This executable's own path, through any symlinks (Homebrew's bin links
/// into its Cellar), or nil.
private func ownExecutable() -> String? {
    var size: UInt32 = 0
    _ = unsafe _NSGetExecutablePath(nil, &size)
    var buffer = [CChar](repeating: 0, count: Int(size) + 1)
    guard unsafe _NSGetExecutablePath(&buffer, &size) == 0 else { return nil }
    // A C string in a [CChar], not Data: decoding is Swift 6's way to read it.
    // swiftlint:disable:next optional_data_string_conversion
    let path = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    return resolvedPath(path)
}

func launchIDevices(_ args: [String]) -> Never {
    guard let own = ownExecutable() else {
        fail("mullion-helper: cannot find its own executable\n", Exit.unavailable)
    }
    let sibling = IDevicesCommand.siblingPath(of: own)
    guard unsafe access(sibling, X_OK) == 0 else {
        fail("mullion-helper: \(sibling) is missing: reinstall mullion-helper\n", Exit.unavailable)
    }
    let status = unsafe withCArgv([sibling] + args) { argv in
        var attr: posix_spawnattr_t?
        var status = unsafe posix_spawnattr_init(&attr)
        if status == 0 {
            // SETEXEC: replace this process, as execv does, keeping the pid.
            status = unsafe posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETEXEC))
        }
        if status == 0 {
            status = unsafe disclaimResponsibility(&attr)
        }
        if status == 0 {
            status = unsafe posix_spawn(nil, sibling, nil, &attr, argv, environ)
        }
        return status
    }
    // posix_spawn with SETEXEC returns only when it failed.
    let reason = unsafe String(cString: strerror(status))
    fail("mullion-helper: cannot run \(sibling): \(reason)\n", Exit.unavailable)
}

/// responsibility_spawnattrs_setdisclaim(attr, 1): the spawned program is
/// responsible for itself, so TCC checks its own (absent) permissions, not
/// those of the app that started this one. In libSystem since macOS 10.14
/// but in no public header, so it is looked up; ENOTSUP when it is gone,
/// rather than run with the app's permissions.
private func disclaimResponsibility(_ attr: inout posix_spawnattr_t?) -> Int32 {
    typealias Disclaim = @convention(c) (UnsafeMutablePointer<posix_spawnattr_t?>, Int32) -> Int32
    let rtldDefault = unsafe UnsafeMutableRawPointer(bitPattern: -2)  // RTLD_DEFAULT
    guard let symbol = unsafe dlsym(rtldDefault, "responsibility_spawnattrs_setdisclaim") else { return ENOTSUP }
    return unsafe unsafeBitCast(symbol, to: Disclaim.self)(&attr, 1)
}
