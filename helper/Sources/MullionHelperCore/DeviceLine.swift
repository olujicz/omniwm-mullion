// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// One battery reading of an iPhone, iPad or Apple Watch.
public struct DeviceReading: Equatable, Sendable {
    public var id: String
    public var name: String?
    public var kind: String
    public var level: Int
    public var charging: Bool

    public init(id: String, name: String?, kind: String, level: Int, charging: Bool) {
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
    /// {"id":…,"name":…,"kind":…,"level":…,"charging":…}, keys in this order.
    /// A missing or empty name becomes the kind's display name.
    public static func json(_ r: DeviceReading) -> String {
        let name = (r.name?.isEmpty ?? true) ? displayName(kind: r.kind) : r.name!
        return "{\"id\":\(JSONText.quote(r.id)),\"name\":\(JSONText.quote(name)),\"kind\":\(JSONText.quote(r.kind)),"
            + "\"level\":\(r.level),\"charging\":\(r.charging)}"
    }

    /// The kind from lockdown's DeviceClass ("iPhone" → "iphone").
    public static func kind(deviceClass: String?) -> String {
        guard let deviceClass, !deviceClass.isEmpty else { return "device" }
        return deviceClass.lowercased()
    }

    /// A battery level as the device reports it (an integer or a real),
    /// rounded half up, or nil unless it is a percentage in 0...100. A
    /// negative or out-of-range value means the reading is bad: the device
    /// is left out rather than shown with a wrong level.
    /// A level from libplist's integer node, which plist_get_uint_val hands
    /// over as 64 unsigned bits: read back as signed, so -1 stays -1 (and
    /// is no level) instead of a huge number.
    public static func level(uintBits: UInt64) -> Int? {
        level(Double(Int64(bitPattern: uintBits)))
    }

    public static func level(_ value: Double) -> Int? {
        guard value.isFinite, value >= 0 else { return nil }
        let rounded = (value + 0.5).rounded(.down)
        guard rounded <= 100 else { return nil }
        return Int(rounded)
    }

    static func displayName(kind: String) -> String {
        switch kind {
        case "iphone": "iPhone"
        case "ipad": "iPad"
        case "ipod": "iPod"
        case "watch": "Apple Watch"
        default: kind
        }
    }
}
