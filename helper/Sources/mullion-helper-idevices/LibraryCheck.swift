// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz
//
// The checks around loading libimobiledevice and libplist
// (MobileDevice.load). Kept out of MobileDevice: each takes and returns
// plain values, so callers need no `unsafe`.

import Darwin
import MachO
import MullionHelperCore

enum LibraryCheck {
  #if arch(arm64)
    static let cpu = MachODependencies.arm64
  #else
    static let cpu = MachODependencies.x86_64
  #endif

  /// The user this process runs as: a library may be theirs or root's.
  static let user = getuid()

  /// Why one of `roots` or a library they load, at any depth, must not be
  /// loaded (MachODependencies.problem), or nil.
  static func problem(roots: [String]) -> String? {
    MachODependencies.problem(
      roots: roots,
      resolve: resolvedPath,
      links: linkProblem,
      problem: fileProblem,
      dependencies: { FileChecks.dependencies($0, cpu: cpu) }
    )
  }

  /// Why a folder holding a symlink on the way from `name` to its file
  /// must not be trusted (LibraryPaths.linkProblem), or nil.
  static func linkProblem(_ name: String) -> String? {
    LibraryPaths.linkProblem(
      path: name, user: user, lookup: FileChecks.fileStat, link: FileChecks.linkTarget)
  }

  /// Why the resolved file at `path` must not be loaded
  /// (LibraryPaths.problem), or nil.
  static func fileProblem(_ path: String) -> String? {
    LibraryPaths.problem(path: path, user: user, lookup: FileChecks.fileStat)
  }

  /// Every image now loaded outside /usr/lib and /System (this
  /// executable, the two libraries and all they depend on: libusbmuxd,
  /// libimobiledevice-glue, OpenSSL…) must pass the same checks
  /// (MachODependencies.loadedProblem). False, with a message on stderr,
  /// when one does not. An image loaded later (an OpenSSL provider module
  /// its config names) is not checked: main clears the OPENSSL_* variables
  /// that could point OpenSSL elsewhere (clearOpenSSLEnvironment).
  static func loadedImages() -> Bool {
    var images: [String] = []
    for index in 0..<_dyld_image_count() {
      guard let raw = unsafe _dyld_get_image_name(index) else { continue }
      images.append(unsafe String(cString: raw))
    }
    guard
      let problem = MachODependencies.loadedProblem(
        images: images, resolve: resolvedPath, links: linkProblem, problem: fileProblem)
    else { return true }
    refuse(problem)
    return false
  }

  static func refuse(_ problem: String) {
    printProblem("not using libimobiledevice: \(problem)")
  }

  /// dlopen failed: say why (dlerror), so exit 69 is not silent. The
  /// search goes on with the next folder.
  static func reportLoadError(_ path: String) {
    let reason = unsafe dlerror().map { unsafe String(cString: $0) } ?? "unknown error"
    printProblem("cannot load \(path): \(reason)")
  }
}
