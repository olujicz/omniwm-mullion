// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Testing

@testable import MullionHelperCore

@Test func deviceLine() {
  #expect(
    DeviceLine.json(.init(id: "phone", name: "My iPhone", kind: .iphone, level: 42, charging: true))
      == #"{"id":"phone","name":"My iPhone","kind":"iphone","level":42,"charging":true}"#)
}

@Test func untrustedLine() {
  #expect(DeviceLine.untrusted("phone") == #"{"untrusted":"phone"}"#)
}

@Test func escapesName() {
  #expect(
    DeviceLine.json(
      .init(id: "w1", name: "Ana's \"Watch\"\t\\", kind: .watch, level: 5, charging: false))
      == #"{"id":"w1","name":"Ana's \"Watch\"\u0009\\","kind":"watch","level":5,"charging":false}"#)
}

@Test func missingNameUsesKind() {
  #expect(
    DeviceLine.json(.init(id: "p", name: nil, kind: .ipad, level: 9, charging: false))
      == #"{"id":"p","name":"iPad","kind":"ipad","level":9,"charging":false}"#)
  #expect(
    DeviceLine.json(.init(id: "w", name: "", kind: .watch, level: 9, charging: false))
      == #"{"id":"w","name":"Apple Watch","kind":"watch","level":9,"charging":false}"#)
}

@Test func kindFromDeviceClass() {
  #expect(DeviceLine.kind(deviceClass: "iPhone") == .iphone)
  #expect(DeviceLine.kind(deviceClass: nil) == .device)
  #expect(DeviceLine.kind(deviceClass: "") == .device)
}

// The class comes from the device: only the known kinds print, so a
// device cannot call itself a watch (left out of the USB ids) or anything
// else.
@Test func unknownKindIsDevice() {
  #expect(DeviceLine.kind(deviceClass: "AppleTV") == .device)
  #expect(DeviceLine.kind(deviceClass: "Watch") == .device)
  #expect(DeviceLine.kind(deviceClass: "iPad") == .ipad)
  #expect(DeviceLine.kind(deviceClass: "IPOD") == .ipod)
}

// A device sets its own name: a huge one is cut, not sent to every widget.
@Test func longNameIsCut() {
  let line = DeviceLine.json(
    .init(
      id: "p", name: String(repeating: "x", count: 5000), kind: .iphone, level: 1, charging: false))
  #expect(line.contains("\"" + String(repeating: "x", count: DeviceLine.maxName) + "\""))
  #expect(line.count < 200)
}

@Test func idsAreUdids() {
  #expect(DeviceLine.id("00008110-001A2B3C4D5E801E") == "00008110-001A2B3C4D5E801E")
  #expect(DeviceLine.id("a1b2c3d4e5f60718293a4b5c6d7e8f9012345678") != nil)
  #expect(DeviceLine.id(nil) == nil)
  #expect(DeviceLine.id("") == nil)
  #expect(DeviceLine.id("phone\nwatch") == nil)
  #expect(DeviceLine.id("../x") == nil)
  #expect(DeviceLine.id(String(repeating: "a", count: DeviceLine.maxID + 1)) == nil)
}

@Test func levelInRange() {
  #expect(DeviceLine.level(0) == 0)
  #expect(DeviceLine.level(42) == 42)
  #expect(DeviceLine.level(100) == 100)
}

@Test func realLevelRoundsHalfUp() {
  #expect(DeviceLine.level(76.5) == 77)
  #expect(DeviceLine.level(76.4) == 76)
  #expect(DeviceLine.level(100.4) == 100)
}

@Test func levelOutOfRangeIsNil() {
  #expect(DeviceLine.level(-1) == nil)
  #expect(DeviceLine.level(-0.2) == nil)
  #expect(DeviceLine.level(101) == nil)
  #expect(DeviceLine.level(100.5) == nil)
  #expect(DeviceLine.level(Double(Int64.max)) == nil)
  #expect(DeviceLine.level(.nan) == nil)
  #expect(DeviceLine.level(.infinity) == nil)
}

@Test func levelFromPlistIntegerBits() {
  #expect(DeviceLine.level(uintBits: 80) == 80)
  #expect(DeviceLine.level(uintBits: UInt64(bitPattern: -1)) == nil)
  #expect(DeviceLine.level(uintBits: 101) == nil)
}
