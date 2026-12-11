// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz
//
// libimobiledevice and libplist, loaded at run time with dlopen, so the
// binary runs (and its other commands work) without them. Only the calls
// mullion-helper idevices makes are bound; their C types are mirrored here
// from libimobiledevice/libimobiledevice.h, lockdown.h, companion_proxy.h
// and plist/plist.h.

import Darwin
import MachO
import MullionHelperCore

typealias Handle = OpaquePointer  // idevice_t, lockdownd_client_t, companion_proxy_client_t, plist_t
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

/// The bound functions. Immutable once loaded, so it is shared across the
/// per-device threads. @unsafe: they are raw C function pointers taking
/// raw handles, so every call is marked `unsafe` where it is made.
@unsafe
final class MobileDevice: @unchecked Sendable {
    let deviceListExtended: @convention(c) (UnsafeMutablePointer<DeviceList?>?, UnsafeMutablePointer<Int32>?) -> Int32
    let deviceListExtendedFree: @convention(c) (DeviceList?) -> Int32
    let deviceNew: @convention(c) (UnsafeMutablePointer<Handle?>?, CString?, Int32) -> Int32
    let deviceFree: @convention(c) (Handle?) -> Int32
    let lockdownNew: @convention(c) (Handle?, UnsafeMutablePointer<Handle?>?, CString?) -> Int32
    let lockdownGetValue: @convention(c) (Handle?, CString?, CString?, UnsafeMutablePointer<Handle?>?) -> Int32
    let lockdownFree: @convention(c) (Handle?) -> Int32
    let companionStart: @convention(c) (Handle?, UnsafeMutablePointer<Handle?>?, CString?) -> Int32
    let companionFree: @convention(c) (Handle?) -> Int32
    let companionRegistry: @convention(c) (Handle?, UnsafeMutablePointer<Handle?>?) -> Int32
    let companionValue: @convention(c) (Handle?, CString?, CString?, UnsafeMutablePointer<Handle?>?) -> Int32
    let nodeType: @convention(c) (Handle?) -> Int32
    let dictItem: @convention(c) (Handle?, CString?) -> Handle?
    let copy: @convention(c) (Handle?) -> Handle?
    /// plist_free; named apart from Darwin's free, which it would shadow here.
    let plistFree: @convention(c) (Handle?) -> Void
    let uintValue: @convention(c) (Handle?, UnsafeMutablePointer<UInt64>?) -> Void
    let realValue: @convention(c) (Handle?, UnsafeMutablePointer<Double>?) -> Void
    let boolValue: @convention(c) (Handle?, UnsafeMutablePointer<UInt8>?) -> Void
    let stringValue: @convention(c) (Handle?, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Void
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
    /// elsewhere.
    static func load() -> MobileDevice? {
        for dir in LibraryPaths.candidates {
            guard let plistPath = resolvedPath(dir + "/libplist-2.0.dylib"),
                let imdPath = resolvedPath(dir + "/libimobiledevice-1.0.dylib")
            else { continue }
            if let problem = LibraryCheck.problem(roots: [plistPath, imdPath]) {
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
            if let bound = unsafe MobileDevice(imd: imd, plist: plist) { return unsafe bound }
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

    // ---- plist values ----

    /// A battery level from an integer or real node (DeviceLine.level), or
    /// nil. libplist keeps integers as 64 bits that plist_get_uint_val hands
    /// over as they are: read them back as signed, so -1 stays -1.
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
            problem: { LibraryPaths.problem(path: $0, user: user, lookup: fileStat) },
            dependencies: dependencies
        )
    }

    /// Every image now loaded outside /usr/lib and /System (this
    /// executable, the two libraries and all they depend on: libusbmuxd,
    /// libimobiledevice-glue, OpenSSL…) must pass LibraryPaths.problem
    /// too. False, with a message on stderr, when one does not.
    static func loadedImages() -> Bool {
        for index in 0..<_dyld_image_count() {
            guard let raw = unsafe _dyld_get_image_name(index) else { continue }
            let name = unsafe String(cString: raw)
            if LibraryPaths.isSystemImage(name) { continue }
            guard let path = resolvedPath(name) else {
                refuse("\(name) cannot be resolved")
                return false
            }
            if let problem = LibraryPaths.problem(path: path, user: getuid(), lookup: fileStat) {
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

    /// The install names a library loads (MachODependencies.names), or nil.
    static func dependencies(_ path: String) -> [String]? {
        let fd = unsafe open(path, O_RDONLY | O_CLOEXEC)  // variadic C
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        return MachODependencies.names(cpu: cpu) { offset, count in
            guard offset >= 0, count >= 0 else { return nil }
            var bytes = [UInt8](repeating: 0, count: count)
            let got = bytes.withUnsafeMutableBytes { unsafe pread(fd, $0.baseAddress, count, off_t(offset)) }
            return got == count ? bytes : nil
        }
    }

    /// lstat: a symlink is reported as one, and so refused.
    static func fileStat(_ path: String) -> FileStat? {
        var info = stat()
        guard unsafe lstat(path, &info) == 0 else { return nil }
        return FileStat(owner: info.st_uid, group: info.st_gid, mode: info.st_mode)
    }
}
