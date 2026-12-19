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

@Test func parsesRoutes() {
  #expect(IDevicesCommand.network(["--route", "usb"]) == false)
  #expect(IDevicesCommand.network(["--route", "network"]) == true)
}

@Test func refusesBadIDevicesArguments() {
  #expect(IDevicesCommand.network([]) == nil)
  #expect(IDevicesCommand.network(["--route"]) == nil)
  #expect(IDevicesCommand.network(["--route", "bluetooth"]) == nil)
  #expect(IDevicesCommand.network(["--route", "usb", "--deadline", "3"]) == nil)
  #expect(IDevicesCommand.network(["--route", "usb", "extra"]) == nil)
  #expect(IDevicesCommand.network(["--other", "usb"]) == nil)
}
