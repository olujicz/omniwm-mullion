// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// An overall time limit, in seconds on any steady clock.
public struct Deadline: Sendable {
    public let end: Double

    public init(seconds: Double, start: Double) {
        end = start + seconds
    }

    public func remaining(now: Double) -> Double {
        max(0, end - now)
    }

    public func expired(now: Double) -> Bool {
        now >= end
    }
}
