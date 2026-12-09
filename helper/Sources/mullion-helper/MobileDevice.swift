// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz
//
// libimobiledevice and libplist, loaded at run time with dlopen, so the
// binary runs (and its other commands work) without them. Only the calls
// mullion-helper idevices makes are bound; their C types are mirrored here
// from libimobiledevice/libimobiledevice.h, lockdown.h, companion_proxy.h
// and plist/plist.h.

import Darwin
import MullionHelperCore

typealias Handle = OpaquePointer // idevice_t, lockdownd_client_t, companion_proxy_client_t, plist_t

/// struct idevice_info. Its fields (pointer, enum, pointer) lay out as in C;
/// read it from the list's raw pointers with load(as:).
struct IDeviceInfo {
    var udid: UnsafeMutablePointer<CChar>?
    var connType: Int32 // enum idevice_connection_type
    var connData: UnsafeMutableRawPointer?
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
    let deviceListExtended: @convention(c) (UnsafeMutablePointer<UnsafeMutablePointer<UnsafeMutableRawPointer?>?>?, UnsafeMutablePointer<Int32>?) -> Int32
    let deviceListExtendedFree: @convention(c) (UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> Int32
    let deviceNew: @convention(c) (UnsafeMutablePointer<Handle?>?, UnsafePointer<CChar>?, Int32) -> Int32
    let deviceFree: @convention(c) (Handle?) -> Int32
    let lockdownNew: @convention(c) (Handle?, UnsafeMutablePointer<Handle?>?, UnsafePointer<CChar>?) -> Int32
    let lockdownGetValue: @convention(c) (Handle?, UnsafePointer<CChar>?, UnsafePointer<CChar>?, UnsafeMutablePointer<Handle?>?) -> Int32
    let lockdownFree: @convention(c) (Handle?) -> Int32
    let companionStart: @convention(c) (Handle?, UnsafeMutablePointer<Handle?>?, UnsafePointer<CChar>?) -> Int32
    let companionFree: @convention(c) (Handle?) -> Int32
    let companionRegistry: @convention(c) (Handle?, UnsafeMutablePointer<Handle?>?) -> Int32
    let companionValue: @convention(c) (Handle?, UnsafePointer<CChar>?, UnsafePointer<CChar>?, UnsafeMutablePointer<Handle?>?) -> Int32
    let nodeType: @convention(c) (Handle?) -> Int32
    let dictItem: @convention(c) (Handle?, UnsafePointer<CChar>?) -> Handle?
    let copy: @convention(c) (Handle?) -> Handle?
    let free: @convention(c) (Handle?) -> Void
    let uintValue: @convention(c) (Handle?, UnsafeMutablePointer<UInt64>?) -> Void
    let realValue: @convention(c) (Handle?, UnsafeMutablePointer<Double>?) -> Void
    let boolValue: @convention(c) (Handle?, UnsafeMutablePointer<UInt8>?) -> Void
    let stringValue: @convention(c) (Handle?, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Void
    let arraySize: @convention(c) (Handle?) -> UInt32
    let arrayItem: @convention(c) (Handle?, UInt32) -> Handle?
    let memFree: @convention(c) (UnsafeMutableRawPointer?) -> Void

    /// Loads both libraries from the first folder that has both, or nil.
    static func load(libDir: String?) -> MobileDevice? {
        for dir in LibraryPaths.candidates(libDir: libDir) {
            guard let plist = dlopen(dir + "/libplist-2.0.dylib", RTLD_NOW | RTLD_LOCAL) else { continue }
            guard let imd = dlopen(dir + "/libimobiledevice-1.0.dylib", RTLD_NOW | RTLD_LOCAL) else {
                dlclose(plist)
                continue
            }
            if let bound = MobileDevice(imd: imd, plist: plist) { return bound }
            dlclose(imd)
            dlclose(plist)
        }
        return nil
    }

    private init?(imd: UnsafeMutableRawPointer, plist: UnsafeMutableRawPointer) {
        func bind<T>(_ lib: UnsafeMutableRawPointer, _ name: String, as _: T.Type = T.self) -> T? {
            guard let symbol = dlsym(lib, name) else { return nil }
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
              let o = bind(plist, "plist_free", as: type(of: free)),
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
        (nodeType, dictItem, copy, free, uintValue, realValue, boolValue, stringValue) = (l, m, n, o, p, q, r, s)
        (arraySize, arrayItem, memFree) = (t, u, v)
    }

    // ---- plist values ----

    /// An integer or real as a whole number, else nil.
    func number(_ node: Handle?) -> Int? {
        guard let node else { return nil }
        switch nodeType(node) {
        case PlistType.integer:
            var v: UInt64 = 0
            uintValue(node, &v)
            return Int(clamping: v)
        case PlistType.real:
            var v = 0.0
            realValue(node, &v)
            return DeviceLine.level(fromReal: v)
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
