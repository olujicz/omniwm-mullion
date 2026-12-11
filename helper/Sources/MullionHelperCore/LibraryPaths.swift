// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// What lstat says about one path: owner, group and st_mode.
public struct FileStat: Equatable, Sendable {
    public var owner: UInt32
    public var group: UInt32
    public var mode: UInt16

    public init(owner: UInt32, group: UInt32, mode: UInt16) {
        self.owner = owner
        self.group = group
        self.mode = mode
    }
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

    private static let typeMask: UInt16 = 0o170000  // S_IFMT
    private static let regularFile: UInt16 = 0o100000  // S_IFREG
    private static let directory: UInt16 = 0o040000  // S_IFDIR
    private static let groupWrite: UInt16 = 0o020  // S_IWGRP
    private static let otherWrite: UInt16 = 0o002  // S_IWOTH
    /// Groups whose members can already become root: wheel and admin.
    /// Homebrew leaves its own folders (Cellar, lib) writable by admin.
    private static let rootEquivalentGroups: Set<UInt32> = [0, 80]

    /// Whether a library file, by its stat (owner and st_mode; the group
    /// does not matter), may be loaded by a process whose user is `user`: a
    /// regular file that root or the user owns and that neither the group
    /// nor others can write.
    public static func isTrusted(_ file: FileStat, user: UInt32) -> Bool {
        file.mode & typeMask == regularFile
            && file.mode & (groupWrite | otherWrite) == 0
            && (file.owner == 0 || file.owner == user)
    }

    /// Whether a folder on a library's path may be trusted: a directory
    /// that root or the user owns, not writable by others, and writable by
    /// its group only when that group is wheel or admin.
    public static func isTrustedDirectory(_ folder: FileStat, user: UInt32) -> Bool {
        folder.mode & typeMask == directory
            && folder.mode & otherWrite == 0
            && (folder.mode & groupWrite == 0 || rootEquivalentGroups.contains(folder.group))
            && (folder.owner == 0 || folder.owner == user)
    }

    /// The folders above an absolute path, nearest first, ending with "/".
    public static func parents(of path: String) -> [String] {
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
        guard path.hasPrefix("/"), !path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }) else {
            return "\(path) is not a resolved absolute path"
        }
        guard let file = lookup(path) else { return "\(path) cannot be read" }
        guard isTrusted(file, user: user) else {
            return "\(path) must be a file owned by root or you, and not writable by group or others"
        }
        for dir in parents(of: path) {
            guard let folder = lookup(dir) else { return "\(dir) cannot be read" }
            guard isTrustedDirectory(folder, user: user) else {
                return "\(dir) must be a folder owned by root or you, and not writable by others "
                    + "(nor its group, unless that is admin)"
            }
        }
        return nil
    }

    /// Whether a loaded image (as dyld names it) is part of the system:
    /// under /usr/lib or /System, which System Integrity Protection guards.
    /// Their files may live only in the shared cache, so they are not
    /// looked up; every other image is.
    public static func isSystemImage(_ name: String) -> Bool {
        guard name.hasPrefix("/usr/lib/") || name.hasPrefix("/System/") else { return false }
        return !name.split(separator: "/").contains(where: { $0 == "." || $0 == ".." })
    }
}
