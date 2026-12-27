// swift-tools-version: 6.2
// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import PackageDescription

/// Swift 7 behaviour, on now: `any` written out for existentials, imports
/// internal unless marked public, a module's members visible only where
/// it is imported, conformances isolated as their types are, nonisolated
/// async functions run on their caller's actor, and weak captures that
/// cannot be reassigned. Every warning is an error.
let upcoming: [SwiftSetting] = [
  .treatAllWarnings(as: .error),
  .enableUpcomingFeature("ExistentialAny"),
  .enableUpcomingFeature("InternalImportsByDefault"),
  .enableUpcomingFeature("MemberImportVisibility"),
  .enableUpcomingFeature("InferIsolatedConformances"),
  .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
  .enableUpcomingFeature("ImmutableWeakCaptures"),
]

/// For the code that ships, strict memory safety too: every unsafe
/// pointer, C call and bit cast is marked `unsafe`, so the code that loads
/// Homebrew's libraries with library validation off shows where it trusts
/// what. Not for the tests, where #expect's expansions cannot be marked.
let shipped = upcoming + [.strictMemorySafety()]

let package = Package(
  name: "mullion-helper",
  platforms: [.macOS(.v15)],
  products: [
    .executable(name: "mullion-helper", targets: ["mullion-helper"]),
    .executable(name: "mullion-helper-idevices", targets: ["mullion-helper-idevices"]),
  ],
  targets: [
    // Logic without system frameworks, so it can be tested on its own.
    .target(name: "MullionHelperCore", swiftSettings: shipped),
    // capabilities, watch-hyper (with OmniWM's Input Monitoring) and
    // meetings (with its Calendars access): signed with library validation
    // on. Its idevices command runs
    // mullion-helper-idevices.
    .executableTarget(
      name: "mullion-helper", dependencies: ["MullionHelperCore"], swiftSettings: shipped),
    // idevices: loads Homebrew's libimobiledevice, so it is signed with
    // library validation off, and holds no permission (mullion-helper
    // disclaims OmniWM's when it starts it). Its embedded Info.plist
    // lets macOS ask for Local Network access for it, for Wi-Fi reads.
    // SwiftPM does not know the binary depends on that file: after
    // editing it, run `swift package clean` so the next build links it.
    .executableTarget(
      name: "mullion-helper-idevices",
      dependencies: ["MullionHelperCore"],
      swiftSettings: shipped,
      linkerSettings: [
        .unsafeFlags([
          "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT",
          "-Xlinker", "__info_plist",
          "-Xlinker", Context.packageDirectory + "/mullion-helper-idevices.Info.plist",
        ])
      ]
    ),
    .testTarget(
      name: "MullionHelperCoreTests", dependencies: ["MullionHelperCore"], swiftSettings: upcoming),
  ]
)
