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
    static let unavailable: Int32 = 69 // EX_UNAVAILABLE: a library is missing
}

let usage = """
    usage: mullion-helper capabilities
           mullion-helper watch-hyper <path-to-omniwmctl> [modifiers]
           mullion-helper idevices --route usb|network [--lib <dir>] [--deadline <seconds>]
           mullion-helper --version

    """

func fail(_ message: String, _ code: Int32) -> Never {
    fputs(message, stderr)
    exit(code)
}

let args = Array(CommandLine.arguments.dropFirst())
switch args.first {
case "capabilities":
    print(Capabilities.jsonLine())
case "watch-hyper":
    guard args.count >= 2, !args[1].isEmpty else { fail(usage, Exit.usage) }
    watchHyper(ctl: args[1], modifiers: args.count >= 3 ? args[2] : nil)
case "idevices":
    var route: String?
    var libDir: String?
    var deadline = 8.0
    var rest = args.dropFirst()
    while let flag = rest.popFirst() {
        guard let value = rest.popFirst() else { fail(usage, Exit.usage) }
        switch flag {
        case "--route": route = value
        case "--lib": libDir = value
        case "--deadline":
            guard let seconds = Double(value), seconds > 0 else { fail(usage, Exit.usage) }
            deadline = seconds
        default: fail(usage, Exit.usage)
        }
    }
    guard route == "usb" || route == "network" else { fail(usage, Exit.usage) }
    idevices(network: route == "network", libDir: libDir, deadline: deadline)
case "--version":
    print(Capabilities.version)
default:
    fail(usage, Exit.usage)
}
