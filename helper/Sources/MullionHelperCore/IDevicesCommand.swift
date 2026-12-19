// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// `mullion-helper idevices` runs a second executable,
/// `mullion-helper-idevices`, installed next to it. That one turns library
/// validation off to load Homebrew's libimobiledevice, and runs without
/// OmniWM's permissions; mullion-helper, which runs with them (Input
/// Monitoring for watch-hyper), keeps it on.
public enum IDevicesCommand {
  /// The file name of the executable that reads the devices.
  static let executableName = "mullion-helper-idevices"

  /// The arguments after `idevices`, as both executables' usage shows them.
  public static let usageArguments = "--route usb|network"

  /// The idevices executable next to `executable` (a resolved path).
  public static func siblingPath(of executable: String) -> String {
    guard let slash = executable.lastIndex(of: "/") else { return executableName }
    return String(executable[...slash]) + executableName
  }

  /// The arguments after `idevices`: whether --route is network (true) or
  /// usb (false); nil on a usage error.
  public static func network(_ args: [String]) -> Bool? {
    guard args.count == 2, args[0] == "--route" else { return nil }
    switch args[1] {
    case "usb": return false
    case "network": return true
    default: return nil
    }
  }
}
