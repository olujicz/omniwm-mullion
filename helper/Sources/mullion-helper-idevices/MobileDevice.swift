// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz
//
// libimobiledevice and libplist, loaded at run time with dlopen, so the
// binary runs (and its other commands work) without them. Only the calls
// mullion-helper idevices makes are bound; their C types are mirrored here
// from libimobiledevice/libimobiledevice.h, lockdown.h, companion_proxy.h,
// usbmuxd.h and plist/plist.h.

import Darwin
import MachO
import MullionHelperCore

/// idevice_t, lockdownd_client_t, companion_proxy_client_t, plist_t.
typealias Handle = OpaquePointer
typealias CString = UnsafePointer<CChar>
typealias DeviceList = UnsafeMutablePointer<UnsafeMutableRawPointer?>

/// The fields of struct idevice_info { char *udid; enum
/// idevice_connection_type conn_type; void *conn_data; } that idevices
/// reads, at their C offsets: udid first, conn_type (an int) right after
/// the pointer. Read field by field rather than as a Swift struct, whose
/// layout Swift does not promise to match C's. The udid is copied, so the
/// value outlives the list it was read from.
struct IDeviceInfo {
  var udid: String?
  var connType: Int32

  /// `raw` must point at a live struct idevice_info.
  @unsafe init(_ raw: UnsafeMutableRawPointer) {
    typealias Field = UnsafeMutablePointer<CChar>?
    udid = unsafe raw.load(fromByteOffset: 0, as: Field.self).map { unsafe String(cString: $0) }
    connType = unsafe raw.load(fromByteOffset: MemoryLayout<Field>.size, as: Int32.self)
  }
}

enum Connection {
  static let usbmuxd: Int32 = 1  // CONNECTION_USBMUXD
  static let network: Int32 = 2  // CONNECTION_NETWORK
}

enum Lookup {
  static let usbmux: Int32 = 1 << 1  // IDEVICE_LOOKUP_USBMUX
  static let network: Int32 = 1 << 2  // IDEVICE_LOOKUP_NETWORK
}

enum PlistType {
  static let boolean: Int32 = 0
  static let integer: Int32 = 1
  static let real: Int32 = 2
  static let string: Int32 = 3
  static let array: Int32 = 4
  static let dict: Int32 = 5
}

/// The bound functions: C function pointers, immutable once loaded, so
/// Sendable and shared across the per-device threads. @unsafe: they are raw C function pointers taking
/// raw handles, so every call is marked `unsafe` where it is made.
@unsafe
struct MobileDevice: Sendable {
  let deviceListExtended:
    @convention(c) (UnsafeMutablePointer<DeviceList?>?, UnsafeMutablePointer<Int32>?) -> Int32
  let deviceListExtendedFree: @convention(c) (DeviceList?) -> Int32
  /// usbmuxd_read_pair_record, from libusbmuxd, which libimobiledevice
  /// loads (and so was checked with it): dlsym on libimobiledevice's
  /// handle finds it there, so no other library is opened.
  let readPairRecord:
    @convention(c) (
      CString?, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?, UnsafeMutablePointer<UInt32>?
    ) -> Int32
  let deviceNew: @convention(c) (UnsafeMutablePointer<Handle?>?, CString?, Int32) -> Int32
  let deviceFree: @convention(c) (Handle?) -> Int32
  let lockdownNew: @convention(c) (Handle?, UnsafeMutablePointer<Handle?>?, CString?) -> Int32
  let lockdownGetValue:
    @convention(c) (Handle?, CString?, CString?, UnsafeMutablePointer<Handle?>?) -> Int32
  let lockdownFree: @convention(c) (Handle?) -> Int32
  let companionStart: @convention(c) (Handle?, UnsafeMutablePointer<Handle?>?, CString?) -> Int32
  let companionFree: @convention(c) (Handle?) -> Int32
  let companionRegistry: @convention(c) (Handle?, UnsafeMutablePointer<Handle?>?) -> Int32
  let companionValue:
    @convention(c) (Handle?, CString?, CString?, UnsafeMutablePointer<Handle?>?) -> Int32
  let nodeType: @convention(c) (Handle?) -> Int32
  let dictItem: @convention(c) (Handle?, CString?) -> Handle?
  let copy: @convention(c) (Handle?) -> Handle?
  /// plist_free; named apart from Darwin's free, which it would shadow here.
  let plistFree: @convention(c) (Handle?) -> Void
  let uintValue: @convention(c) (Handle?, UnsafeMutablePointer<UInt64>?) -> Void
  let realValue: @convention(c) (Handle?, UnsafeMutablePointer<Double>?) -> Void
  let boolValue: @convention(c) (Handle?, UnsafeMutablePointer<UInt8>?) -> Void
  let stringValue:
    @convention(c) (Handle?, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Void
  let arraySize: @convention(c) (Handle?) -> UInt32
  let arrayItem: @convention(c) (Handle?, UInt32) -> Handle?
  let memFree: @convention(c) (UnsafeMutableRawPointer?) -> Void

  /// Loads both libraries from the first folder that has both, or nil.
  /// Before dlopen, both and every library they load, read from their
  /// load commands at any depth, must be trusted (LibraryPaths.problem:
  /// the file and every folder above it); otherwise nothing is loaded and
  /// the search ends: nil, with a message on stderr. Once loaded, every
  /// image is checked again (LibraryCheck.loadedImages). Paths are
  /// resolved through symlinks first (resolvedPath): it is that path that
  /// is checked and loaded, so a link changed in between cannot point
  /// elsewhere. The folders holding those links must be trusted too
  /// (LibraryPaths.linkProblem).
  static func load() -> Self? {
    for dir in LibraryPaths.candidates {
      let plistName = dir + "/libplist-2.0.dylib"
      let imdName = dir + "/libimobiledevice-1.0.dylib"
      guard let plistPath = resolvedPath(plistName), let imdPath = resolvedPath(imdName) else {
        continue
      }
      if let problem = LibraryCheck.linkProblem(plistName) ?? LibraryCheck.linkProblem(imdName)
        ?? LibraryCheck.problem(roots: [plistPath, imdPath])
      {
        LibraryCheck.refuse(problem)
        return nil
      }
      guard let plist = unsafe dlopen(plistPath, RTLD_NOW | RTLD_LOCAL) else {
        LibraryCheck.reportLoadError(plistPath)
        continue
      }
      guard let imd = unsafe dlopen(imdPath, RTLD_NOW | RTLD_LOCAL) else {
        LibraryCheck.reportLoadError(imdPath)
        unsafe dlclose(plist)
        continue
      }
      guard LibraryCheck.loadedImages() else { return nil }
      if let bound = unsafe Self(imd: imd, plist: plist) { return unsafe bound }
      unsafe dlclose(imd)
      unsafe dlclose(plist)
    }
    return nil
  }

  /// A symbol that a library does not have.
  private struct MissingSymbol: Error {}

  private init?(imd: UnsafeMutableRawPointer, plist: UnsafeMutableRawPointer) {
    /// `name` from `lib` as the C function type it is assigned to.
    func bind<T>(_ lib: UnsafeMutableRawPointer, _ name: String) throws -> T {
      guard let symbol = unsafe dlsym(lib, name) else {
        // An older or newer libimobiledevice without this call:
        // name it, so exit 69 says what is missing.
        LibraryCheck.refuse("\(name) is missing")
        throw MissingSymbol()
      }
      return unsafe unsafeBitCast(symbol, to: T.self)
    }
    do {
      unsafe deviceListExtended = try unsafe bind(imd, "idevice_get_device_list_extended")
      unsafe deviceListExtendedFree = try unsafe bind(imd, "idevice_device_list_extended_free")
      unsafe readPairRecord = try unsafe bind(imd, "usbmuxd_read_pair_record")
      unsafe deviceNew = try unsafe bind(imd, "idevice_new_with_options")
      unsafe deviceFree = try unsafe bind(imd, "idevice_free")
      unsafe lockdownNew = try unsafe bind(imd, "lockdownd_client_new_with_handshake")
      unsafe lockdownGetValue = try unsafe bind(imd, "lockdownd_get_value")
      unsafe lockdownFree = try unsafe bind(imd, "lockdownd_client_free")
      unsafe companionStart = try unsafe bind(imd, "companion_proxy_client_start_service")
      unsafe companionFree = try unsafe bind(imd, "companion_proxy_client_free")
      unsafe companionRegistry = try unsafe bind(imd, "companion_proxy_get_device_registry")
      unsafe companionValue = try unsafe bind(imd, "companion_proxy_get_value_from_registry")
      unsafe nodeType = try unsafe bind(plist, "plist_get_node_type")
      unsafe dictItem = try unsafe bind(plist, "plist_dict_get_item")
      unsafe copy = try unsafe bind(plist, "plist_copy")
      unsafe plistFree = try unsafe bind(plist, "plist_free")
      unsafe uintValue = try unsafe bind(plist, "plist_get_uint_val")
      unsafe realValue = try unsafe bind(plist, "plist_get_real_val")
      unsafe boolValue = try unsafe bind(plist, "plist_get_bool_val")
      unsafe stringValue = try unsafe bind(plist, "plist_get_string_val")
      unsafe arraySize = try unsafe bind(plist, "plist_array_get_size")
      unsafe arrayItem = try unsafe bind(plist, "plist_array_get_item")
      unsafe memFree = try unsafe bind(plist, "plist_mem_free")
    } catch {
      return nil
    }
  }

  /// Whether this Mac holds a pair record for the device, that is, the
  /// device trusts it. lockdownd_client_new_with_handshake pairs when
  /// there is none, which asks "Trust This Computer?" on the device; so
  /// a device without one is not read at all.
  func hasPairRecord(_ udid: String) -> Bool {
    var data: UnsafeMutablePointer<CChar>?
    var size: UInt32 = 0
    let status = unsafe readPairRecord(udid, &data, &size)
    // libusbmuxd allocates the record with malloc.
    defer { unsafe free(data) }
    return unsafe status == 0 && data != nil && size > 0
  }

  // ---- plist values ----

  /// A battery level from an integer node (DeviceLine.level(uintBits:),
  /// which says why the bits are read back as signed) or a real one
  /// (DeviceLine.level), or nil.
  func level(_ node: Handle?) -> Int? {
    guard let node = unsafe node else { return nil }
    switch unsafe nodeType(node) {
    case PlistType.integer:
      var v: UInt64 = 0
      unsafe uintValue(node, &v)
      return DeviceLine.level(uintBits: v)
    case PlistType.real:
      var v = 0.0
      unsafe realValue(node, &v)
      return DeviceLine.level(v)
    default:
      return nil
    }
  }

  func bool(_ node: Handle?) -> Bool? {
    guard let node = unsafe node, unsafe nodeType(node) == PlistType.boolean else { return nil }
    var v: UInt8 = 0
    unsafe boolValue(node, &v)
    return v != 0
  }

  func string(_ node: Handle?) -> String? {
    guard let node = unsafe node, unsafe nodeType(node) == PlistType.string else { return nil }
    var text: UnsafeMutablePointer<CChar>?
    unsafe stringValue(node, &text)
    guard let text = unsafe text else { return nil }
    defer { unsafe memFree(text) }
    return unsafe String(cString: text)
  }
}

/// The checks around loading the libraries. Kept out of MobileDevice: each
/// takes and returns plain values, so callers need no `unsafe`.
private enum LibraryCheck {
  #if arch(arm64)
    static let cpu = MachODependencies.arm64
  #else
    static let cpu = MachODependencies.x86_64
  #endif

  /// Why one of `roots` or a library they load, at any depth, must not be
  /// loaded (MachODependencies.problem), or nil.
  static func problem(roots: [String]) -> String? {
    let user = getuid()
    return MachODependencies.problem(
      roots: roots,
      resolve: resolvedPath,
      links: linkProblem,
      problem: { LibraryPaths.problem(path: $0, user: user, lookup: FileChecks.fileStat) },
      dependencies: { FileChecks.dependencies($0, cpu: cpu) }
    )
  }

  /// Why a folder holding a symlink on the way from `name` to its file
  /// must not be trusted (LibraryPaths.linkProblem), or nil.
  static func linkProblem(_ name: String) -> String? {
    LibraryPaths.linkProblem(
      path: name, user: getuid(), lookup: FileChecks.fileStat, link: FileChecks.linkTarget)
  }

  /// Every image now loaded outside /usr/lib and /System (this
  /// executable, the two libraries and all they depend on: libusbmuxd,
  /// libimobiledevice-glue, OpenSSL…) must pass LibraryPaths.problem
  /// too. False, with a message on stderr, when one does not. An image
  /// loaded later (an OpenSSL provider module its config names) is not
  /// checked: main clears the OPENSSL_* variables that could point
  /// OpenSSL elsewhere (clearOpenSSLEnvironment).
  static func loadedImages() -> Bool {
    for index in 0..<_dyld_image_count() {
      guard let raw = unsafe _dyld_get_image_name(index) else { continue }
      let name = unsafe String(cString: raw)
      if LibraryPaths.isSystemImage(name) { continue }
      if let problem = linkProblem(name) {
        refuse(problem)
        return false
      }
      guard let path = resolvedPath(name) else {
        refuse("\(name) cannot be resolved")
        return false
      }
      if let problem = LibraryPaths.problem(path: path, user: getuid(), lookup: FileChecks.fileStat)
      {
        refuse(problem)
        return false
      }
    }
    return true
  }

  static func refuse(_ problem: String) {
    unsafe fputs("mullion-helper: not using libimobiledevice: \(problem)\n", stderr)
  }

  /// dlopen failed: say why (dlerror), so exit 69 is not silent. The
  /// search goes on with the next folder.
  static func reportLoadError(_ path: String) {
    let reason = unsafe dlerror().map { unsafe String(cString: $0) } ?? "unknown error"
    unsafe fputs("mullion-helper: cannot load \(path): \(reason)\n", stderr)
  }
}
