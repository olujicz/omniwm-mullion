// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz
//
// mullion-helper: optional companion binary for the Mullion OmniWM style.
// Mullion's provider (styles/mullion/widgets/mullion-helper/provider.zsh) runs it;
// see helper/README.md for the commands and the capabilities handshake.
//
// This executable runs with OmniWM's permissions (macOS checks the app that
// started it), Input Monitoring for watch-hyper and Calendars for meetings
// (Meetings.swift) included, so it keeps
// library validation on and loads no third-party library: idevices runs
// mullion-helper-idevices, installed next to it, which does, after
// disclaiming those permissions (Launcher.swift).

import Darwin
import MullionHelperCore

let usage = """
  usage: mullion-helper capabilities
         mullion-helper watch-hyper <absolute-path-to-omniwmctl> [modifiers]
         mullion-helper idevices \(IDevicesCommand.usageArguments)
         mullion-helper meetings \(MeetingsCommand.usageArguments)
         mullion-helper --version

  """

let args = Array(CommandLine.arguments.dropFirst())
handleVersion(args, usage: usage)
switch args.first {
case "capabilities":
  guard args.count == 1 else { fail(usage, Exit.usage) }
  print(Capabilities.jsonLine())
case "watch-hyper":
  guard (2...3).contains(args.count), !args[1].isEmpty else { fail(usage, Exit.usage) }
  // posix_spawn does not search PATH: the path must name the program
  // itself, checked now rather than failing silently on every publish.
  let ctl = args[1]
  guard ctl.hasPrefix("/"), unsafe access(ctl, X_OK) == 0 else {
    printProblem("watch-hyper needs the absolute path of an executable omniwmctl, not \(ctl)")
    exit(Exit.usage)
  }
  watchHyper(ctl: ctl, modifiers: args.count == 3 ? args[2] : nil)
case "idevices":
  // Checked here too, so a usage error reads the same (64) with or without
  // the idevices executable, and `idevices --version` is refused.
  let rest = Array(args.dropFirst())
  guard IDevicesCommand.route(rest) != nil else { fail(usage, Exit.usage) }
  launchIDevices(rest)
case "meetings":
  guard let request = MeetingsCommand.request(Array(args.dropFirst())) else {
    fail(usage, Exit.usage)
  }
  readMeetings(request)
default:
  fail(usage, Exit.usage)
}
