// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// `mullion-helper idevices` runs a second executable,
/// `mullion-helper-idevices`, installed next to it. That one turns library
/// validation off to load Homebrew's libimobiledevice, and runs without
/// OmniWM's permissions; mullion-helper, which runs with them (Input
/// Monitoring for watch-hyper), keeps it on.
public enum IDevicesCommand {
    /// The file name of the executable that reads the devices.
    public static let executableName = "mullion-helper-idevices"

    /// The arguments after `idevices`, as both executables' usage shows them.
    public static let usageArguments = "--route usb|network [--deadline <seconds>]"

    /// The longest --deadline accepted. The provider stops the command long
    /// before this anyway; a longer one is a mistake, not a wish to wait.
    public static let maxDeadline = 120.0

    /// The --deadline used when none is given.
    public static let defaultDeadline = 8.0

    /// The idevices executable next to `executable` (a resolved path).
    public static func siblingPath(of executable: String) -> String {
        guard let slash = executable.lastIndex(of: "/") else { return executableName }
        return String(executable[...slash]) + executableName
    }

    public struct Options: Equatable, Sendable {
        public var network: Bool
        public var deadline: Double

        public init(network: Bool, deadline: Double = IDevicesCommand.defaultDeadline) {
            self.network = network
            self.deadline = deadline
        }
    }

    /// The arguments after `idevices`: --route usb|network [--deadline <s>],
    /// in any order, each at most once, the deadline in (0, maxDeadline].
    /// nil on a usage error.
    public static func parse(_ args: [String]) -> Options? {
        var route: String?
        var deadline: Double?
        var rest = args[...]
        while let flag = rest.popFirst() {
            guard let value = rest.popFirst() else { return nil }
            switch flag {
            case "--route":
                guard route == nil else { return nil }
                route = value
            case "--deadline":
                guard deadline == nil, let seconds = Double(value), seconds.isFinite, seconds > 0,
                    seconds <= maxDeadline
                else {
                    return nil
                }
                deadline = seconds
            default: return nil
            }
        }
        guard route == "usb" || route == "network" else { return nil }
        return Options(network: route == "network", deadline: deadline ?? defaultDeadline)
    }
}
