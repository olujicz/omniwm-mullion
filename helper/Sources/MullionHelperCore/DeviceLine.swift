// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// What a device is, as the "kind" of its JSON line: lockdown's
/// DeviceClass lowercased ("iphone", "ipad", "ipod"), "watch" for a paired
/// Apple Watch, "device" for any other class or none. Only these five: the
/// class comes from the device, and the provider treats "watch" lines apart.
public struct DeviceKind: RawRepresentable, Hashable, Sendable {
  public let rawValue: String
  public init(rawValue: String) { self.rawValue = rawValue }

  public static let iphone = Self(rawValue: "iphone")
  static let ipad = Self(rawValue: "ipad")
  static let ipod = Self(rawValue: "ipod")
  public static let watch = Self(rawValue: "watch")
  public static let device = Self(rawValue: "device")

  /// The name shown when the device reports none.
  public var displayName: String {
    switch self {
    case .iphone: "iPhone"
    case .ipad: "iPad"
    case .ipod: "iPod"
    case .watch: "Apple Watch"
    default: rawValue
    }
  }
}

/// One battery reading of an iPhone, iPad or Apple Watch.
public struct DeviceReading: Equatable, Sendable {
  public var id: String
  public var name: String?
  public var kind: DeviceKind
  public var level: Int
  public var charging: Bool

  public init(id: String, name: String?, kind: DeviceKind, level: Int, charging: Bool) {
    self.id = id
    self.name = name
    self.kind = kind
    self.level = level
    self.charging = charging
  }
}

/// The JSON line mullion-helper idevices prints per device, as the provider
/// publishes it in mullion.idevices.
public enum DeviceLine {
  /// The longest name printed, in characters: the device sets it, and the
  /// reading goes to every widget at each poll.
  public static let maxName = 64
  /// The longest id kept (a udid is 25 or 40).
  public static let maxID = 64

  /// {"id":…,"name":…,"kind":…,"level":…,"charging":…}, keys in this order.
  /// A missing or empty name becomes the kind's display name; a long one
  /// is cut to maxName characters.
  public static func json(_ r: DeviceReading) -> String {
    var name = r.kind.displayName
    if let given = r.name, !given.isEmpty { name = String(given.prefix(maxName)) }
    return "{\"id\":\(JSONText.quote(r.id)),\"name\":\(JSONText.quote(name)),"
      + "\"kind\":\(JSONText.quote(r.kind.rawValue)),"
      + "\"level\":\(r.level),\"charging\":\(r.charging)}"
  }

  /// {"untrusted":…}: a device on USB that does not trust this Mac yet, so
  /// its battery can't be read. Providers that don't know the line skip it.
  public static func untrusted(_ id: String) -> String {
    "{\"untrusted\":\(JSONText.quote(id))}"
  }

  /// The kind from lockdown's DeviceClass ("iPhone" → "iphone"); any
  /// other class, "Watch" included, is "device".
  public static func kind(deviceClass: String?) -> DeviceKind {
    switch deviceClass?.lowercased() {
    case "iphone": .iphone
    case "ipad": .ipad
    case "ipod": .ipod
    default: .device
    }
  }

  /// A udid as a device or the companion registry reports it, or nil
  /// unless it is 1 to maxID letters, digits and dashes: the provider
  /// keeps ids in files, one per line, and skips repeated ones.
  public static func id(_ raw: String?) -> String? {
    guard let raw, !raw.isEmpty, raw.utf8.count <= maxID,
      raw.utf8.allSatisfy({
        $0 == UInt8(ascii: "-") || (0x30...0x39).contains($0)
          || (0x41...0x5A).contains($0) || (0x61...0x7A).contains($0)
      })
    else { return nil }
    return raw
  }

  /// A battery level as the device reports it (an integer or a real),
  /// rounded half up, or nil unless it is a percentage in 0...100. A
  /// negative or out-of-range value means the reading is bad: the device
  /// is left out rather than shown with a wrong level.
  public static func level(_ value: Double) -> Int? {
    guard value.isFinite, value >= 0 else { return nil }
    let rounded = (value + 0.5).rounded(.down)
    guard rounded <= 100 else { return nil }
    return Int(rounded)
  }

  /// A level from libplist's integer node, which plist_get_uint_val hands
  /// over as 64 unsigned bits: read back as signed, so -1 stays -1 (and
  /// is no level) instead of a huge number.
  public static func level(uintBits: UInt64) -> Int? {
    level(Double(Int64(bitPattern: uintBits)))
  }
}
