// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// What lstat says about one path: owner, group and st_mode, and who its
/// access control list (ACL) lets change it besides.
public struct FileStat: Equatable, Sendable {
  public var owner: UInt32
  public var group: UInt32
  public var mode: UInt16
  /// Each ACL entry that allows writing, deleting, or changing the
  /// path's attributes, owner or permissions.
  public var aclWriters: [ACLWriter]

  public init(owner: UInt32, group: UInt32, mode: UInt16, aclWriters: [ACLWriter] = []) {
    self.owner = owner
    self.group = group
    self.mode = mode
    self.aclWriters = aclWriters
  }

  private static let typeMask: UInt16 = 0o170000  // S_IFMT
  public var isRegularFile: Bool { mode & Self.typeMask == 0o100000 }  // S_IFREG
  public var isDirectory: Bool { mode & Self.typeMask == 0o040000 }  // S_IFDIR
  public var isSymlink: Bool { mode & Self.typeMask == 0o120000 }  // S_IFLNK
}

/// Whom an ACL entry grants a change to.
public enum ACLWriter: Equatable, Sendable {
  case user(UInt32)
  case group(UInt32)
  /// An entry that could not be read, or whose qualifier is neither.
  case unknown
}

/// Where to look for libimobiledevice-1.0.dylib and libplist-2.0.dylib, and
/// which files there are safe to load.
///
/// mullion-helper-idevices turns library validation off, so it checks every
/// library it loads, and the folders above it: someone who could replace
/// the file, or rename a folder on its path, could run code in it.
public enum LibraryPaths {
  /// Homebrew's folders, Apple Silicon first.
  public static let candidates = ["/opt/homebrew/lib", "/usr/local/lib"]

  private static let groupWrite: UInt16 = 0o020  // S_IWGRP
  private static let otherWrite: UInt16 = 0o002  // S_IWOTH
  /// Groups whose members can already become root: wheel and admin.
  /// Homebrew leaves its own folders (Cellar, lib) writable by admin.
  private static let rootEquivalentGroups: Set<UInt32> = [0, 80]

  /// Whether a library file, by its stat (owner and st_mode; the group
  /// does not matter), may be loaded by a process whose user is `user`: a
  /// regular file that root or the user owns, that neither the group nor
  /// others can write, and whose ACL lets no one else change it.
  static func isTrusted(_ file: FileStat, user: UInt32) -> Bool {
    file.isRegularFile
      && file.mode & (groupWrite | otherWrite) == 0
      && (file.owner == 0 || file.owner == user)
      && file.aclWriters.allSatisfy { isTrustedWriter($0, user: user, groups: []) }
  }

  /// Whether an ACL entry's grantee may change the path: root, the user,
  /// or one of `groups` (for a folder, wheel and admin, as its mode bits).
  private static func isTrustedWriter(_ writer: ACLWriter, user: UInt32, groups: Set<UInt32>)
    -> Bool
  {
    switch writer {
    case .user(let id): id == 0 || id == user
    case .group(let id): groups.contains(id)
    case .unknown: false
    }
  }

  /// Whether a folder on a library's path may be trusted: a directory
  /// that root or the user owns, not writable by others, writable by its
  /// group only when that group is wheel or admin, and whose ACL lets no
  /// one else change it.
  static func isTrustedDirectory(_ folder: FileStat, user: UInt32) -> Bool {
    folder.isDirectory
      && folder.mode & otherWrite == 0
      && (folder.mode & groupWrite == 0 || rootEquivalentGroups.contains(folder.group))
      && (folder.owner == 0 || folder.owner == user)
      && folder.aclWriters.allSatisfy {
        isTrustedWriter($0, user: user, groups: rootEquivalentGroups)
      }
  }

  /// The folders above an absolute path, nearest first, ending with "/".
  static func parents(of path: String) -> [String] {
    var out: [String] = []
    var current = Substring(path)
    while let slash = current.lastIndex(of: "/") {
      let parent = slash == current.startIndex ? "/" : String(current[..<slash])
      out.append(parent)
      if parent == "/" { break }
      current = Substring(parent)
    }
    return out
  }

  /// Why the library at `path` (absolute and resolved: no symlinks, no
  /// "." or "..") must not be loaded, or nil when it and every folder up
  /// to "/" are trusted. `lookup` is lstat; nil when the path is missing.
  public static func problem(path: String, user: UInt32, lookup: (String) -> FileStat?) -> String? {
    guard path.hasPrefix("/"),
      !path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." })
    else {
      return "\(path) is not a resolved absolute path"
    }
    guard let file = lookup(path) else { return "\(path) cannot be read" }
    guard isTrusted(file, user: user) else {
      return "\(path) must be a file owned by root or you, and not writable by group or others"
    }
    for dir in parents(of: path) {
      if let reason = folderProblem(dir, user: user, lookup: lookup) { return reason }
    }
    return nil
  }

  /// Why `dir` is not a trusted folder (isTrustedDirectory), or nil.
  private static func folderProblem(_ dir: String, user: UInt32, lookup: (String) -> FileStat?)
    -> String?
  {
    guard let folder = lookup(dir) else { return "\(dir) cannot be read" }
    guard isTrustedDirectory(folder, user: user) else {
      return "\(dir) must be a folder owned by root or you, and not writable by others "
        + "(nor its group, unless that is admin)"
    }
    return nil
  }

  /// Why a symlink on the way from `path` (absolute, as dyld is given it)
  /// to the file it names could be replaced, or nil: each folder holding
  /// one, and every folder above it up to "/", must pass the same folder
  /// check as problem(path:user:lookup:). dyld follows the links itself
  /// (Homebrew's lib and opt folders hold them), so checking only the
  /// resolved path leaves those folders out. The resolved file is left to
  /// problem(path:user:lookup:). `lookup` is lstat, `link` readlink: a
  /// symlink's target, nil for anything else.
  public static func linkProblem(
    path: String, user: UInt32, lookup: (String) -> FileStat?, link: (String) -> String?
  ) -> String? {
    guard path.hasPrefix("/") else { return "\(path) is not an absolute path" }
    guard let holders = linkFolders(of: path, link: link) else {
      return "\(path) has too many symlinks to follow"
    }
    var checked: Set<String> = []
    for holder in holders {
      for dir in [holder] + parents(of: holder) where checked.insert(dir).inserted {
        if let reason = folderProblem(dir, user: user, lookup: lookup) { return reason }
      }
    }
    return nil
  }

  /// The folders, resolved, that hold a symlink on the way from `path`
  /// (absolute) to the file it names, or that the walk enters and then
  /// leaves by "..", each once, in the order first met; nil when there
  /// are more than 32 links (MAXSYMLINKS), as in a loop. With the folders
  /// above each, and the resolved file's (problem(path:user:lookup:)),
  /// that is every folder the walk visits: any other one is above a later
  /// one. `link` as in linkProblem.
  static func linkFolders(of path: String, link: (String) -> String?) -> [String]? {
    var folders: [String] = []
    func add(_ folder: String) {
      if !folders.contains(folder) { folders.append(folder) }
    }
    // The resolved part so far, "" for "/"; the parts still to walk,
    // last one first.
    var resolved = ""
    var rest = path.split(separator: "/").reversed().map(String.init)
    var hops = 0
    let maxSymlinks = 32  // MAXSYMLINKS
    while let part = rest.popLast() {
      if part == "." { continue }
      if part == ".." {
        if !resolved.isEmpty { add(resolved) }
        resolved = String(resolved[..<(resolved.lastIndex(of: "/") ?? resolved.startIndex)])
        continue
      }
      let next = resolved + "/" + part
      guard let target = link(next) else {
        resolved = next
        continue
      }
      hops += 1
      guard hops <= maxSymlinks else { return nil }
      add(resolved.isEmpty ? "/" : resolved)
      rest += target.split(separator: "/").reversed().map(String.init)
      if target.hasPrefix("/") { resolved = "" }
    }
    return folders
  }

  /// Whether a loaded image (as dyld names it) is part of the system:
  /// under /usr/lib or /System, on the sealed system volume. Their files
  /// may live only in the shared cache, so they are not looked up; every
  /// other image is. /System/Volumes holds the writable volumes (Data
  /// among them), so an image there is looked up like any other.
  public static func isSystemImage(_ name: String) -> Bool {
    guard name.hasPrefix("/usr/lib/") || name.hasPrefix("/System/"),
      !name.hasPrefix("/System/Volumes/")
    else { return false }
    return !name.split(separator: "/").contains(where: { $0 == "." || $0 == ".." })
  }
}
