// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz
//
// mullion-helper: optional companion binary for the Mullion OmniWM style.
// Mullion's provider (styles/mullion/widgets/helper/provider.zsh) runs it;
// see helper/README.md for the commands and the capabilities handshake.

import Darwin
import MullionHelperCore

/// Exit codes shared by every command.
enum Exit {
    static let ok: Int32 = 0
    static let usage: Int32 = 64 // EX_USAGE
    static let unavailable: Int32 = 69 // EX_UNAVAILABLE: a library is missing or untrusted
}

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
    var route: String?
    var deadline = 8.0
    var rest = args.dropFirst()
    while let flag = rest.popFirst() {
        guard let value = rest.popFirst() else { fail(usage, Exit.usage) }
        switch flag {
        case "--route": route = value
        case "--deadline":
            guard let seconds = Double(value), seconds > 0 else { fail(usage, Exit.usage) }
            deadline = seconds
        default: fail(usage, Exit.usage)
        }
    }
    guard route == "usb" || route == "network" else { fail(usage, Exit.usage) }
    idevices(network: route == "network", deadline: deadline)
case "--version":
    guard args.count == 1 else { fail(usage, Exit.usage) }
    print(Capabilities.version)
default:
    fail(usage, Exit.usage)
}
