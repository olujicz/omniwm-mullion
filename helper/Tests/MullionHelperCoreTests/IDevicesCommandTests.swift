// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Testing

@testable import MullionHelperCore

@Test func siblingIsInTheSameFolder() {
    #expect(
        IDevicesCommand.siblingPath(of: "/opt/homebrew/Cellar/mullion-helper/0.1.0/bin/mullion-helper")
            == "/opt/homebrew/Cellar/mullion-helper/0.1.0/bin/mullion-helper-idevices")
    #expect(IDevicesCommand.siblingPath(of: "/mullion-helper") == "/mullion-helper-idevices")
    #expect(IDevicesCommand.siblingPath(of: "mullion-helper") == "mullion-helper-idevices")
}

@Test func parsesRoutesAndDeadline() {
    #expect(IDevicesCommand.parse(["--route", "usb"]) == .init(network: false, deadline: 8))
    #expect(IDevicesCommand.parse(["--route", "network"]) == .init(network: true, deadline: 8))
    #expect(IDevicesCommand.parse(["--deadline", "3", "--route", "usb"]) == .init(network: false, deadline: 3))
    #expect(IDevicesCommand.parse(["--route", "usb", "--deadline", "120"]) == .init(network: false, deadline: 120))
}

@Test func refusesBadIDevicesArguments() {
    #expect(IDevicesCommand.parse([]) == nil)
    #expect(IDevicesCommand.parse(["--route"]) == nil)
    #expect(IDevicesCommand.parse(["--route", "bluetooth"]) == nil)
    #expect(IDevicesCommand.parse(["--route", "usb", "--deadline", "0"]) == nil)
    #expect(IDevicesCommand.parse(["--route", "usb", "--deadline", "inf"]) == nil)
    // Past maxDeadline: a deadline that long is a mistake, and usleep
    // would trap on one past about 4295 s.
    #expect(IDevicesCommand.parse(["--route", "usb", "--deadline", "120.5"]) == nil)
    #expect(IDevicesCommand.parse(["--route", "usb", "--deadline", "5000"]) == nil)
    #expect(IDevicesCommand.parse(["--route", "usb", "extra"]) == nil)
    #expect(IDevicesCommand.parse(["--route", "usb", "--other", "1"]) == nil)
    #expect(IDevicesCommand.parse(["--route", "usb", "--route", "network"]) == nil)
    #expect(IDevicesCommand.parse(["--route", "usb", "--deadline", "3", "--deadline", "4"]) == nil)
}
