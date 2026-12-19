// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Darwin
import Foundation
import Testing

@testable import MullionHelperCore

/// A file at `path` holding a few bytes, with `mode`.
private func makeFile(_ path: String, mode: mode_t = 0o644) throws {
  guard FileManager.default.createFile(atPath: path, contents: Data("x".utf8)) else {
    throw CocoaError(.fileWriteUnknown)
  }
  #expect(chmod(path, mode) == 0)
}

/// Runs /bin/chmod with `arguments` (an ACL change, such as `+a`), and
/// whether it exited 0.
@discardableResult
private func chmodTool(_ arguments: [String]) throws -> Bool {
  let process = Process()
  process.executableURL = URL(fileURLWithPath: "/bin/chmod")
  process.arguments = arguments
  try process.run()
  process.waitUntilExit()
  return process.terminationStatus == 0
}

private var nobody: UInt32 { getpwnam("nobody")?.pointee.pw_uid ?? UInt32(bitPattern: -2) }

@Test func statsAFileWithItsOwnerAndMode() throws {
  try withTemporaryFolder { folder in
    let path = folder + "/lib.dylib"
    try makeFile(path, mode: 0o640)
    let info = try #require(FileChecks.fileStat(path))
    #expect(info.owner == getuid())
    #expect(info.isRegularFile)
    #expect(info.mode & 0o7777 == 0o640)
    #expect(info.aclWriters.isEmpty)
    #expect(LibraryPaths.isTrusted(info, user: getuid()))

    #expect(chmod(path, 0o664) == 0)
    let groupWritable = try #require(FileChecks.fileStat(path))
    #expect(groupWritable.mode & 0o7777 == 0o664)
    #expect(!LibraryPaths.isTrusted(groupWritable, user: getuid()))
  }
}

@Test func statsASymlinkAsOneAndAMissingPathAsNil() throws {
  try withTemporaryFolder { folder in
    let target = folder + "/real.dylib"
    let link = folder + "/link.dylib"
    try makeFile(target)
    try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: target)
    let info = try #require(FileChecks.fileStat(link))
    #expect(info.isSymlink)
    #expect(!LibraryPaths.isTrusted(info, user: getuid()))
    #expect(FileChecks.fileStat(folder + "/missing") == nil)
    let dir = try #require(FileChecks.fileStat(folder))
    #expect(dir.isDirectory)
  }
}

@Test func readsTheACLsWritersOnly() throws {
  try withTemporaryFolder { folder in
    let path = folder + "/lib.dylib"
    try makeFile(path)
    // Reading or a deny entry lets no one change the file.
    #expect(try chmodTool(["+a", "user:nobody allow read", path]))
    #expect(try chmodTool(["+a", "user:nobody deny write", path]))
    #expect(FileChecks.aclWriters(path).isEmpty)
    #expect(try chmodTool(["+a", "user:nobody allow write", path]))
    #expect(FileChecks.aclWriters(path) == [.user(nobody)])
    #expect(try chmodTool(["+a", "group:staff allow delete", path]))
    #expect(Set(entries(FileChecks.aclWriters(path))) == ["user \(nobody)", "group 20"])
    let info = try #require(FileChecks.fileStat(path))
    #expect(info.aclWriters.count == 2)
    #expect(!LibraryPaths.isTrusted(info, user: getuid()))
  }
}

@Test func readsEachChangePermission() throws {
  try withTemporaryFolder { folder in
    for (index, permission) in [
      "write", "append", "delete", "writeattr", "writeextattr", "writesecurity", "chown",
    ].enumerated() {
      let path = folder + "/f\(index)"
      try makeFile(path)
      #expect(try chmodTool(["+a", "user:nobody allow \(permission)", path]))
      #expect(FileChecks.aclWriters(path) == [.user(nobody)], "\(permission)")
    }
    let dir = folder + "/d"
    #expect(mkdir(dir, 0o755) == 0)
    #expect(try chmodTool(["+a", "group:staff allow add_subdirectory,delete_child", dir]))
    #expect(FileChecks.aclWriters(dir) == [.group(20)])
    #expect(
      !LibraryPaths.isTrustedDirectory(try #require(FileChecks.fileStat(dir)), user: getuid()))
  }
}

@Test func readsASymlinksOwnACLNotItsTargets() throws {
  try withTemporaryFolder { folder in
    let target = folder + "/real.dylib"
    let link = folder + "/link.dylib"
    try makeFile(target)
    try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: target)
    #expect(try chmodTool(["+a", "user:nobody allow write", target]))
    #expect(FileChecks.aclWriters(link).isEmpty)
    #expect(try chmodTool(["-h", "+a", "user:nobody allow write", link]))
    #expect(FileChecks.aclWriters(link) == [.user(nobody)])
    #expect(FileChecks.aclWriters(folder + "/missing").isEmpty)
  }
}

@Test func readsLinkTargets() throws {
  try withTemporaryFolder { folder in
    let file = folder + "/real.dylib"
    try makeFile(file)
    try FileManager.default.createSymbolicLink(
      atPath: folder + "/abs", withDestinationPath: file)
    try FileManager.default.createSymbolicLink(
      atPath: folder + "/rel", withDestinationPath: "../x/real.dylib")
    #expect(FileChecks.linkTarget(folder + "/abs") == file)
    #expect(FileChecks.linkTarget(folder + "/rel") == "../x/real.dylib")
    #expect(FileChecks.linkTarget(file) == nil)
    #expect(FileChecks.linkTarget(folder) == nil)
    #expect(FileChecks.linkTarget(folder + "/missing") == nil)
  }
}

@Test func readsTheDependenciesOfAFile() throws {
  // /bin/ls is on every Mac, as a file (not only in the shared cache).
  let ls = FileChecks.dependencies("/bin/ls", cpu: MachODependencies.arm64)
  #expect(ls?.contains("/usr/lib/libSystem.B.dylib") == true)
  #expect(FileChecks.dependencies("/no/such/file", cpu: MachODependencies.arm64) == nil)
  try withTemporaryFolder { folder in
    let text = folder + "/script"
    try makeFile(text)
    #expect(FileChecks.dependencies(text, cpu: MachODependencies.arm64) == nil)
  }
}

/// ACL writers as comparable text.
private func entries(_ writers: [ACLWriter]) -> [String] {
  writers.map {
    switch $0 {
    case .user(let id): "user \(id)"
    case .group(let id): "group \(id)"
    case .unknown: "unknown"
    }
  }
}
