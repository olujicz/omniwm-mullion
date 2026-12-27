// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// What this binary offers, for the provider's handshake
/// (`mullion-helper capabilities`).
///
/// `protocolVersion` goes up only when an existing command's arguments or
/// output change incompatibly. A new command adds a feature name and keeps
/// the protocol.
public enum Capabilities {
  public static let version = "0.2.0"
  static let protocolVersion = 1
  /// One name per subcommand the provider may use.
  static let features: [String] = ["watch-hyper", "idevices", "meetings"]

  /// One line: {"protocol":1,"version":"…","features":[…]}.
  public static func jsonLine() -> String {
    let names = features.map(JSONText.quote).joined(separator: ",")
    return "{\"protocol\":\(protocolVersion),\"version\":\(JSONText.quote(version)),"
      + "\"features\":[\(names)]}"
  }
}
