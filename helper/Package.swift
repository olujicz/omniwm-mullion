// swift-tools-version: 6.0
// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import PackageDescription

let package = Package(
    name: "mullion-helper",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "mullion-helper", targets: ["mullion-helper"]),
        .executable(name: "mullion-helper-idevices", targets: ["mullion-helper-idevices"]),
    ],
    targets: [
        // Logic without system frameworks, so it can be tested on its own.
        .target(name: "MullionHelperCore"),
        // capabilities and watch-hyper (with OmniWM's Input Monitoring):
        // signed with library validation on. Its idevices command runs
        // mullion-helper-idevices.
        .executableTarget(name: "mullion-helper", dependencies: ["MullionHelperCore"]),
        // idevices: loads Homebrew's libimobiledevice, so it is signed with
        // library validation off, and holds no permission (mullion-helper
        // disclaims OmniWM's when it starts it).
        .executableTarget(name: "mullion-helper-idevices", dependencies: ["MullionHelperCore"]),
        .testTarget(name: "MullionHelperCoreTests", dependencies: ["MullionHelperCore"]),
    ],
    swiftLanguageModes: [.v6]
)
