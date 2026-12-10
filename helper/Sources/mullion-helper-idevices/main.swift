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
    usage: mullion-helper idevices --route usb|network [--deadline <seconds>]
           mullion-helper-idevices --route usb|network [--deadline <seconds>]
           mullion-helper-idevices --version

    """

let args = Array(CommandLine.arguments.dropFirst())
if args == ["--version"] {
    print(Capabilities.version)
    exit(Exit.ok)
}
guard let options = IDevicesCommand.parse(args) else {
    fputs(usage, stderr)
    exit(Exit.usage)
}
idevices(network: options.network, deadline: options.deadline)
