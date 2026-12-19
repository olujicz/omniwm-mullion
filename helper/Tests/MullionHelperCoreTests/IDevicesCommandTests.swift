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
  #expect(IDevicesCommand.route(["--route", "usb"]) == .usb)
  #expect(IDevicesCommand.route(["--route", "network"]) == .network)
}

@Test func refusesBadIDevicesArguments() {
  #expect(IDevicesCommand.route([]) == nil)
  #expect(IDevicesCommand.route(["--route"]) == nil)
  #expect(IDevicesCommand.route(["--route", "bluetooth"]) == nil)
  #expect(IDevicesCommand.route(["--route", "USB"]) == nil)
  #expect(IDevicesCommand.route(["--route", "usb", "--deadline", "3"]) == nil)
  #expect(IDevicesCommand.route(["--route", "usb", "extra"]) == nil)
  #expect(IDevicesCommand.route(["--other", "usb"]) == nil)
}
