// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Darwin
import Testing

@testable import MullionHelperCore

private func le(_ v: UInt32) -> [UInt8] { (0..<4).map { UInt8(truncatingIfNeeded: v >> (8 * $0)) } }
private func be(_ v: UInt32) -> [UInt8] { le(v).reversed() }

/// A dylib load command (cmd) naming `name`, padded to 8 bytes.
private func dylib(_ cmd: UInt32, _ name: String) -> [UInt8] {
  var text = Array(name.utf8) + [0]
  while !(24 + text.count).isMultiple(of: 8) { text.append(0) }
  return le(cmd) + le(UInt32(24 + text.count)) + le(24) + le(2) + le(0x10000) + le(0x10000) + text
}

/// A thin 64-bit Mach-O for `cpu` with these load commands.
private func macho(cpu: UInt32 = MachODependencies.arm64, _ commands: [[UInt8]]) -> [UInt8] {
  let body = commands.flatMap(\.self)
  return le(0xFEED_FACF) + le(cpu) + le(0) + le(6) + le(UInt32(commands.count))
    + le(UInt32(body.count))
    + le(0) + le(0) + body
}

private func reader(_ file: [UInt8]) -> (Int, Int) -> [UInt8]? {
  { offset, count in
    guard offset >= 0, count >= 0, offset + count <= file.count else { return nil }
    return Array(file[offset..<(offset + count)])
  }
}

/// The install names `file` loads, for `cpu`.
private func names(_ file: [UInt8], cpu: UInt32 = MachODependencies.arm64) -> [String]? {
  MachODependencies.dependencies(cpu: cpu, read: reader(file))
}

@Test func readsEveryKindOfDylibCommand() {
  let file = macho([
    dylib(0xD, "/opt/homebrew/lib/self.dylib"),  // LC_ID_DYLIB: not a dependency
    dylib(0xC, "/opt/homebrew/opt/a/lib/a.dylib"),
    dylib(0x8000_0018, "/opt/homebrew/opt/b/lib/b.dylib"),
    dylib(0x8000_001F, "@loader_path/c.dylib"),
    dylib(0xC, "/usr/lib/libSystem.B.dylib"),
  ])
  #expect(
    names(file) == [
      "/opt/homebrew/opt/a/lib/a.dylib", "/opt/homebrew/opt/b/lib/b.dylib",
      "@loader_path/c.dylib", "/usr/lib/libSystem.B.dylib",
    ])
}

@Test func picksTheSliceOfAFatFile() {
  let intel = macho(cpu: MachODependencies.x86_64, [dylib(0xC, "/usr/local/x.dylib")])
  let arm = macho([dylib(0xC, "/opt/homebrew/a.dylib")])
  let header = be(0xCAFE_BABE) + be(2)
  let entries = 2 * 20
  let intelAt = UInt32(header.count + entries)
  let armAt = intelAt + UInt32(intel.count)
  let table =
    be(MachODependencies.x86_64) + be(3) + be(intelAt) + be(UInt32(intel.count)) + be(0)
    + be(MachODependencies.arm64) + be(0) + be(armAt) + be(UInt32(arm.count)) + be(0)
  let file = header + table + intel + arm
  #expect(
    names(file) == [
      "/opt/homebrew/a.dylib"
    ])
  #expect(
    names(file, cpu: MachODependencies.x86_64) == [
      "/usr/local/x.dylib"
    ])
}

@Test func refusesWhatIsNotAMatchingMachO() {
  #expect(
    names(Array("#!/bin/sh\n".utf8))
      == nil)
  let tooShort: [UInt8] = [0xCF, 0xFA]
  #expect(names(tooShort) == nil)
  let intel = macho(cpu: MachODependencies.x86_64, [])
  #expect(names(intel) == nil)
}

@Test func refusesMalformedCommands() {
  var file = macho([dylib(0xC, "/opt/homebrew/a.dylib")])
  file[20] = 0xFF  // sizeofcmds past the end of the file
  #expect(names(file) == nil)
  var short = macho([dylib(0xC, "/opt/homebrew/a.dylib")])
  short[32 + 4] = 4  // cmdsize below 8
  #expect(names(short) == nil)
}

/// One dylib command after the header (at 32), changed by `edit`.
private func editedDylib(_ edit: (inout [UInt8]) -> Void) -> [String]? {
  var file = macho([dylib(0xC, "/opt/homebrew/a.dylib")])
  edit(&file)
  return names(file)
}

@Test func refusesMalformedDylibCommands() {
  #expect(editedDylib { _ in } == ["/opt/homebrew/a.dylib"])
  #expect(editedDylib { $0[16] = 2 } == nil)  // ncmds past sizeofcmds
  #expect(editedDylib { $0[32 + 4] = 16 } == nil)  // cmdsize too small for a dylib_command
  #expect(editedDylib { $0[32 + 8] = 8 } == nil)  // name inside the fixed fields
  #expect(editedDylib { $0[32 + 8] = 0xF0 } == nil)  // name past the command
  #expect(editedDylib { $0[32 + 24] = 0xFF } == nil)  // name not UTF-8
  #expect(editedDylib { $0[32 + 24] = 0 } == nil)  // empty name
}

@Test func refusesFatTablesOfBadSize() {
  let slice = macho([dylib(0xC, "/opt/homebrew/a.dylib")])
  for count: UInt32 in [0, 64] {
    let file =
      be(0xCAFE_BABE) + be(count) + be(MachODependencies.arm64) + be(0) + be(28) + be(0) + be(0)
      + slice
    #expect(names(file) == nil)
  }
}

@Test func refusesFatOffsetsPastInt() {
  // A 64-bit fat file whose arm64 slice starts at `offset`. The reader
  // serves the slice at any offset past the table, so only the range
  // checks stand between such an offset and a trap.
  let slice = macho([dylib(0xC, "/opt/homebrew/a.dylib")])
  func names(offset: UInt64) -> [String]? {
    let file =
      be(0xCAFE_BABF) + be(1) + be(MachODependencies.arm64) + be(0)
      + be(UInt32(offset >> 32)) + be(UInt32(truncatingIfNeeded: offset)) + be(0)
      + be(UInt32(slice.count))
      + be(0) + be(0)
    return MachODependencies.dependencies(cpu: MachODependencies.arm64) { at, count in
      if at < file.count { return at + count <= file.count ? Array(file[at..<(at + count)]) : nil }
      let rel = at - min(Int(clamping: offset), at)
      return rel + count <= slice.count ? Array(slice[rel..<(rel + count)]) : nil
    }
  }
  #expect(names(offset: 0x100) == ["/opt/homebrew/a.dylib"])
  #expect(names(offset: UInt64.max) == nil)  // past Int.max
  #expect(names(offset: UInt64(Int.max)) == nil)  // header end overflows
}

@Test func resolvesInstallNames() {
  #expect(
    MachODependencies.path(of: "/opt/homebrew/a.dylib", loader: "/x/y.dylib")
      == "/opt/homebrew/a.dylib")
  #expect(
    MachODependencies.path(of: "@loader_path/c.dylib", loader: "/opt/lib/y.dylib")
      == "/opt/lib/c.dylib")
  #expect(MachODependencies.path(of: "@loader_path/c.dylib", loader: "/y.dylib") == "/c.dylib")
  #expect(MachODependencies.path(of: "@rpath/c.dylib", loader: "/opt/lib/y.dylib") == nil)
  #expect(MachODependencies.path(of: "@executable_path/c.dylib", loader: "/opt/lib/y.dylib") == nil)
}

/// A library tree: path → its dependencies.
private let tree: [String: [String]] = [
  "/h/imd.dylib": ["/h/glue.dylib", "/usr/lib/libSystem.B.dylib", "/h/plist.dylib"],
  "/h/plist.dylib": ["/usr/lib/libSystem.B.dylib"],
  "/h/glue.dylib": ["@loader_path/ssl.dylib"],
  "/h/ssl.dylib": ["/h/plist.dylib"],
]

private func walk(
  bad: String? = nil, badLink: String? = nil,
  tree: [String: [String]] = tree
) -> (String?, [String]) {
  var checked: [String] = []
  let reason = MachODependencies.problem(
    roots: ["/h/plist.dylib", "/h/imd.dylib"],
    resolve: { tree[$0] != nil ? $0 : nil },
    links: { $0 == badLink ? "\($0) has a bad link" : nil },
    problem: {
      checked.append($0)
      return $0 == bad ? "\($0) is bad" : nil
    },
    dependencies: { tree[$0] }
  )
  return (reason, checked)
}

@Test func checksEveryDependencyOnce() {
  let (reason, checked) = walk()
  #expect(reason == nil)
  #expect(Set(checked) == ["/h/imd.dylib", "/h/plist.dylib", "/h/glue.dylib", "/h/ssl.dylib"])
  #expect(checked.count == 4)
}

@Test func stopsAtADeepUntrustedDependency() {
  #expect(walk(bad: "/h/ssl.dylib").0 == "/h/ssl.dylib is bad")
}

@Test func checksTheLinksOfEveryNameBeforeResolvingIt() {
  // As the loader names it, before @loader_path is resolved away.
  #expect(walk(badLink: "/h/ssl.dylib").0 == "/h/ssl.dylib has a bad link")
  #expect(walk(badLink: "/h/imd.dylib").0 == "/h/imd.dylib has a bad link")
}

@Test func refusesMissingAndUncheckableDependencies() {
  var missing = tree
  missing["/h/glue.dylib"] = ["/h/gone.dylib"]
  #expect(walk(tree: missing).0 == "/h/gone.dylib cannot be resolved")
  var rpath = tree
  rpath["/h/glue.dylib"] = ["@rpath/ssl.dylib"]
  #expect(
    walk(tree: rpath).0
      == "/h/glue.dylib loads @rpath/ssl.dylib, which cannot be checked before loading")
  let unreadable = MachODependencies.problem(
    roots: ["/h/a.dylib"], resolve: { $0 }, links: { _ in nil }, problem: { _ in nil },
    dependencies: { _ in nil }
  )
  #expect(unreadable == "/h/a.dylib is not a readable Mach-O library")
}

// The images dyld has loaded are checked as the libraries were before
// loading, but without following their dependencies, which are loaded
// images too; the system's are skipped.
@Test func checksEveryLoadedImageOutsideTheSystem() {
  var checked: [String] = []
  let first = MachODependencies.loadedProblem(
    images: [
      "/x/mullion-helper-idevices", "/usr/lib/libSystem.B.dylib", "/h/imd.dylib", "/h/gone.dylib",
    ],
    resolve: { $0 == "/h/gone.dylib" ? nil : $0 },
    links: { _ in nil },
    problem: {
      checked.append($0)
      return nil
    }
  )
  #expect(first == "/h/gone.dylib cannot be resolved")
  #expect(checked == ["/x/mullion-helper-idevices", "/h/imd.dylib"])

  func reason(bad: String? = nil, badLink: String? = nil) -> String? {
    MachODependencies.loadedProblem(
      images: ["/h/a.dylib", "/System/Library/x", "/h/b.dylib"], resolve: { $0 },
      links: { $0 == badLink ? "\($0) has a bad link" : nil },
      problem: { $0 == bad ? "\($0) is bad" : nil })
  }
  #expect(reason() == nil)
  #expect(reason(bad: "/h/b.dylib") == "/h/b.dylib is bad")
  #expect(reason(badLink: "/h/a.dylib") == "/h/a.dylib has a bad link")
}
