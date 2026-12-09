// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Testing
@testable import MullionHelperCore

@Test func deviceLine() {
    #expect(DeviceLine.json(.init(id: "phone", name: "My iPhone", kind: "iphone", level: 42, charging: true))
        == #"{"id":"phone","name":"My iPhone","kind":"iphone","level":42,"charging":true}"#)
}

@Test func escapesName() {
    #expect(DeviceLine.json(.init(id: "w1", name: "Ana's \"Watch\"\t\\", kind: "watch", level: 5, charging: false))
        == #"{"id":"w1","name":"Ana's \"Watch\"\u0009\\","kind":"watch","level":5,"charging":false}"#)
}

@Test func missingNameUsesKind() {
    #expect(DeviceLine.json(.init(id: "p", name: nil, kind: "ipad", level: 9, charging: false))
        == #"{"id":"p","name":"iPad","kind":"ipad","level":9,"charging":false}"#)
    #expect(DeviceLine.json(.init(id: "w", name: "", kind: "watch", level: 9, charging: false))
        == #"{"id":"w","name":"Apple Watch","kind":"watch","level":9,"charging":false}"#)
}

@Test func kindFromDeviceClass() {
    #expect(DeviceLine.kind(deviceClass: "iPhone") == "iphone")
    #expect(DeviceLine.kind(deviceClass: nil) == "device")
}

@Test func realLevelRoundsHalfUp() {
    #expect(DeviceLine.level(fromReal: 76.5) == 77)
    #expect(DeviceLine.level(fromReal: 76.4) == 76)
}
