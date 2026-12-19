// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz
//
// mullion-helper-idevices: the reading behind `mullion-helper idevices`,
// which runs it with the arguments after `idevices`. A separate executable
// because it turns library validation off to load Homebrew's
// libimobiledevice, while mullion-helper, which runs with OmniWM's
// permissions (Input Monitoring), keeps it on; mullion-helper starts this
// one without them. See helper/README.md.

import Darwin
import MullionHelperCore

let usage = """
  usage: mullion-helper idevices \(IDevicesCommand.usageArguments)
         mullion-helper-idevices \(IDevicesCommand.usageArguments)
         mullion-helper-idevices --version

  """

let args = Array(CommandLine.arguments.dropFirst())
handleVersion(args, usage: usage)
guard let network = IDevicesCommand.network(args) else { fail(usage, Exit.usage) }
clearOpenSSLEnvironment()
idevices(network: network)

/// Before anything loads OpenSSL: unset every OPENSSL_* variable
/// (OPENSSL_CONF, OPENSSL_MODULES, OPENSSL_ENGINES…, and any a later
/// OpenSSL adds), which could point it at a config or module outside the
/// checked libraries, then point its config at an empty file, so it does
/// not read the default openssl.cnf in Homebrew's prefix, which could load
/// a module too.
func clearOpenSSLEnvironment() {
  for entry in ChildSpawn.currentEnvironment() where entry.hasPrefix("OPENSSL_") {
    unsafe unsetenv(String(entry.prefix { $0 != "=" }))
  }
  unsafe setenv("OPENSSL_CONF", "/dev/null", 1)
}
