// swift-tools-version: 6.0
// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import PackageDescription

let package = Package(
    name: "mullion-helper",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "mullion-helper", targets: ["mullion-helper"]),
    ],
    targets: [
        // Logic without system frameworks, so it can be tested on its own.
        .target(name: "MullionHelperCore"),
        // Subcommands: the framework and library glue around the core.
        .executableTarget(name: "mullion-helper", dependencies: ["MullionHelperCore"]),
        .testTarget(name: "MullionHelperCoreTests", dependencies: ["MullionHelperCore"]),
    ],
    swiftLanguageModes: [.v6]
)
