// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// The modifier keys that make up Hyper, independent of CoreGraphics.
public struct Modifiers: OptionSet, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let command = Modifiers(rawValue: 1 << 0)
    public static let control = Modifiers(rawValue: 1 << 1)
    public static let option = Modifiers(rawValue: 1 << 2)
    public static let shift = Modifiers(rawValue: 1 << 3)
    /// Command+Control+Option+Shift.
    public static let defaultHyper: Modifiers = [.command, .control, .option, .shift]

    /// The modifiers named in OmniWM's hyperKeyModifiers setting, such as
    /// "Control+Option+Command": any spelling that contains a key's name or
    /// short name, in any case. Empty, missing or naming none of them:
    /// `defaultHyper`.
    public static func parse(_ spec: String?) -> Modifiers {
        guard let spec = spec?.lowercased(), !spec.isEmpty else { return .defaultHyper }
        var mask: Modifiers = []
        if spec.contains("command") || spec.contains("cmd") { mask.insert(.command) }
        if spec.contains("control") || spec.contains("ctrl") { mask.insert(.control) }
        if spec.contains("option") || spec.contains("opt") || spec.contains("alt") { mask.insert(.option) }
        if spec.contains("shift") { mask.insert(.shift) }
        return mask.isEmpty ? .defaultHyper : mask
    }

    /// The same keys as CGEventFlags raw bits, for CGEventFlags(rawValue:).
    /// Core does not import CoreGraphics, so the bits are written out:
    /// maskShift 1 << 17, maskControl 1 << 18, maskAlternate 1 << 19 and
    /// maskCommand 1 << 20 (NX_SHIFTMASK … NX_COMMANDMASK in IOLLEvent.h).
    public var eventFlags: UInt64 {
        var flags: UInt64 = 0
        if contains(.shift) { flags |= 1 << 17 }
        if contains(.control) { flags |= 1 << 18 }
        if contains(.option) { flags |= 1 << 19 }
        if contains(.command) { flags |= 1 << 20 }
        return flags
    }
}
