// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Foundation
import Testing

@testable import MullionHelperCore

// Key order is fixed (protocol, version, features): the provider and tests
// may compare the line as text.
@Test func capabilitiesLine() throws {
  let line = Capabilities.jsonLine()
  #expect(
    line.hasPrefix(#"{"protocol":1,"version":"# + "\"\(Capabilities.version)\"" + #","features":["#)
  )
  let object = try #require(
    try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
  #expect(object["features"] as? [String] == Capabilities.features)
}

@Test func capabilitiesIsOneLine() {
  #expect(!Capabilities.jsonLine().contains("\n"))
}
