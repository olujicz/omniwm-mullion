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

  /// How libimobiledevice reaches the devices: over USB (usbmuxd) or
  /// Wi-Fi.
  public enum Route: String, Sendable {
    case usb
    case network
  }

  /// The route the arguments after `idevices` name, or nil on a usage
  /// error.
  public static func route(_ args: [String]) -> Route? {
    guard args.count == 2, args[0] == "--route" else { return nil }
    return Route(rawValue: args[1])
  }
}
