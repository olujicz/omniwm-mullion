// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Darwin.membership

/// The system calls behind the library checks (LibraryPaths,
/// MachODependencies): lstat with the ACL's writers, readlink, and a
/// Mach-O file's load commands. Each takes and returns plain values, so
/// callers need no `unsafe`.
public enum FileChecks {
  /// readlink: a symlink's target, or nil for anything else.
  public static func linkTarget(_ path: String) -> String? {
    var buffer = [UInt8](repeating: 0, count: Int(PATH_MAX))
    let count = buffer.withUnsafeMutableBytes {
      unsafe readlink(path, $0.baseAddress, $0.count)
    }
    guard count >= 0 else { return nil }
    // Bytes from a C call, not Data; decoded, not validated, so a link is
    // never taken for a file.
    // swiftlint:disable:next optional_data_string_conversion
    return String(decoding: buffer[..<count], as: UTF8.self)
  }

  /// lstat: a symlink is reported as one, and so refused. With the ACL's
  /// writers, so a file whose mode bits look safe but whose ACL lets
  /// another account change it is refused too.
  public static func fileStat(_ path: String) -> FileStat? {
    var info = stat()
    guard unsafe lstat(path, &info) == 0 else { return nil }
    return FileStat(
      owner: info.st_uid, group: info.st_gid, mode: info.st_mode, aclWriters: aclWriters(path))
  }

  /// Permissions that let a grantee change a file or folder, or what it
  /// holds: write and append (add a file or a folder, for a folder),
  /// delete, delete a child, and write attributes, extended attributes,
  /// permissions or the owner.
  private static let changePermissions: [acl_perm_t] = [
    ACL_WRITE_DATA, ACL_APPEND_DATA, ACL_DELETE, ACL_DELETE_CHILD, ACL_WRITE_ATTRIBUTES,
    ACL_WRITE_EXTATTRIBUTES, ACL_WRITE_SECURITY, ACL_CHANGE_OWNER,
  ]

  /// The grantees of the allow entries in the path's own ACL (the link's,
  /// for a symlink) that grant any of changePermissions. An ACL that
  /// cannot be read, other than a missing one, counts as an unknown writer.
  static func aclWriters(_ path: String) -> [ACLWriter] {
    guard let acl = unsafe acl_get_link_np(path, ACL_TYPE_EXTENDED) else {
      return errno == ENOENT || errno == EOPNOTSUPP ? [] : [.unknown]
    }
    defer { _ = unsafe acl_free(UnsafeMutableRawPointer(acl)) }
    var writers: [ACLWriter] = []
    var entry: acl_entry_t?
    var which = ACL_FIRST_ENTRY.rawValue
    while unsafe acl_get_entry(acl, which, &entry) == 0, let current = unsafe entry {
      which = ACL_NEXT_ENTRY.rawValue
      var tag = ACL_UNDEFINED_TAG
      guard unsafe acl_get_tag_type(current, &tag) == 0 else {
        writers.append(.unknown)
        continue
      }
      guard tag == ACL_EXTENDED_ALLOW else { continue }
      var permissions: acl_permset_t?
      guard unsafe acl_get_permset(current, &permissions) == 0, let permissions = unsafe permissions
      else {
        writers.append(.unknown)
        continue
      }
      guard changePermissions.contains(where: { unsafe acl_get_perm_np(permissions, $0) == 1 })
      else { continue }
      writers.append(unsafe grantee(current))
    }
    return writers
  }

  /// Whom an ACL entry names: its qualifier, a UUID, as a user or a group.
  private static func grantee(_ entry: acl_entry_t) -> ACLWriter {
    guard let qualifier = unsafe acl_get_qualifier(entry) else { return .unknown }
    defer { _ = unsafe acl_free(qualifier) }
    var id: id_t = 0
    var type: Int32 = 0
    guard unsafe mbr_uuid_to_id(qualifier.assumingMemoryBound(to: UInt8.self), &id, &type) == 0
    else { return .unknown }
    switch type {
    case ID_TYPE_UID: return .user(id)
    case ID_TYPE_GID: return .group(id)
    default: return .unknown
    }
  }

  /// The libraries the file at `path` loads, for the slice of `cpu`
  /// (MachODependencies.dependencies), or nil.
  public static func dependencies(_ path: String, cpu: UInt32) -> [String]? {
    let fd = unsafe open(path, O_RDONLY | O_CLOEXEC)  // variadic C
    guard fd >= 0 else { return nil }
    defer { close(fd) }
    return MachODependencies.dependencies(cpu: cpu) { offset, count in
      guard offset >= 0, count >= 0 else { return nil }
      var bytes = [UInt8](repeating: 0, count: count)
      let got = bytes.withUnsafeMutableBytes {
        unsafe pread(fd, $0.baseAddress, count, off_t(offset))
      }
      return got == count ? bytes : nil
    }
  }
}
