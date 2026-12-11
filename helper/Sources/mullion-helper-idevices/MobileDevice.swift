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

typealias Handle = OpaquePointer // idevice_t, lockdownd_client_t, companion_proxy_client_t, plist_t
typealias CString = UnsafePointer<CChar>
typealias DeviceList = UnsafeMutablePointer<UnsafeMutableRawPointer?>

/// The fields of struct idevice_info { char *udid; enum
/// idevice_connection_type conn_type; void *conn_data; } that idevices
/// reads, at their C offsets: udid first, conn_type (an int) right after
/// the pointer. Read field by field rather than as a Swift struct, whose
/// layout Swift does not promise to match C's.
struct IDeviceInfo {
    var udid: UnsafeMutablePointer<CChar>?
    var connType: Int32

    init(_ raw: UnsafeMutableRawPointer) {
        typealias Field = UnsafeMutablePointer<CChar>?
        udid = raw.load(fromByteOffset: 0, as: Field.self)
        connType = raw.load(fromByteOffset: MemoryLayout<Field>.size, as: Int32.self)
    }
}

enum Connection {
    static let usbmuxd: Int32 = 1 // CONNECTION_USBMUXD
    static let network: Int32 = 2 // CONNECTION_NETWORK
}

enum Lookup {
    static let usbmux: Int32 = 1 << 1 // IDEVICE_LOOKUP_USBMUX
    static let network: Int32 = 1 << 2 // IDEVICE_LOOKUP_NETWORK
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
/// per-device threads.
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
    /// image is checked again (checkLoadedImages). Paths are resolved
    /// through symlinks first (resolvedPath): it is that path that is
    /// checked and loaded, so a link changed in between cannot point
    /// elsewhere.
    static func load() -> MobileDevice? {
        for dir in LibraryPaths.candidates {
            guard let plistPath = resolvedPath(dir + "/libplist-2.0.dylib"),
                  let imdPath = resolvedPath(dir + "/libimobiledevice-1.0.dylib")
            else { continue }
            let user = getuid()
            if let problem = MachODependencies.problem(
                roots: [plistPath, imdPath],
                resolve: resolvedPath,
                problem: { LibraryPaths.problem(path: $0, user: user, lookup: fileStat) },
                dependencies: dependencies
            ) {
                refuse(problem)
                return nil
            }
            guard let plist = dlopen(plistPath, RTLD_NOW | RTLD_LOCAL) else {
                reportLoadError(plistPath)
                continue
            }
            guard let imd = dlopen(imdPath, RTLD_NOW | RTLD_LOCAL) else {
                reportLoadError(imdPath)
                dlclose(plist)
                continue
            }
            guard checkLoadedImages() else { return nil }
            if let bound = MobileDevice(imd: imd, plist: plist) { return bound }
            dlclose(imd)
            dlclose(plist)
        }
        return nil
    }

    /// Every image now loaded outside /usr/lib and /System (this
    /// executable, the two libraries and all they depend on: libusbmuxd,
    /// libimobiledevice-glue, OpenSSL…) must pass LibraryPaths.problem
    /// too. False, with a message on stderr, when one does not.
    private static func checkLoadedImages() -> Bool {
        for index in 0..<_dyld_image_count() {
            guard let raw = _dyld_get_image_name(index) else { continue }
            let name = String(cString: raw)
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

    private static func refuse(_ problem: String) {
        fputs("mullion-helper: not using libimobiledevice: \(problem)\n", stderr)
    }

    /// dlopen failed: say why (dlerror), so exit 69 is not silent. The
    /// search goes on with the next folder.
    private static func reportLoadError(_ path: String) {
        let reason = dlerror().map { String(cString: $0) } ?? "unknown error"
        fputs("mullion-helper: cannot load \(path): \(reason)\n", stderr)
    }

    #if arch(arm64)
    private static let cpu = MachODependencies.arm64
    #else
    private static let cpu = MachODependencies.x86_64
    #endif

    /// The install names a library loads (MachODependencies.names), or nil.
    private static func dependencies(_ path: String) -> [String]? {
        let fd = open(path, O_RDONLY | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        return MachODependencies.names(cpu: cpu) { offset, count in
            guard offset >= 0, count >= 0 else { return nil }
            var bytes = [UInt8](repeating: 0, count: count)
            let got = bytes.withUnsafeMutableBytes { pread(fd, $0.baseAddress, count, off_t(offset)) }
            return got == count ? bytes : nil
        }
    }

    /// lstat: a symlink is reported as one, and so refused.
    private static func fileStat(_ path: String) -> FileStat? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        return FileStat(owner: info.st_uid, group: info.st_gid, mode: info.st_mode)
    }

    private init?(imd: UnsafeMutableRawPointer, plist: UnsafeMutableRawPointer) {
        func bind<T>(_ lib: UnsafeMutableRawPointer, _ name: String, as _: T.Type = T.self) -> T? {
            guard let symbol = dlsym(lib, name) else {
                // An older or newer libimobiledevice without this call:
                // name it, so exit 69 says what is missing.
                MobileDevice.refuse("\(name) is missing")
                return nil
            }
            return unsafeBitCast(symbol, to: T.self)
        }
        guard let a = bind(imd, "idevice_get_device_list_extended", as: type(of: deviceListExtended)),
              let b = bind(imd, "idevice_device_list_extended_free", as: type(of: deviceListExtendedFree)),
              let c = bind(imd, "idevice_new_with_options", as: type(of: deviceNew)),
              let d = bind(imd, "idevice_free", as: type(of: deviceFree)),
              let e = bind(imd, "lockdownd_client_new_with_handshake", as: type(of: lockdownNew)),
              let f = bind(imd, "lockdownd_get_value", as: type(of: lockdownGetValue)),
              let g = bind(imd, "lockdownd_client_free", as: type(of: lockdownFree)),
              let h = bind(imd, "companion_proxy_client_start_service", as: type(of: companionStart)),
              let i = bind(imd, "companion_proxy_client_free", as: type(of: companionFree)),
              let j = bind(imd, "companion_proxy_get_device_registry", as: type(of: companionRegistry)),
              let k = bind(imd, "companion_proxy_get_value_from_registry", as: type(of: companionValue)),
              let l = bind(plist, "plist_get_node_type", as: type(of: nodeType)),
              let m = bind(plist, "plist_dict_get_item", as: type(of: dictItem)),
              let n = bind(plist, "plist_copy", as: type(of: copy)),
              let o = bind(plist, "plist_free", as: type(of: plistFree)),
              let p = bind(plist, "plist_get_uint_val", as: type(of: uintValue)),
              let q = bind(plist, "plist_get_real_val", as: type(of: realValue)),
              let r = bind(plist, "plist_get_bool_val", as: type(of: boolValue)),
              let s = bind(plist, "plist_get_string_val", as: type(of: stringValue)),
              let t = bind(plist, "plist_array_get_size", as: type(of: arraySize)),
              let u = bind(plist, "plist_array_get_item", as: type(of: arrayItem)),
              let v = bind(plist, "plist_mem_free", as: type(of: memFree))
        else { return nil }
        (deviceListExtended, deviceListExtendedFree, deviceNew, deviceFree) = (a, b, c, d)
        (lockdownNew, lockdownGetValue, lockdownFree) = (e, f, g)
        (companionStart, companionFree, companionRegistry, companionValue) = (h, i, j, k)
        (nodeType, dictItem, copy, plistFree, uintValue, realValue, boolValue, stringValue) = (l, m, n, o, p, q, r, s)
        (arraySize, arrayItem, memFree) = (t, u, v)
    }

    // ---- plist values ----

    /// A battery level from an integer or real node (DeviceLine.level), or
    /// nil. libplist keeps integers as 64 bits that plist_get_uint_val hands
    /// over as they are: read them back as signed, so -1 stays -1.
    func level(_ node: Handle?) -> Int? {
        guard let node else { return nil }
        switch nodeType(node) {
        case PlistType.integer:
            var v: UInt64 = 0
            uintValue(node, &v)
            return DeviceLine.level(uintBits: v)
        case PlistType.real:
            var v = 0.0
            realValue(node, &v)
            return DeviceLine.level(v)
        default:
            return nil
        }
    }

    func bool(_ node: Handle?) -> Bool? {
        guard let node, nodeType(node) == PlistType.boolean else { return nil }
        var v: UInt8 = 0
        boolValue(node, &v)
        return v != 0
    }

    func string(_ node: Handle?) -> String? {
        guard let node, nodeType(node) == PlistType.string else { return nil }
        var text: UnsafeMutablePointer<CChar>?
        stringValue(node, &text)
        guard let text else { return nil }
        defer { memFree(text) }
        return String(cString: text)
    }
}
