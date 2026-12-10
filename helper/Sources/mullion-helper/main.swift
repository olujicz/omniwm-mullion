// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz
//
// mullion-helper: optional companion binary for the Mullion OmniWM style.
// Mullion's provider (styles/mullion/widgets/helper/provider.zsh) runs it;
// see helper/README.md for the commands and the capabilities handshake.
//
// This executable runs with OmniWM's permissions (macOS checks the app that
// started it), Input Monitoring for watch-hyper included, so it keeps
// library validation on and loads no third-party library: idevices runs
// mullion-helper-idevices, installed next to it, which does, after
// disclaiming those permissions (Launcher.swift).

import Darwin
import MullionHelperCore

let usage = """
    usage: mullion-helper capabilities
           mullion-helper watch-hyper <absolute-path-to-omniwmctl> [modifiers]
           mullion-helper idevices --route usb|network [--deadline <seconds>]
           mullion-helper --version

    """

func fail(_ message: String, _ code: Int32) -> Never {
    fputs(message, stderr)
    exit(code)
}

let args = Array(CommandLine.arguments.dropFirst())
switch args.first {
case "capabilities":
    guard args.count == 1 else { fail(usage, Exit.usage) }
    print(Capabilities.jsonLine())
case "watch-hyper":
    guard (2...3).contains(args.count), !args[1].isEmpty else { fail(usage, Exit.usage) }
    // posix_spawn does not search PATH: the path must name the program
    // itself, checked now rather than failing silently on every publish.
    let ctl = args[1]
    guard ctl.hasPrefix("/"), access(ctl, X_OK) == 0 else {
        fail("mullion-helper: watch-hyper needs the absolute path of an executable omniwmctl, not \(ctl)\n", Exit.usage)
    }
    watchHyper(ctl: ctl, modifiers: args.count == 3 ? args[2] : nil)
case "idevices":
    // Checked here too, so a usage error reads the same with or without
    // the idevices executable.
    let rest = Array(args.dropFirst())
    guard IDevicesCommand.parse(rest) != nil else { fail(usage, Exit.usage) }
    launchIDevices(rest)
case "--version":
    guard args.count == 1 else { fail(usage, Exit.usage) }
    print(Capabilities.version)
default:
    fail(usage, Exit.usage)
}
