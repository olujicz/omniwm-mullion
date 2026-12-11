// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Testing

@testable import MullionHelperCore

@Test func deviceLine() {
    #expect(
        DeviceLine.json(.init(id: "phone", name: "My iPhone", kind: .iphone, level: 42, charging: true))
            == #"{"id":"phone","name":"My iPhone","kind":"iphone","level":42,"charging":true}"#)
}

@Test func escapesName() {
    #expect(
        DeviceLine.json(.init(id: "w1", name: "Ana's \"Watch\"\t\\", kind: .watch, level: 5, charging: false))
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

@Test func unknownKindPrintsAsItIs() {
    let kind = DeviceLine.kind(deviceClass: "AppleTV")
    #expect(kind.rawValue == "appletv")
    #expect(
        DeviceLine.json(.init(id: "t", name: nil, kind: kind, level: 1, charging: false))
            == #"{"id":"t","name":"appletv","kind":"appletv","level":1,"charging":false}"#)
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
