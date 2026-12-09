// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// JSON text built by hand, so key order stays fixed and the provider can
/// compare lines as text.
public enum JSONText {
    /// `text` as a JSON string literal: quote, backslash and control
    /// characters escaped (controls as \u00XX).
    public static func quote(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case _ where scalar.value < 0x20:
                let hex = String(scalar.value, radix: 16)
                out += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out + "\""
    }
}
